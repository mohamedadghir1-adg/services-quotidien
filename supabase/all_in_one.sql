-- Mon Quotidien : schéma complet (schema.sql + migrations 002 à 012).
-- À coller en une seule fois dans Supabase > SQL Editor > Run. Généré automatiquement.


-- ======================== schema.sql ========================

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


-- ======================== 002_calendar_reminders.sql ========================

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


-- ======================== 003_shopping.sql ========================

-- Commande : calcul des prix CÔTÉ SERVEUR (le client ne peut pas fixer un prix).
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
  if v_owner <> auth.uid() and not has_family_permission(v_owner, 'place_orders') then
    raise exception 'forbidden';
  end if;
  select payment_mode, is_active into v_mode, v_active from merchants where id = p_merchant;
  if not found or not v_active then raise exception 'merchant_unavailable'; end if;
  -- Paiement via la plateforme (Stripe) pas encore branché : refusé plutôt que simulé.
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
revoke all on function place_order from public, anon;
grant execute on function place_order to authenticated;

-- Les clients ne créent plus de commandes directement : uniquement via place_order().
drop policy if exists orders_insert on orders;
drop policy if exists items_all on order_items;
create policy items_read on order_items for select using (
  exists (select 1 from orders o where o.id = order_id and
    (o.owner_id = auth.uid() or has_family_permission(o.owner_id,'manage_shopping') or is_admin())));

-- Produits de DÉMONSTRATION (commerces marqués is_demo)
insert into products (merchant_id, name, description, price_cents, category)
select m.id, p.name, p.descr, p.price, p.cat from merchants m join (values
  ('Boulangerie Démo','Baguette tradition','Baguette croustillante',130,'pain'),
  ('Boulangerie Démo','Croissant','Pur beurre',120,'viennoiserie'),
  ('Boulangerie Démo','Pain de campagne','Environ 800 g',420,'pain'),
  ('Primeur Démo','Pommes (1 kg)','Pommes de saison',290,'fruits'),
  ('Primeur Démo','Carottes (1 kg)','Carottes de pays',190,'légumes'),
  ('Primeur Démo','Salade verte','Pièce',150,'légumes'),
  ('Pharmacie Démo','Paracétamol 500 mg','Boîte de 16 comprimés',260,'santé'),
  ('Pharmacie Démo','Sérum physiologique','Boîte de 40 unidoses',410,'santé')
) as p(mname,name,descr,price,cat) on p.mname = m.name
where not exists (select 1 from products x where x.merchant_id = m.id and x.name = p.name);


-- ======================== 004_family.sql ========================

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


-- ======================== 005_health.sql ========================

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


-- ======================== 006_backoffice.sql ========================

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


-- ======================== 007_notifications.sql ========================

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


-- ======================== 008_home_services.sql ========================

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


-- ======================== 009_security_fixes.sql ========================

-- Correctifs de sécurité issus des tests automatisés (supabase/tests/).

-- Les règles de sécurité appellent cette fonction avec les droits de l'utilisateur connecté
grant execute on function has_support_scope to authenticated;

-- 1) Commandes : un utilisateur ne peut plus modifier lui-même statut, total, etc.
--    (avant : policy orders_update). Le statut passe par l'administration, l'annulation par cancel_order().
drop policy if exists orders_update on orders;

create or replace function cancel_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update orders set status = 'cancelled'
   where id = p_order and status = 'placed'
     and (owner_id = auth.uid() or has_family_permission(owner_id, 'place_orders'));
  if not found then raise exception 'order_unavailable'; end if;
end $$;
revoke all on function cancel_order from public, anon;
grant execute on function cancel_order to authenticated;

-- Pas de notification à la personne pour sa propre action
create or replace function notify_order_status() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_body text;
begin
  if new.status is distinct from old.status and auth.uid() is distinct from new.owner_id then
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

-- 2) Rendez-vous : impossible de réattribuer un rendez-vous ou de falsifier son auteur
drop policy if exists events_update on events;
create policy events_update on events for update
  using (owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar') or has_support_scope(owner_id,'calendar'))
  with check (owner_id = auth.uid() or has_family_permission(owner_id,'edit_calendar') or has_support_scope(owner_id,'calendar'));
create or replace function keep_event_origin() returns trigger language plpgsql as $$
begin new.created_by := old.created_by; new.owner_id := old.owner_id; return new; end $$;
create trigger events_keep_origin before update on events
  for each row execute function keep_event_origin();

-- 3) Historique des interventions : ajout seulement (ni modification, ni suppression)
drop policy if exists si_staff on support_interventions;
create policy si_staff_read on support_interventions for select using (is_staff());
create policy si_staff_insert on support_interventions for insert
  with check (is_staff() and advisor_id = auth.uid());

-- 4) Fuseau horaire : une valeur invalide bloquerait les rappels de TOUS les utilisateurs
create or replace function check_timezone() returns trigger language plpgsql as $$
begin
  if not exists (select 1 from pg_timezone_names where name = new.timezone) then
    raise exception 'invalid_timezone';
  end if;
  return new;
end $$;
create trigger profiles_check_timezone before insert or update of timezone on profiles
  for each row execute function check_timezone();

-- 5) Catalogue : produits visibles uniquement pour les commerces actifs
drop policy if exists products_read on products;
create policy products_read on products for select using (
  is_admin() or exists (select 1 from merchants m where m.id = merchant_id and m.is_active));


-- ======================== 010_complaints.sql ========================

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


-- ======================== 011_account.sql ========================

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


-- ======================== 012_hardening.sql ========================

-- Durcissement (recommandations du contrôle de sécurité Supabase).

-- Fonctions de déclencheur : elles ne doivent jamais être appelables à la main (API /rpc).
-- Un déclencheur s'exécute sans ce droit : il n'est vérifié qu'à la création du déclencheur.
revoke all on function handle_new_user, log_change, notify_staff_new_request, notify_owner_request_taken,
  notify_order_status, notify_booking_status from public, anon, authenticated;

-- Chemin de recherche fixé pour les fonctions de déclencheur restantes
alter function check_timezone() set search_path = '';
alter function keep_event_origin() set search_path = '';
alter function set_created_by() set search_path = '';
alter function set_recorded_by() set search_path = '';
