-- =====================================================================
-- Plateforme de services du quotidien : Schéma PostgreSQL (Supabase)
-- Partie 1 : socle. À exécuter dans l'éditeur SQL ou en migration.
-- ATTENTION : à faire valider (RGPD / HDS) avant mise en production.
-- =====================================================================

create extension if not exists "pgcrypto";

-- ---------- Types ----------
create type app_role as enum ('owner','family','advisor','admin','super_admin');
create type link_status as enum ('pending','accepted','revoked');
create type order_status as enum ('draft','placed','confirmed','preparing','out_for_delivery','delivered','cancelled');
create type payment_mode as enum ('merchant_direct','platform');
create type event_kind as enum ('medical','admin','personal','family','delivery','home_service');
create type support_status as enum ('open','assigned','in_progress','resolved','closed');
create type claim_status as enum ('declared','pending','confirmed','rejected');

-- ---------- Profils ----------
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role app_role not null default 'owner',
  full_name text not null,
  phone text,
  address_line text,
  postal_code text,
  city text,
  text_scale numeric(3,2) not null default 1.0 check (text_scale between 0.8 and 2.0),
  high_contrast boolean not null default false,
  consent_health_data_at timestamptz,      -- consentement explicite données de santé
  created_at timestamptz not null default now()
);

-- ---------- Famille ----------
create table family_links (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  member_id uuid references profiles(id) on delete cascade,
  invited_email text,
  status link_status not null default 'pending',
  -- permissions fines, modifiables par le titulaire
  permissions jsonb not null default
    '{"view_calendar":false,"edit_calendar":false,"manage_shopping":false,"place_orders":false,"view_budget":false,"manage_health":false}',
  created_at timestamptz not null default now(),
  unique (owner_id, member_id)
);

-- Fonction : le membre connecté a-t-il cette permission sur ce titulaire ?
create or replace function has_family_permission(p_owner uuid, p_perm text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from family_links
    where owner_id = p_owner and member_id = auth.uid()
      and status = 'accepted'
      and coalesce((permissions ->> p_perm)::boolean, false)
  );
$$;

create or replace function is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid()
                 and role in ('advisor','admin','super_admin'));
$$;

create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid()
                 and role in ('admin','super_admin'));
$$;

-- ---------- Commerces et catalogue (administrable) ----------
create table merchants (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null,                  -- supermarché, boulangerie, pharmacie...
  image_url text,
  payment_mode payment_mode not null default 'merchant_direct',
  connector text,                          -- nom d'un adaptateur autorisé, null = catalogue manuel
  is_active boolean not null default true,
  is_demo boolean not null default true    -- affichage « démonstration »
);

create table products (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references merchants(id) on delete cascade,
  name text not null,
  description text,
  price_cents integer not null check (price_cents >= 0),
  image_url text,
  category text,
  is_available boolean not null default true
);
create index on products (merchant_id);
create index on products using gin (to_tsvector('french', name || ' ' || coalesce(description,'')));

-- ---------- Commandes ----------
create table orders (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id),
  placed_by uuid not null references profiles(id),   -- titulaire ou proche
  merchant_id uuid not null references merchants(id),
  status order_status not null default 'draft',
  delivery_address text,
  delivery_slot tstzrange,
  total_cents integer not null default 0,
  payment_mode payment_mode not null,
  created_at timestamptz not null default now()
);
create index on orders (owner_id, created_at desc);

create table order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references orders(id) on delete cascade,
  product_id uuid not null references products(id),
  quantity integer not null check (quantity > 0),
  unit_price_cents integer not null check (unit_price_cents >= 0)
);

create table budgets (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  period text not null check (period in ('weekly','monthly')),
  amount_cents integer not null check (amount_cents > 0),
  alert_threshold numeric(3,2) not null default 0.80,
  unique (owner_id, period)
);

-- ---------- Santé ----------
create table insurers (                    -- mutuelles (liste administrable)
  id uuid primary key default gen_random_uuid(),
  name text not null,
  is_active boolean not null default true
);

create table user_insurance (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  insurer_id uuid not null references insurers(id),
  contract_ref text,
  valid_from date,
  valid_to date
);

create table insurance_benefits (          -- garanties / forfaits (saisis ou importés)
  id uuid primary key default gen_random_uuid(),
  user_insurance_id uuid not null references user_insurance(id) on delete cascade,
  category text not null check (category in
    ('osteopathie','psychologue','podologue','medecines_douces','optique','dentaire','audioprothese','prevention')),
  yearly_sessions_limit integer,           -- plafond en nombre de prestations
  yearly_amount_limit_cents integer,       -- plafond en euros
  period_start date not null,
  period_end date not null
);

create table benefit_usages (
  id uuid primary key default gen_random_uuid(),
  benefit_id uuid not null references insurance_benefits(id) on delete cascade,
  used_on date not null,
  claimed_cents integer,
  reimbursed_cents integer,
  status claim_status not null default 'declared',  -- jamais « acquis » sans 'confirmed'
  source text not null default 'manual' check (source in ('manual','pdf_import')),
  created_by uuid not null references profiles(id)
);

create view benefit_summary with (security_invoker = true) as
select b.id as benefit_id, b.category, b.yearly_sessions_limit,
       count(u.id) filter (where u.status <> 'rejected') as sessions_used,
       b.yearly_sessions_limit - count(u.id) filter (where u.status <> 'rejected') as sessions_left,
       coalesce(sum(u.reimbursed_cents) filter (where u.status = 'confirmed'),0) as confirmed_cents,
       max(u.used_on) as last_used_on
from insurance_benefits b left join benefit_usages u on u.benefit_id = b.id
group by b.id;

create table health_claims (               -- remboursements Assurance Maladie (import PDF / saisie)
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  kind text not null check (kind in ('medicament','consultation','examen','autre')),
  care_date date,
  reimbursed_cents integer,
  reimbursement_date date,
  status claim_status not null default 'declared',
  source text not null default 'manual' check (source in ('manual','pdf_import')),
  document_path text                       -- chemin Storage privé
);

create table medications (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  name text not null,
  dosage text,
  prescription_path text,                  -- ordonnance (Storage privé)
  notes text                               -- lecture seule côté app : jamais de modification de prescription
);

create table medication_schedules (
  id uuid primary key default gen_random_uuid(),
  medication_id uuid not null references medications(id) on delete cascade,
  time_of_day time not null,
  days_of_week smallint[] not null default '{1,2,3,4,5,6,7}'
);

create table medication_intakes (
  id uuid primary key default gen_random_uuid(),
  schedule_id uuid not null references medication_schedules(id) on delete cascade,
  planned_at timestamptz not null,
  taken_at timestamptz,
  recorded_by uuid references profiles(id)
);

-- ---------- Calendrier ----------
create table events (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  created_by uuid not null references profiles(id),
  kind event_kind not null,
  title text not null,
  starts_at timestamptz not null,
  ends_at timestamptz,
  location text,
  notes text
);
create index on events (owner_id, starts_at);

create table reminders (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references events(id) on delete cascade,
  offset_minutes integer not null,         -- 10080 = 1 sem., 1440 = veille, 120, 60
  sent_at timestamptz
);

create table device_tokens (
  user_id uuid not null references profiles(id) on delete cascade,
  fcm_token text not null,
  primary key (user_id, fcm_token)
);

-- ---------- Services à domicile ----------
create table providers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null,   -- menage, jardinage, plomberie, aide_domicile...
  description text,
  hourly_rate_cents integer,
  rating numeric(2,1),
  image_url text,
  is_active boolean not null default true
);

create table service_bookings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  provider_id uuid not null references providers(id),
  booked_by uuid not null references profiles(id),
  scheduled_at timestamptz not null,
  status text not null default 'requested'
    check (status in ('requested','confirmed','done','cancelled')),
  notes text
);

-- ---------- Assistance humaine ----------
create table support_requests (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id) on delete cascade,
  type text not null check (type in
    ('call_now','callback','message','account_setup','profile_help','order_help','calendar_help','insurance_setup')),
  message text,
  status support_status not null default 'open',
  assigned_to uuid references profiles(id),
  created_at timestamptz not null default now()
);

create table support_grants (               -- accès temporaire du conseiller aux données du titulaire
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references support_requests(id) on delete cascade,
  owner_id uuid not null references profiles(id) on delete cascade,
  advisor_id uuid not null references profiles(id),
  scopes text[] not null,                   -- ex: {'calendar','shopping'}
  expires_at timestamptz not null,
  revoked_at timestamptz
);

create table support_interventions (        -- historique des interventions
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references support_requests(id) on delete cascade,
  advisor_id uuid not null references profiles(id),
  summary text not null,
  created_at timestamptz not null default now()
);

create table complaints (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references profiles(id),
  order_id uuid references orders(id),
  subject text not null,
  body text,
  status text not null default 'open',
  created_at timestamptz not null default now()
);

-- ---------- Journal d'audit ----------
create table audit_logs (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor_id uuid,                             -- qui a agi (proche, conseiller...)
  owner_id uuid,                             -- pour le compte de qui
  table_name text not null,
  action text not null,
  row_id uuid
);

create or replace function log_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_owner uuid; v_row uuid;
begin
  v_row := coalesce((to_jsonb(new) ->> 'id'), (to_jsonb(old) ->> 'id'))::uuid;
  v_owner := coalesce((to_jsonb(new) ->> 'owner_id'), (to_jsonb(old) ->> 'owner_id'))::uuid;
  insert into audit_logs(actor_id, owner_id, table_name, action, row_id)
  values (auth.uid(), v_owner, tg_table_name, tg_op, v_row);
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['orders','events','medications','health_claims',
    'benefit_usages','user_insurance','service_bookings','support_grants','family_links']
  loop
    execute format('create trigger audit_%I after insert or update or delete on %I
                    for each row execute function log_change()', t, t);
  end loop;
end $$;

-- Création auto du profil à l'inscription
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- =====================================================================
-- RLS : activée partout
-- =====================================================================
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- Profils
create policy profiles_self on profiles for select using (id = auth.uid() or is_admin());
create policy profiles_update_self on profiles for update using (id = auth.uid())
  with check (id = auth.uid() and role = (select role from profiles where id = auth.uid()));

-- Famille : le titulaire gère, le membre voit son lien
create policy fl_owner_all on family_links for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy fl_member_read on family_links for select using (member_id = auth.uid());
create policy fl_member_accept on family_links for update using (member_id = auth.uid())
  with check (member_id = auth.uid());

-- Données publiques en lecture (catalogues)
create policy merchants_read on merchants for select using (is_active or is_admin());
create policy merchants_admin on merchants for all using (is_admin()) with check (is_admin());
create policy products_read on products for select using (true);
create policy products_admin on products for all using (is_admin()) with check (is_admin());
create policy providers_read on providers for select using (is_active or is_admin());
create policy providers_admin on providers for all using (is_admin()) with check (is_admin());
create policy insurers_read on insurers for select using (true);
create policy insurers_admin on insurers for all using (is_admin()) with check (is_admin());

-- Calendrier : titulaire, ou proche avec permission
create policy events_read on events for select using (
  owner_id = auth.uid() or has_family_permission(owner_id,'view_calendar'));
create policy events_write on events for insert with check (
  created_by = auth.uid() and (owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar')));
create policy events_update on events for update using (
  owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar'));
create policy events_delete on events for delete using (
  owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar'));
create policy reminders_all on reminders for all using (
  exists (select 1 from events e where e.id = event_id and e.owner_id = auth.uid()));

-- Commandes
create policy orders_read on orders for select using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_shopping')
  or has_family_permission(owner_id,'view_budget') or is_admin());
create policy orders_insert on orders for insert with check (
  placed_by = auth.uid() and (owner_id = auth.uid() or has_family_permission(owner_id,'place_orders')));
create policy orders_update on orders for update using (
  owner_id = auth.uid() or has_family_permission(owner_id,'place_orders') or is_admin());
create policy items_all on order_items for all using (
  exists (select 1 from orders o where o.id = order_id and
    (o.owner_id = auth.uid() or has_family_permission(o.owner_id,'manage_shopping') or is_admin())));
create policy budgets_read on budgets for select using (
  owner_id = auth.uid() or has_family_permission(owner_id,'view_budget'));
create policy budgets_write on budgets for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- Santé : titulaire, ou proche avec 'manage_health'
create policy ui_all on user_insurance for all using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_health'))
  with check (owner_id = auth.uid() or has_family_permission(owner_id,'manage_health'));
create policy ib_all on insurance_benefits for all using (
  exists (select 1 from user_insurance u where u.id = user_insurance_id and
    (u.owner_id = auth.uid() or has_family_permission(u.owner_id,'manage_health'))));
create policy bu_all on benefit_usages for all using (
  exists (select 1 from insurance_benefits b join user_insurance u on u.id = b.user_insurance_id
          where b.id = benefit_id and
          (u.owner_id = auth.uid() or has_family_permission(u.owner_id,'manage_health'))));
create policy hc_all on health_claims for all using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_health'));
create policy med_all on medications for all using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_health'));
create policy ms_all on medication_schedules for all using (
  exists (select 1 from medications m where m.id = medication_id and
    (m.owner_id = auth.uid() or has_family_permission(m.owner_id,'manage_health'))));
create policy mi_all on medication_intakes for all using (
  exists (select 1 from medication_schedules s join medications m on m.id = s.medication_id
          where s.id = schedule_id and
          (m.owner_id = auth.uid() or has_family_permission(m.owner_id,'manage_health'))));

-- Services à domicile
create policy sb_all on service_bookings for all using (
  owner_id = auth.uid() or has_family_permission(owner_id,'manage_shopping') or is_admin());

-- Appareils
create policy dt_self on device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Assistance : le titulaire crée/voit ; les conseillers voient les demandes ; accès données via grants
create policy sr_owner on support_requests for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy sr_staff_read on support_requests for select using (is_staff());
create policy sr_staff_update on support_requests for update using (is_staff());
create policy sg_owner on support_grants for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy sg_advisor_read on support_grants for select using (advisor_id = auth.uid());
create policy si_staff on support_interventions for all using (is_staff()) with check (advisor_id = auth.uid());
create policy si_owner_read on support_interventions for select using (
  exists (select 1 from support_requests r where r.id = request_id and r.owner_id = auth.uid()));
create policy cp_owner on complaints for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy cp_admin on complaints for all using (is_admin());

-- Journal : lecture admin ou titulaire concerné ; écriture uniquement par triggers
create policy al_read on audit_logs for select using (is_admin() or owner_id = auth.uid());

-- Données de test (clairement marquées démo)
insert into merchants (name, category, is_demo) values
  ('Boulangerie Démo','boulangerie',true),
  ('Primeur Démo','primeur',true),
  ('Pharmacie Démo','pharmacie',true);
