-- Réclamations : dépôt par l'utilisateur, traitement par les administrateurs.
alter table complaints add column if not exists response text;
alter table complaints add column if not exists responded_by uuid references profiles(id);
alter table complaints add column if not exists responded_at timestamptz;
alter table complaints add constraint complaints_status_check
  check (status in ('open','in_progress','resolved','rejected'));

-- Lecture seule en direct ; toute écriture passe par les fonctions ci-dessous
drop policy if exists cp_owner on complaints;
drop policy if exists cp_admin on complaints;
create policy cp_owner_read on complaints for select using (owner_id = auth.uid());
create policy cp_admin_read on complaints for select using (is_admin());
create trigger audit_complaints after insert or update or delete on complaints
  for each row execute function log_change();

create or replace function submit_complaint(p_subject text, p_body text default null, p_order uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_subject text := trim(coalesce(p_subject, ''));
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if length(v_subject) < 3 or length(v_subject) > 120 then raise exception 'invalid_subject'; end if;
  if length(coalesce(p_body, '')) > 2000 then raise exception 'body_too_long'; end if;
  if p_order is not null and not exists (select 1 from orders where id = p_order and owner_id = auth.uid()) then
    raise exception 'order_not_found';
  end if;
  if (select count(*) from complaints where owner_id = auth.uid() and status in ('open','in_progress')) >= 5 then
    raise exception 'too_many_open';
  end if;
  insert into complaints (owner_id, order_id, subject, body)
  values (auth.uid(), p_order, v_subject, nullif(trim(coalesce(p_body, '')), ''))
  returning id into v_id;
  insert into notifications (user_id, title, body, route, dedupe_key)
  select p.id, 'Nouvelle réclamation', 'Une réclamation a été déposée.', '/admin/reclamations',
         'compl:' || v_id::text || ':' || p.id::text
  from profiles p where p.role in ('admin', 'super_admin')
  on conflict (dedupe_key) do nothing;
  return v_id;
end $$;

create or replace function admin_complaints(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select c.id, c.subject, c.body, c.status, c.response, c.created_at,
           o.full_name as owner_name, m.name as merchant
    from complaints c
    join profiles o on o.id = c.owner_id
    left join orders od on od.id = c.order_id
    left join merchants m on m.id = od.merchant_id
    where p_status is null or c.status = p_status
    order by c.created_at desc limit 100) x), '[]'::jsonb);
end $$;

create or replace function admin_answer_complaint(p_id uuid, p_status text, p_response text) returns void
language plpgsql security definer set search_path = public as $$
declare v_owner uuid; v_resp text := nullif(trim(coalesce(p_response, '')), '');
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('in_progress','resolved','rejected') then raise exception 'invalid_status'; end if;
  if p_status in ('resolved','rejected') and v_resp is null then raise exception 'response_required'; end if;
  update complaints
     set status = p_status, response = coalesce(v_resp, response),
         responded_by = auth.uid(), responded_at = now()
   where id = p_id and status in ('open','in_progress')
  returning owner_id into v_owner;
  if v_owner is null then raise exception 'complaint_unavailable'; end if;
  insert into notifications (user_id, title, body, route, dedupe_key)
  values (v_owner, 'Votre réclamation',
          case p_status when 'in_progress' then 'Votre réclamation est en cours d''examen.'
               else 'Une réponse à votre réclamation est disponible.' end,
          '/reclamations', 'complres:' || p_id::text || ':' || p_status)
  on conflict (dedupe_key) do nothing;
end $$;

revoke all on function submit_complaint, admin_complaints, admin_answer_complaint from public, anon;
grant execute on function submit_complaint, admin_complaints, admin_answer_complaint to authenticated;
