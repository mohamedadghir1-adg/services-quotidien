-- Santé : médicaments, mutuelle, consentement.

-- Une prise ne peut être enregistrée qu'une fois par horaire planifié
alter table medication_intakes
  add constraint medication_intakes_unique unique (schedule_id, planned_at);
create index if not exists medication_schedules_med_idx on medication_schedules (medication_id);

-- Qui a enregistré / saisi : imposé par le serveur (non falsifiable par le client)
create or replace function set_recorded_by() returns trigger language plpgsql as $$
begin new.recorded_by := auth.uid(); return new; end $$;
create trigger intakes_recorded_by before insert on medication_intakes
  for each row execute function set_recorded_by();

create or replace function set_created_by() returns trigger language plpgsql as $$
begin new.created_by := auth.uid(); return new; end $$;
create trigger usages_created_by before insert on benefit_usages
  for each row execute function set_created_by();

-- Consentement explicite pour les données de santé (RGPD, art. 9)
create or replace function health_consent(p_owner uuid default null) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from profiles p
    where p.id = coalesce(p_owner, auth.uid())
      and p.consent_health_data_at is not null
      and (p.id = auth.uid() or has_family_permission(p.id, 'manage_health')));
$$;

create or replace function give_health_consent() returns void
language sql security definer set search_path = public as $$
  update profiles set consent_health_data_at = now()
  where id = auth.uid() and consent_health_data_at is null;
$$;
revoke all on function health_consent, give_health_consent from public, anon;
grant execute on function health_consent, give_health_consent to authenticated;

-- Liste de mutuelles à choisir (simple liste de noms : AUCUNE connexion à ces organismes)
insert into insurers (name)
select n from unnest(array['Harmonie Mutuelle','MGEN','Malakoff Humanis','AXA','Groupama',
                           'MAAF','MAIF','Alan','Autre mutuelle']) n
where not exists (select 1 from insurers);
