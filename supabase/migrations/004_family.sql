-- Espace famille : toutes les écritures passent par des fonctions contrôlées.
-- (Avant : un proche pouvait modifier lui-même ses permissions via la policy fl_member_accept.)
drop policy if exists fl_owner_all on family_links;
drop policy if exists fl_member_read on family_links;
drop policy if exists fl_member_accept on family_links;
create policy fl_owner_read on family_links for select using (owner_id = auth.uid());
create policy fl_member_read on family_links for select using (member_id = auth.uid());

-- E-mail CONFIRMÉ de l'utilisateur connecté (null si non confirmé)
create or replace function auth_confirmed_email() returns text
language sql stable security definer set search_path = public, auth as $$
  select lower(email) from auth.users where id = auth.uid() and email_confirmed_at is not null;
$$;

create or replace function invite_family_member(p_email text) returns uuid
language plpgsql security definer set search_path = public, auth as $$
declare v_email text := lower(trim(p_email)); v_id uuid; v_member uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'invalid_email'; end if;
  if v_email = auth_confirmed_email() then raise exception 'self_invite'; end if;
  select id into v_member from auth.users where lower(email) = v_email;
  if exists (select 1 from family_links where owner_id = auth.uid() and status <> 'revoked'
             and (lower(invited_email) = v_email or (v_member is not null and member_id = v_member))) then
    raise exception 'already_invited';
  end if;
  -- member_id reste vide : il est renseigné uniquement quand l'invité accepte avec son e-mail confirmé.
  insert into family_links (owner_id, invited_email) values (auth.uid(), v_email) returning id into v_id;
  return v_id;
end $$;

create or replace function family_overview() returns jsonb
language sql stable security definer set search_path = public, auth as $$
  select jsonb_build_object(
    'mine', coalesce((
      select jsonb_agg(jsonb_build_object('id', l.id, 'email', l.invited_email, 'status', l.status,
               'permissions', l.permissions,
               'name', (select full_name from profiles where id = l.member_id)) order by l.created_at)
      from family_links l where l.owner_id = auth.uid() and l.status <> 'revoked'), '[]'::jsonb),
    'incoming', coalesce((
      select jsonb_agg(jsonb_build_object('id', l.id, 'owner_id', l.owner_id, 'status', l.status,
               'permissions', l.permissions,
               'owner_name', (select full_name from profiles where id = l.owner_id)) order by l.created_at)
      from family_links l where l.status <> 'revoked'
        and (l.member_id = auth.uid()
             or (l.member_id is null and l.status = 'pending'
                 and lower(l.invited_email) = auth_confirmed_email()))), '[]'::jsonb));
$$;

create or replace function respond_family_invite(p_link uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public, auth as $$
declare l family_links;
begin
  select * into l from family_links
   where id = p_link and status = 'pending' and member_id is null
     and lower(invited_email) = auth_confirmed_email();
  if not found then raise exception 'invite_not_found'; end if;
  if not p_accept then update family_links set status = 'revoked' where id = p_link; return; end if;
  if l.owner_id = auth.uid() then raise exception 'self_invite'; end if;
  delete from family_links where owner_id = l.owner_id and member_id = auth.uid() and status = 'revoked';
  if exists (select 1 from family_links where owner_id = l.owner_id and member_id = auth.uid()) then
    delete from family_links where id = p_link;  -- déjà lié : on retire le doublon
    return;
  end if;
  update family_links set member_id = auth.uid(), status = 'accepted' where id = p_link;
end $$;

-- Le titulaire fixe les permissions (toutes les clés sont normalisées, valeurs booléennes uniquement)
create or replace function set_family_permissions(p_link uuid, p_perms jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  k text; clean jsonb := '{}'::jsonb;
  allowed text[] := array['view_calendar','edit_calendar','manage_shopping','place_orders','view_budget','manage_health'];
begin
  for k in select jsonb_object_keys(p_perms) loop
    if not (k = any(allowed)) or jsonb_typeof(p_perms -> k) <> 'boolean' then
      raise exception 'invalid_permissions';
    end if;
    clean := clean || jsonb_build_object(k, p_perms -> k);
  end loop;
  update family_links
     set permissions = (select jsonb_object_agg(a, coalesce((clean ->> a)::boolean, false)) from unnest(allowed) a)
   where id = p_link and owner_id = auth.uid() and status <> 'revoked';
  if not found then raise exception 'link_not_found'; end if;
end $$;

-- Le titulaire retire un proche, ou le proche quitte le lien. La ligne est conservée (traçabilité).
create or replace function remove_family_link(p_link uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update family_links
     set status = 'revoked',
         permissions = '{"view_calendar":false,"edit_calendar":false,"manage_shopping":false,"place_orders":false,"view_budget":false,"manage_health":false}'
   where id = p_link and status <> 'revoked' and (owner_id = auth.uid() or member_id = auth.uid());
  if not found then raise exception 'link_not_found'; end if;
end $$;

-- Activité des proches sur MON compte (chaque intervention est identifiable)
create or replace function family_activity() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.at desc), '[]'::jsonb) from (
    select a.at, a.table_name, a.action,
           (select full_name from profiles where id = a.actor_id) as actor_name
    from audit_logs a
    where a.owner_id = auth.uid() and a.actor_id is distinct from auth.uid()
    order by a.at desc limit 50) x;
$$;

revoke all on function auth_confirmed_email, invite_family_member, family_overview,
  respond_family_invite, set_family_permissions, remove_family_link, family_activity from public, anon;
grant execute on function invite_family_member, family_overview, respond_family_invite,
  set_family_permissions, remove_family_link, family_activity to authenticated;
