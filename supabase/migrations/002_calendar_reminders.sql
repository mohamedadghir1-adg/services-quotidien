-- Rappels : un proche autorisé (edit_calendar) doit pouvoir gérer les rappels d'un rendez-vous.
drop policy if exists reminders_all on reminders;
create policy reminders_all on reminders for all
  using (exists (select 1 from events e where e.id = event_id
         and (e.owner_id = auth.uid() or has_family_permission(e.owner_id,'edit_calendar'))))
  with check (exists (select 1 from events e where e.id = event_id
         and (e.owner_id = auth.uid() or has_family_permission(e.owner_id,'edit_calendar'))));

-- Rappels à envoyer (utilisé plus tard par la fonction d'envoi FCM, via service_role)
create or replace view due_reminders as
select r.id as reminder_id, e.owner_id, e.title, e.starts_at, r.offset_minutes
from reminders r join events e on e.id = r.event_id
where r.sent_at is null
  and e.starts_at - make_interval(mins => r.offset_minutes) <= now()
  and e.starts_at > now() - interval '1 day';
revoke all on due_reminders from anon, authenticated;
