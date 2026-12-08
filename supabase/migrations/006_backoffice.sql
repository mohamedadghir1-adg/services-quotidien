-- Back-office : conseillers (accès minimal, temporaire, consenti) et administrateurs.

-- Accès temporaire accordé par le titulaire à SON conseiller, pour un périmètre précis
create or replace function has_support_scope(p_owner uuid, p_scope text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from support_grants g
    where g.owner_id = p_owner and g.advisor_id = auth.uid()
      and g.revoked_at is null and g.expires_at > now() and p_scope = any(g.scopes));
$$;

-- Calendrier : + périmètre conseiller 'calendar'
drop policy if exists events_read on events;
drop policy if exists events_write on events;
drop policy if exists events_update on events;
drop policy if exists events_delete on events;
create policy events_read on events for select using (
  owner_id = auth.uid() or has_family_permission(owner_id,'view_calendar') or has_support_scope(owner_id,'calendar'));
create policy events_write on events for insert with check (
  created_by = auth.uid() and (owner_id = auth.uid()
    or has_family_permission(owner_id,'edit_calendar') or has_support_scope(owner_id,'calendar')));
create policy events_update on events for update using (
  owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar') or has_support_scope(owner_id,'calendar'));
create policy events_delete on events for delete using (
  owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar') or has_support_scope(owner_id,'calendar'));
drop policy if exists reminders_all on reminders;
create policy reminders_all on reminders for all
  using (exists (select 1 from events e where e.id = event_id and (e.owner_id = auth.uid()
    or has_family_permission(e.owner_id,'edit_calendar') or has_support_scope(e.owner_id,'calendar'))))
  with check (exists (select 1 from events e where e.id = event_id and (e.owner_id = auth.uid()
    or has_family_permission(e.owner_id,'edit_calendar') or has_support_scope(e.owner_id,'calendar'))));

-- Commandes : + périmètre conseiller 'shopping'
drop policy if exists orders_read on orders;
create policy orders_read on orders for select using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_shopping')
  or has_family_permission(owner_id,'view_budget') or has_support_scope(owner_id,'shopping') or is_admin());
drop policy if exists items_read on order_items;
create policy items_read on order_items for select using (
  exists (select 1 from orders o where o.id = order_id and
    (o.owner_id = auth.uid() or has_family_permission(o.owner_id,'manage_shopping')
     or has_support_scope(o.owner_id,'shopping') or is_admin())));

create or replace function place_order(
  p_merchant uuid, p_items jsonb, p_address text,
  p_slot_start timestamptz, p_slot_end timestamptz, p_owner uuid default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_owner uuid := coalesce(p_owner, auth.uid());
  v_mode payment_mode; v_active boolean; v_order uuid; r record;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if v_owner <> auth.uid() and not has_family_permission(v_owner, 'place_orders')
     and not has_support_scope(v_owner, 'shopping') then
    raise exception 'forbidden';
  end if;
  select payment_mode, is_active into v_mode, v_active from merchants where id = p_merchant;
  if not found or not v_active then raise exception 'merchant_unavailable'; end if;
  if v_mode = 'platform' then raise exception 'platform_payment_not_available'; end if;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'empty_cart'; end if;
  if p_slot_start is null or p_slot_end is null or p_slot_start <= now() or p_slot_end <= p_slot_start then
    raise exception 'invalid_slot';
  end if;
  if coalesce(trim(p_address), '') = '' then raise exception 'address_required'; end if;
  insert into orders (owner_id, placed_by, merchant_id, status, delivery_address, delivery_slot, payment_mode)
  values (v_owner, auth.uid(), p_merchant, 'placed', p_address, tstzrange(p_slot_start, p_slot_end), v_mode)
  returning id into v_order;
  for r in select (i ->> 'product_id')::uuid as pid, (i ->> 'quantity')::int as q
           from jsonb_array_elements(p_items) i loop
    if r.q <= 0 or r.q > 99 then raise exception 'invalid_quantity'; end if;
    insert into order_items (order_id, product_id, quantity, unit_price_cents)
    select v_order, p.id, r.q, p.price_cents
    from products p where p.id = r.pid and p.merchant_id = p_merchant and p.is_available;
    if not found then raise exception 'product_unavailable'; end if;
  end loop;
  update orders set total_cents =
    (select coalesce(sum(quantity * unit_price_cents), 0) from order_items where order_id = v_order)
  where id = v_order;
  return v_order;
end $$;

-- Demandes d'aide : plus d'écriture directe sur le statut / l'affectation
drop policy if exists sr_owner on support_requests;
drop policy if exists sr_staff_update on support_requests;
create policy sr_owner_read on support_requests for select using (owner_id = auth.uid());
create policy sr_owner_insert on support_requests for insert
  with check (owner_id = auth.uid() and status = 'open' and assigned_to is null);
drop policy if exists sg_owner on support_grants;
create policy sg_owner_read on support_grants for select using (owner_id = auth.uid());

-- ---------- Conseillers ----------
create or replace function support_queue() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_staff() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', r.id, 'type', r.type, 'message', r.message, 'status', r.status, 'created_at', r.created_at,
      'owner_name', (select full_name from profiles where id = r.owner_id),
      -- le téléphone n'est visible qu'une fois la demande prise en charge
      'phone', case when r.assigned_to = auth.uid() then (select phone from profiles where id = r.owner_id) end,
      'assigned_to_me', coalesce(r.assigned_to = auth.uid(), false),
      'assigned_name', (select full_name from profiles where id = r.assigned_to)) order by r.created_at)
    from support_requests r where r.status in ('open','assigned','in_progress')), '[]'::jsonb);
end $$;

create or replace function support_take(p_request uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_staff() then raise exception 'forbidden'; end if;
  update support_requests set assigned_to = auth.uid(), status = 'assigned'
   where id = p_request and status = 'open' and assigned_to is null;
  if not found then raise exception 'request_unavailable'; end if;
  insert into support_interventions (request_id, advisor_id, summary)
  values (p_request, auth.uid(), 'Demande prise en charge');
end $$;

create or replace function support_update(p_request uuid, p_status support_status, p_summary text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_staff() then raise exception 'forbidden'; end if;
  update support_requests
     set status = p_status, assigned_to = case when p_status = 'open' then null else assigned_to end
   where id = p_request and status <> 'closed' and (assigned_to = auth.uid() or is_admin());
  if not found then raise exception 'request_unavailable'; end if;
  insert into support_interventions (request_id, advisor_id, summary)
  values (p_request, auth.uid(), coalesce(nullif(trim(p_summary), ''), 'Statut : ' || p_status::text));
  -- fin d'intervention => l'accès temporaire du conseiller est retiré
  if p_status in ('open', 'resolved', 'closed') then
    update support_grants set revoked_at = now() where request_id = p_request and revoked_at is null;
  end if;
end $$;

create or replace function support_history(p_request uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not (is_staff() or exists (select 1 from support_requests where id = p_request and owner_id = auth.uid())) then
    raise exception 'forbidden';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('at', i.created_at,
            'advisor', (select full_name from profiles where id = i.advisor_id), 'summary', i.summary)
            order by i.created_at)
          from support_interventions i where i.request_id = p_request), '[]'::jsonb);
end $$;

create or replace function advisor_grants() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_staff() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'owner_id', g.owner_id,
            'owner_name', (select full_name from profiles where id = g.owner_id),
            'scopes', g.scopes, 'expires_at', g.expires_at) order by g.expires_at)
          from support_grants g
          where g.advisor_id = auth.uid() and g.revoked_at is null and g.expires_at > now()), '[]'::jsonb);
end $$;

-- ---------- Titulaire : accorder / retirer l'accès au conseiller ----------
create or replace function grant_support_access(p_request uuid, p_scopes text[], p_hours int) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_adv uuid; v_id uuid;
begin
  select assigned_to into v_adv from support_requests
   where id = p_request and owner_id = auth.uid() and status in ('assigned','in_progress');
  if v_adv is null then raise exception 'not_assigned'; end if;
  if p_hours < 1 or p_hours > 72 then raise exception 'invalid_duration'; end if;
  if coalesce(cardinality(p_scopes), 0) = 0 or not (p_scopes <@ array['calendar','shopping']) then
    raise exception 'invalid_scopes';
  end if;
  insert into support_grants (request_id, owner_id, advisor_id, scopes, expires_at)
  values (p_request, auth.uid(), v_adv, p_scopes, now() + make_interval(hours => p_hours))
  returning id into v_id;
  return v_id;
end $$;

create or replace function revoke_support_access(p_grant uuid) returns void
language sql security definer set search_path = public as $$
  update support_grants set revoked_at = now()
   where id = p_grant and owner_id = auth.uid() and revoked_at is null;
$$;

create or replace function close_my_support_request(p_request uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update support_requests set status = 'closed' where id = p_request and owner_id = auth.uid() and status <> 'closed';
  if not found then raise exception 'request_unavailable'; end if;
  update support_grants set revoked_at = now() where request_id = p_request and revoked_at is null;
end $$;

-- ---------- Administrateurs ----------
create or replace function admin_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  return jsonb_build_object(
    'users', (select count(*) from profiles where role = 'owner'),
    'staff', (select count(*) from profiles where role in ('advisor','admin','super_admin')),
    'orders_by_status', coalesce((select jsonb_object_agg(status::text, n)
        from (select status, count(*) as n from orders where status <> 'draft' group by status) s), '{}'::jsonb),
    'open_requests', (select count(*) from support_requests where status in ('open','assigned','in_progress')),
    'open_complaints', (select count(*) from complaints where status = 'open'));
end $$;

create or replace function admin_orders(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select o.id, m.name as merchant, p.full_name as owner_name, o.status, o.total_cents, o.created_at,
           o.delivery_address, lower(o.delivery_slot) as slot_start, upper(o.delivery_slot) as slot_end
    from orders o join merchants m on m.id = o.merchant_id join profiles p on p.id = o.owner_id
    where o.status <> 'draft' and (p_status is null or o.status::text = p_status)
    order by o.created_at desc limit 100) x), '[]'::jsonb);
end $$;

create or replace function admin_set_order_status(p_order uuid, p_status order_status) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  if p_status = 'draft' then raise exception 'invalid_status'; end if;
  update orders set status = p_status where id = p_order;
  if not found then raise exception 'order_not_found'; end if;
end $$;

-- Liste minimale (nom + rôle) : ni santé, ni adresse
create or replace function admin_users(p_query text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', full_name, 'role', role) order by full_name)
    from (select id, full_name, role from profiles
          where full_name ilike '%' || coalesce(p_query, '') || '%' order by full_name limit 50) u), '[]'::jsonb);
end $$;

create or replace function admin_set_role(p_user uuid, p_role app_role) returns void
language plpgsql security definer set search_path = public as $$
declare v_caller app_role; v_target app_role;
begin
  select role into v_caller from profiles where id = auth.uid();
  if v_caller not in ('admin','super_admin') then raise exception 'forbidden'; end if;
  if p_user = auth.uid() then raise exception 'self_change'; end if;
  select role into v_target from profiles where id = p_user;
  if v_target is null then raise exception 'user_not_found'; end if;
  -- seul un super_admin crée ou modifie des administrateurs
  if (p_role in ('admin','super_admin') or v_target in ('admin','super_admin')) and v_caller <> 'super_admin' then
    raise exception 'forbidden';
  end if;
  if p_role = 'family' then raise exception 'invalid_role'; end if;
  update profiles set role = p_role where id = p_user;
end $$;

create trigger audit_profiles_role after update of role on profiles
  for each row when (old.role is distinct from new.role) execute function log_change();

revoke all on function has_support_scope, support_queue, support_take, support_update, support_history,
  advisor_grants, grant_support_access, revoke_support_access, close_my_support_request,
  admin_overview, admin_orders, admin_set_order_status, admin_users, admin_set_role from public, anon;
grant execute on function has_support_scope, support_queue, support_take, support_update, support_history, advisor_grants,
  grant_support_access, revoke_support_access, close_my_support_request, admin_overview, admin_orders,
  admin_set_order_status, admin_users, admin_set_role to authenticated;
