-- Compte : export des données (RGPD, portabilité) et suppression (RGPD, effacement).

-- 1) Les références vers un compte supprimé ne doivent plus bloquer :
--    - données PERSONNELLES du compte (commandes, réclamations) : supprimées avec lui ;
--    - références « auteur » vers un autre compte (qui a créé / saisi / traité) : mises à NULL.
do $$
declare r record; v_con text;
begin
  for r in select * from (values
      ('events', 'created_by', 'set null'),
      ('orders', 'placed_by', 'set null'),
      ('service_bookings', 'booked_by', 'set null'),
      ('benefit_usages', 'created_by', 'set null'),
      ('medication_intakes', 'recorded_by', 'set null'),
      ('support_requests', 'assigned_to', 'set null'),
      ('support_interventions', 'advisor_id', 'set null'),
      ('support_grants', 'advisor_id', 'set null'),
      ('complaints', 'responded_by', 'set null'),
      ('orders', 'owner_id', 'cascade'),
      ('complaints', 'owner_id', 'cascade')
    ) as t(tbl, col, act) loop
    select c.conname into v_con from pg_constraint c
     where c.conrelid = ('public.' || r.tbl)::regclass and c.contype = 'f'
       and c.confrelid = 'public.profiles'::regclass
       and c.conkey = array[(select a.attnum from pg_attribute a
                             where a.attrelid = ('public.' || r.tbl)::regclass and a.attname = r.col)];
    if v_con is not null then
      execute format('alter table public.%I drop constraint %I', r.tbl, v_con);
    end if;
    if r.act = 'set null' then
      execute format('alter table public.%I alter column %I drop not null', r.tbl, r.col);
    end if;
    execute format('alter table public.%I add constraint %I foreign key (%I) references public.profiles(id) on delete %s',
                   r.tbl, r.tbl || '_' || r.col || '_fkey', r.col, r.act);
  end loop;
end $$;

-- Le « set null » est une mise à jour interne : elle ne doit pas être bloquée par le trigger anti-falsification
create or replace function keep_event_origin() returns trigger language plpgsql as $$
begin
  if pg_trigger_depth() > 1 then return new; end if;  -- action référentielle (suppression d'un compte)
  new.created_by := old.created_by; new.owner_id := old.owner_id;
  return new;
end $$;

-- 2) Export : uniquement les données de la personne connectée
create or replace function export_my_data() returns jsonb
language plpgsql stable security definer set search_path = public, auth as $$
declare v uuid := auth.uid();
begin
  if v is null then raise exception 'not_authenticated'; end if;
  return jsonb_build_object(
    'exported_at', now(),
    'email', (select email from auth.users where id = v),
    'profile', (select to_jsonb(p) from profiles p where p.id = v),
    'events', coalesce((select jsonb_agg(to_jsonb(e) - 'owner_id') from events e where e.owner_id = v), '[]'::jsonb),
    'reminders', coalesce((select jsonb_agg(to_jsonb(r)) from reminders r join events e on e.id = r.event_id
                           where e.owner_id = v), '[]'::jsonb),
    'medications', coalesce((select jsonb_agg(to_jsonb(m) - 'owner_id' || jsonb_build_object('schedules',
        coalesce((select jsonb_agg(to_jsonb(s)) from medication_schedules s where s.medication_id = m.id), '[]'::jsonb)))
        from medications m where m.owner_id = v), '[]'::jsonb),
    'medication_intakes', coalesce((select jsonb_agg(to_jsonb(i)) from medication_intakes i
        join medication_schedules s on s.id = i.schedule_id join medications m on m.id = s.medication_id
        where m.owner_id = v), '[]'::jsonb),
    'insurance', coalesce((select jsonb_agg(to_jsonb(u) - 'owner_id' || jsonb_build_object('benefits',
        coalesce((select jsonb_agg(to_jsonb(b) || jsonb_build_object('usages',
            coalesce((select jsonb_agg(to_jsonb(x)) from benefit_usages x where x.benefit_id = b.id), '[]'::jsonb)))
          from insurance_benefits b where b.user_insurance_id = u.id), '[]'::jsonb)))
        from user_insurance u where u.owner_id = v), '[]'::jsonb),
    'health_claims', coalesce((select jsonb_agg(to_jsonb(h) - 'owner_id') from health_claims h where h.owner_id = v), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(to_jsonb(o) - 'owner_id' || jsonb_build_object('items',
        coalesce((select jsonb_agg(to_jsonb(it)) from order_items it where it.order_id = o.id), '[]'::jsonb)))
        from orders o where o.owner_id = v), '[]'::jsonb),
    'budgets', coalesce((select jsonb_agg(to_jsonb(b) - 'owner_id') from budgets b where b.owner_id = v), '[]'::jsonb),
    'service_bookings', coalesce((select jsonb_agg(to_jsonb(s) - 'owner_id') from service_bookings s where s.owner_id = v), '[]'::jsonb),
    'family_links', coalesce((select jsonb_agg(jsonb_build_object('role', case when l.owner_id = v then 'titulaire' else 'proche' end,
        'status', l.status, 'permissions', l.permissions, 'invited_email', l.invited_email, 'created_at', l.created_at))
        from family_links l where l.owner_id = v or l.member_id = v), '[]'::jsonb),
    'support_requests', coalesce((select jsonb_agg(to_jsonb(r) - 'owner_id' - 'assigned_to') from support_requests r where r.owner_id = v), '[]'::jsonb),
    'complaints', coalesce((select jsonb_agg(to_jsonb(c) - 'owner_id' - 'responded_by') from complaints c where c.owner_id = v), '[]'::jsonb),
    'notifications', coalesce((select jsonb_agg(jsonb_build_object('title', n.title, 'body', n.body, 'created_at', n.created_at))
        from notifications n where n.user_id = v), '[]'::jsonb));
end $$;

-- 3) Suppression : confirmation explicite, pas de commande/réservation en cours, pas pour le personnel
create or replace function delete_my_account(p_confirm text) returns void
language plpgsql security definer set search_path = public, auth as $$
declare v_uid uuid := auth.uid(); v_role app_role;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_confirm is distinct from 'SUPPRIMER' then raise exception 'confirmation_required'; end if;
  select role into v_role from profiles where id = v_uid;
  if v_role is distinct from 'owner' then raise exception 'staff_cannot_delete'; end if;
  if exists (select 1 from orders where owner_id = v_uid
               and status in ('placed','confirmed','preparing','out_for_delivery'))
     or exists (select 1 from service_bookings where owner_id = v_uid
               and status in ('requested','confirmed') and scheduled_at > now()) then
    raise exception 'pending_orders';
  end if;
  delete from auth.users where id = v_uid;   -- supprime en cascade profil et données personnelles
  -- le journal de sécurité est conservé mais anonymisé
  update audit_logs set actor_id = null where actor_id = v_uid;
  update audit_logs set owner_id = null where owner_id = v_uid;
end $$;

revoke all on function export_my_data, delete_my_account from public, anon;
grant execute on function export_my_data, delete_my_account to authenticated;
