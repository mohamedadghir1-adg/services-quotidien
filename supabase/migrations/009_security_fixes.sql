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
