-- Services à domicile : catalogue, réservation (liée au calendrier), suivi.
-- À exécuter après 006 (has_support_scope) et 007.

alter table providers add column if not exists is_demo boolean not null default true;
alter table providers add constraint providers_category_check check (category in
  ('menage','jardinage','bricolage','plomberie','electricite','aide_domicile',
   'transport','accompagnement_medical','assistance_administrative'));
alter table providers add constraint providers_values_check check (
  (hourly_rate_cents is null or hourly_rate_cents >= 0) and (rating is null or rating between 0 and 5));

-- Une réservation crée un rendez-vous « intervention à domicile » dans le calendrier
alter table events add column if not exists booking_id uuid references service_bookings(id) on delete cascade;

-- Plus d'écriture directe : réservation / annulation passent par des fonctions contrôlées
drop policy if exists sb_all on service_bookings;
create policy sb_read on service_bookings for select using (
  owner_id = auth.uid() or has_family_permission(owner_id, 'manage_shopping') or is_admin());

create or replace function book_service(
  p_provider uuid, p_when timestamptz, p_notes text default null, p_owner uuid default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_owner uuid := coalesce(p_owner, auth.uid()); v_name text; v_active boolean; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if v_owner <> auth.uid() and not has_family_permission(v_owner, 'manage_shopping') then
    raise exception 'forbidden';
  end if;
  select name, is_active into v_name, v_active from providers where id = p_provider;
  if not found or not v_active then raise exception 'provider_unavailable'; end if;
  if p_when is null or p_when <= now() + interval '1 hour' then raise exception 'invalid_date'; end if;
  if length(coalesce(p_notes, '')) > 500 then raise exception 'notes_too_long'; end if;
  if exists (select 1 from service_bookings where owner_id = v_owner and provider_id = p_provider
             and scheduled_at = p_when and status in ('requested','confirmed')) then
    raise exception 'already_booked';
  end if;
  insert into service_bookings (owner_id, provider_id, booked_by, scheduled_at, notes)
  values (v_owner, p_provider, auth.uid(), p_when, nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_id;
  insert into events (owner_id, created_by, kind, title, starts_at, booking_id)
  values (v_owner, auth.uid(), 'home_service', 'Intervention : ' || v_name, p_when, v_id);
  return v_id;
end $$;

create or replace function cancel_service_booking(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update service_bookings set status = 'cancelled'
   where id = p_booking and status in ('requested','confirmed')
     and (owner_id = auth.uid() or has_family_permission(owner_id, 'manage_shopping'));
  if not found then raise exception 'booking_unavailable'; end if;
  delete from events where booking_id = p_booking;
end $$;

-- Administrateurs : liste (avec les coordonnées nécessaires à l'intervention) et statut
create or replace function admin_bookings(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(x order by x.scheduled_at) from (
    select b.id, pr.name as provider, pr.category, o.full_name as owner_name, o.phone,
           concat_ws(', ', nullif(o.address_line, ''), nullif(o.postal_code, ''), nullif(o.city, '')) as address,
           b.scheduled_at, b.status, b.notes
    from service_bookings b
    join providers pr on pr.id = b.provider_id
    join profiles o on o.id = b.owner_id
    where p_status is null or b.status = p_status
    order by b.scheduled_at limit 100) x), '[]'::jsonb);
end $$;

create or replace function admin_set_booking_status(p_booking uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('confirmed','done','cancelled') then raise exception 'invalid_status'; end if;
  update service_bookings set status = p_status where id = p_booking and status in ('requested','confirmed');
  if not found then raise exception 'booking_unavailable'; end if;
  if p_status = 'cancelled' then delete from events where booking_id = p_booking; end if;
end $$;

-- Notification de la personne (texte générique)
create or replace function notify_booking_status() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_body text;
begin
  if new.status is distinct from old.status and auth.uid() is distinct from new.owner_id then
    v_body := case new.status
      when 'confirmed' then 'Votre intervention à domicile est confirmée.'
      when 'cancelled' then 'Votre intervention à domicile a été annulée.'
      else null end;
    if v_body is not null then
      insert into notifications (user_id, title, body, route, dedupe_key)
      values (new.owner_id, 'Service à domicile', v_body, '/domicile/reservations',
              'booking:' || new.id::text || ':' || new.status)
      on conflict (dedupe_key) do nothing;
    end if;
  end if;
  return new;
end $$;
create trigger booking_status_notify after update of status on service_bookings
  for each row execute function notify_booking_status();

revoke all on function book_service, cancel_service_booking, admin_bookings, admin_set_booking_status
  from public, anon;
grant execute on function book_service, cancel_service_booking, admin_bookings, admin_set_booking_status
  to authenticated;

-- Prestataires de DÉMONSTRATION (fictifs)
insert into providers (name, category, description, hourly_rate_cents, rating, is_demo)
select v.* from (values
  ('Ménage Démo : Claire', 'menage', 'Ménage et repassage, produits fournis.', 2200, 4.8, true),
  ('Ménage Démo : Services Plus', 'menage', 'Entretien régulier du logement.', 1900, 4.3, true),
  ('Jardin Démo : Marc', 'jardinage', 'Tonte, taille de haies, désherbage.', 2800, 4.6, true),
  ('Bricolage Démo : Paul', 'bricolage', 'Petits travaux, montage de meubles.', 3000, 4.5, true),
  ('Plomberie Démo : Fuites Express', 'plomberie', 'Dépannage fuites et robinetterie.', 6500, 4.2, true),
  ('Électricité Démo : Courant Sûr', 'electricite', 'Prises, interrupteurs, mises aux normes.', 6000, 4.7, true),
  ('Aide à domicile Démo : Sophie', 'aide_domicile', 'Aide à la toilette, repas, compagnie.', 2600, 4.9, true),
  ('Transport Démo : Taxi Confort', 'transport', 'Accompagnement en voiture, rendez-vous.', 3500, 4.4, true),
  ('Accompagnement Démo : Julie', 'accompagnement_medical', 'Accompagnement aux consultations.', 2700, 4.8, true),
  ('Administratif Démo : Papiers Simples', 'assistance_administrative', 'Aide aux courriers et démarches.', 2400, 4.5, true)
) as v(name, category, description, hourly_rate_cents, rating, is_demo)
where not exists (select 1 from providers);
