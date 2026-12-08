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
