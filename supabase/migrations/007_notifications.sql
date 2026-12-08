-- Notifications push (Firebase Cloud Messaging) : file d'attente + génération automatique.
-- Confidentialité : le TEXTE des notifications reste générique (jamais de nom de médicament,
-- de médecin ou de montant), car il s'affiche sur l'écran verrouillé.

alter table profiles add column if not exists timezone text not null default 'Europe/Paris';

create table notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  title text not null,
  body text not null,
  route text,                       -- écran à ouvrir au toucher
  dedupe_key text unique,           -- évite les doublons
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  attempts int not null default 0,
  error text
);
create index notifications_pending_idx on notifications (created_at) where sent_at is null;
alter table notifications enable row level security;
create policy notifications_own_read on notifications for select using (user_id = auth.uid());

-- ---------- Appareils ----------
create or replace function register_device_token(p_token text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or coalesce(length(p_token), 0) < 20 then raise exception 'invalid_token'; end if;
  -- un appareil = une personne : on retire le jeton d'un éventuel ancien utilisateur
  delete from device_tokens where fcm_token = p_token and user_id <> auth.uid();
  insert into device_tokens (user_id, fcm_token) values (auth.uid(), p_token) on conflict do nothing;
end $$;

create or replace function unregister_device_token(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from device_tokens where user_id = auth.uid() and fcm_token = p_token;
$$;
revoke all on function register_device_token, unregister_device_token from public, anon;
grant execute on function register_device_token, unregister_device_token to authenticated;

-- ---------- Génération des rappels (appelée chaque minute par la fonction d'envoi) ----------
create or replace function enqueue_due_notifications() returns int
language plpgsql security definer set search_path = public as $$
declare total int := 0; c int;
begin
  -- 1) Rappels de rendez-vous
  with due as (
    select r.id as rid, e.owner_id, r.offset_minutes
    from reminders r join events e on e.id = r.event_id
    where r.sent_at is null
      and e.starts_at - make_interval(mins => r.offset_minutes) <= now()
      and e.starts_at > now() - interval '2 hours'
  ), ins as (
    insert into notifications (user_id, title, body, route, dedupe_key)
    select owner_id, 'Rappel de rendez-vous',
      case when offset_minutes >= 10080 then 'Vous avez un rendez-vous dans une semaine.'
           when offset_minutes = 1440 then 'Vous avez un rendez-vous demain.'
           when offset_minutes >= 120 then 'Vous avez un rendez-vous dans ' || (offset_minutes / 60)::text || ' heures.'
           else 'Vous avez un rendez-vous dans ' || offset_minutes::text || ' minutes.' end,
      '/calendrier', 'rem:' || rid::text
    from due on conflict (dedupe_key) do nothing returning 1
  ), upd as (
    update reminders set sent_at = now() where id in (select rid from due) returning 1
  )
  select count(*) into c from ins;
  total := total + c;

  -- 2) Rappels de prise de médicament (heure locale de la personne), dans les 30 min suivant l'horaire
  with due as (
    select s.id as sid, m.owner_id, p.timezone,
           ((now() at time zone p.timezone)::date + s.time_of_day) as planned_local
    from medication_schedules s
    join medications m on m.id = s.medication_id
    join profiles p on p.id = m.owner_id
    where extract(isodow from (now() at time zone p.timezone))::int = any (s.days_of_week::int[])
      and (now() at time zone p.timezone) >= ((now() at time zone p.timezone)::date + s.time_of_day)
      and (now() at time zone p.timezone) <  ((now() at time zone p.timezone)::date + s.time_of_day) + interval '30 minutes'
  ), ins as (
    insert into notifications (user_id, title, body, route, dedupe_key)
    select d.owner_id, 'Rappel de médicament', 'Il est l''heure de prendre votre traitement.',
           '/medicaments', 'med:' || d.sid::text || ':' || d.planned_local::date::text
    from due d
    where not exists (select 1 from medication_intakes i
                      where i.schedule_id = d.sid and i.taken_at is not null
                        and i.planned_at = (d.planned_local at time zone d.timezone))
    on conflict (dedupe_key) do nothing returning 1
  )
  select count(*) into c from ins;
  total := total + c;
  return total;
end $$;

-- ---------- Envoi : réservé à la fonction serveur (service_role) ----------
create or replace function claim_notifications(p_limit int default 100)
returns table (id uuid, title text, body text, route text, tokens text[])
language sql security definer set search_path = public as $$
  with c as (
    update notifications n set attempts = n.attempts + 1
    where n.id in (select x.id from notifications x
                   where x.sent_at is null and x.attempts < 5
                   order by x.created_at limit p_limit for update skip locked)
    returning n.id, n.user_id, n.title, n.body, n.route
  )
  select c.id, c.title, c.body, c.route,
         coalesce(array(select d.fcm_token from device_tokens d where d.user_id = c.user_id), '{}'::text[])
  from c;
$$;

create or replace function mark_notification(p_id uuid, p_ok boolean, p_error text) returns void
language sql security definer set search_path = public as $$
  update notifications set sent_at = case when p_ok then now() end, error = p_error where id = p_id;
$$;

create or replace function delete_dead_token(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from device_tokens where fcm_token = p_token;
$$;

revoke all on function enqueue_due_notifications, claim_notifications, mark_notification, delete_dead_token
  from public, anon, authenticated;
grant execute on function enqueue_due_notifications, claim_notifications, mark_notification, delete_dead_token
  to service_role;

-- ---------- Événements ----------
-- Nouvelle demande d'aide -> conseillers et administrateurs
create or replace function notify_staff_new_request() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into notifications (user_id, title, body, route, dedupe_key)
  select p.id,
         case when new.type = 'call_now' then 'Appel immédiat demandé' else 'Nouvelle demande d''aide' end,
         'Une personne demande de l''aide.', '/admin/aide', 'req:' || new.id::text || ':' || p.id::text
  from profiles p where p.role in ('advisor', 'admin', 'super_admin')
  on conflict (dedupe_key) do nothing;
  return new;
end $$;
create trigger support_request_notify after insert on support_requests
  for each row execute function notify_staff_new_request();

-- Demande prise en charge -> la personne
create or replace function notify_owner_request_taken() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.assigned_to is not null and new.assigned_to is distinct from old.assigned_to then
    insert into notifications (user_id, title, body, route, dedupe_key)
    values (new.owner_id, 'Un conseiller vous aide', 'Votre demande d''aide a été prise en charge.',
            '/aide', 'taken:' || new.id::text || ':' || new.assigned_to::text)
    on conflict (dedupe_key) do nothing;
  end if;
  return new;
end $$;
create trigger support_request_taken after update of assigned_to on support_requests
  for each row execute function notify_owner_request_taken();

-- Changement de statut d'une commande -> la personne
create or replace function notify_order_status() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_body text;
begin
  if new.status is distinct from old.status then
    v_body := case new.status
      when 'confirmed' then 'Votre commande est confirmée.'
      when 'preparing' then 'Votre commande est en préparation.'
      when 'out_for_delivery' then 'Votre commande est en cours de livraison.'
      when 'delivered' then 'Votre commande a été livrée.'
      when 'cancelled' then 'Votre commande a été annulée.'
      else null end;
    if v_body is not null then
      insert into notifications (user_id, title, body, route, dedupe_key)
      values (new.owner_id, 'Votre commande', v_body, '/commandes', 'order:' || new.id::text || ':' || new.status::text)
      on conflict (dedupe_key) do nothing;
    end if;
  end if;
  return new;
end $$;
create trigger order_status_notify after update of status on orders
  for each row execute function notify_order_status();
