-- المرحلة 3: المخزون المركزي. رفع بيانات الأدمن مرة واحدة (idempotent)، واستلام مخزون جديد كأمر.
-- المعرّف السحابي للصنف/الزبون/الدفعة = sync_uuid المحلي، فيبقى الربط ثابتاً بين الجهاز والمركز.

create or replace function public.import_snapshot(p_shop uuid, p_command uuid, p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_inserted int; v_prev jsonb; v_result jsonb;
  p jsonb; b jsonb; c jsonb; v_id uuid; v_exists boolean; v_qty numeric; v_sum numeric; v_bq numeric;
  n_new_p int := 0; n_upd_p int := 0; n_new_c int := 0; n_upd_c int := 0;
  t_stock numeric := 0; t_bal numeric := 0;
begin
  if v_uid is null or not private.is_admin(p_shop) then
    raise exception 'admin only' using errcode = '42501';
  end if;

  insert into public.processed_commands(command_uuid, shop_id, user_id, kind)
    values (p_command, p_shop, v_uid, 'import_snapshot') on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    select result into v_prev from public.processed_commands
      where command_uuid = p_command and shop_id = p_shop and user_id = v_uid;
    if v_prev is null then raise exception 'command id already used'; end if;
    return v_prev || jsonb_build_object('duplicate', true);
  end if;

  for p in select * from jsonb_array_elements(coalesce(p_payload->'products', '[]'::jsonb)) loop
    v_id := (p->>'id')::uuid;
    select exists (select 1 from public.products where id = v_id) into v_exists;
    if v_exists and not exists (select 1 from public.products where id = v_id and shop_id = p_shop) then
      raise exception 'product belongs to another shop';
    end if;
    if v_exists then
      update public.products set
        name = coalesce(p->>'name', name),
        barcode = p->>'barcode', unit = p->>'unit',
        sale_price = coalesce((p->>'sale_price')::numeric, sale_price),
        buy_price = coalesce((p->>'buy_price')::numeric, buy_price),
        min_offline_stock = coalesce((p->>'min_offline_stock')::numeric, min_offline_stock),
        active = coalesce((p->>'active')::boolean, active),
        updated_at = now()
      where id = v_id;
      n_upd_p := n_upd_p + 1;   -- المخزون المركزي لا يُمَس أبداً للصنف الموجود
    else
      insert into public.products(id, shop_id, name, barcode, unit, sale_price, buy_price, min_offline_stock, active)
        values (v_id, p_shop, p->>'name', p->>'barcode', p->>'unit',
                coalesce((p->>'sale_price')::numeric, 0), coalesce((p->>'buy_price')::numeric, 0),
                coalesce((p->>'min_offline_stock')::numeric, 0), coalesce((p->>'active')::boolean, true));
      v_sum := 0;
      for b in select * from jsonb_array_elements(coalesce(p->'batches', '[]'::jsonb)) loop
        v_bq := coalesce((b->>'qty')::numeric, 0);
        if v_bq > 0 then
          insert into public.stock_batches(shop_id, product_id, qty_remaining, unit_cost, expiry_date)
            values (p_shop, v_id, v_bq, coalesce((b->>'unit_cost')::numeric, 0), nullif(b->>'expiry_date','')::date);
          v_sum := v_sum + v_bq;
        end if;
      end loop;
      v_qty := coalesce((p->>'quantity')::numeric, 0);
      if v_qty > v_sum then   -- كمية بلا دفعات (مخزون قديم): دفعة بلا انتهاء بسعر الشراء
        insert into public.stock_batches(shop_id, product_id, qty_remaining, unit_cost)
          values (p_shop, v_id, v_qty - v_sum, coalesce((p->>'buy_price')::numeric, 0));
        v_sum := v_qty;
      end if;
      update public.products set stock_qty = v_sum where id = v_id;
      t_stock := t_stock + v_sum;
      n_new_p := n_new_p + 1;
    end if;
  end loop;

  for c in select * from jsonb_array_elements(coalesce(p_payload->'customers', '[]'::jsonb)) loop
    v_id := (c->>'id')::uuid;
    select exists (select 1 from public.customers where id = v_id) into v_exists;
    if v_exists and not exists (select 1 from public.customers where id = v_id and shop_id = p_shop) then
      raise exception 'customer belongs to another shop';
    end if;
    if v_exists then
      update public.customers set name = coalesce(c->>'name', name), phone = c->>'phone', updated_at = now()
        where id = v_id;
      n_upd_c := n_upd_c + 1;
    else
      insert into public.customers(id, shop_id, name, phone, balance, created_by)
        values (v_id, p_shop, c->>'name', c->>'phone', coalesce((c->>'balance')::numeric, 0), v_uid);
      t_bal := t_bal + coalesce((c->>'balance')::numeric, 0);
      n_new_c := n_new_c + 1;
    end if;
  end loop;

  v_result := jsonb_build_object('products_new', n_new_p, 'products_updated', n_upd_p,
    'customers_new', n_new_c, 'customers_updated', n_upd_c,
    'stock_added', t_stock, 'balance_added', t_bal, 'duplicate', false);
  update public.processed_commands set result = v_result where command_uuid = p_command;
  perform private.write_audit(p_shop, v_uid, null, 'snapshot.import', 'shops', p_shop::text, v_result);
  return v_result;
end $$;

-- استلام مخزون جديد (فاتورة شراء الأدمن): دفعة جديدة وزيادة الكمية المركزية
create or replace function public.receive_stock(
  p_shop uuid, p_command uuid, p_product uuid, p_qty numeric,
  p_unit_cost numeric, p_expiry date, p_ref text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid()); v_inserted int; v_prev jsonb; v_result jsonb; v_stock numeric;
begin
  if v_uid is null or not private.is_admin(p_shop) then
    raise exception 'admin only' using errcode = '42501';
  end if;
  if p_qty is null or p_qty <= 0 then raise exception 'invalid quantity'; end if;
  insert into public.processed_commands(command_uuid, shop_id, user_id, kind)
    values (p_command, p_shop, v_uid, 'receive_stock') on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    select result into v_prev from public.processed_commands
      where command_uuid = p_command and shop_id = p_shop and user_id = v_uid;
    if v_prev is null then raise exception 'command id already used'; end if;
    return v_prev || jsonb_build_object('duplicate', true);
  end if;
  perform 1 from public.products where id = p_product and shop_id = p_shop for update;
  if not found then raise exception 'product not found'; end if;
  insert into public.stock_batches(shop_id, product_id, qty_remaining, unit_cost, expiry_date)
    values (p_shop, p_product, p_qty, coalesce(p_unit_cost, 0), p_expiry);
  update public.products set stock_qty = stock_qty + p_qty, updated_at = now()
    where id = p_product returning stock_qty into v_stock;
  v_result := jsonb_build_object('product_id', p_product, 'stock_qty', v_stock, 'duplicate', false);
  update public.processed_commands set result = v_result where command_uuid = p_command;
  perform private.write_audit(p_shop, v_uid, null, 'stock.receive', 'products', p_product::text,
    jsonb_build_object('qty', p_qty, 'unit_cost', p_unit_cost, 'expiry', p_expiry, 'ref', p_ref));
  return v_result;
end $$;

-- مجاميع المركز للمقارنة مع الجهاز بعد الرفع
create or replace function public.shop_totals(p_shop uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin(p_shop) then raise exception 'admin only' using errcode = '42501'; end if;
  return jsonb_build_object(
    'products', (select count(*) from public.products where shop_id = p_shop and deleted_at is null),
    'stock_qty', (select coalesce(sum(stock_qty), 0) from public.products where shop_id = p_shop),
    'batch_qty', (select coalesce(sum(qty_remaining), 0) from public.stock_batches where shop_id = p_shop),
    'customers', (select count(*) from public.customers where shop_id = p_shop and deleted_at is null),
    'balances', (select coalesce(sum(balance), 0) from public.customers where shop_id = p_shop));
end $$;

-- ملخص المبيعات لكل نقطة بيع (أدمن)
create or replace function public.pos_sales_summary(p_shop uuid, p_from timestamptz, p_to timestamptz)
returns table(pos_id uuid, pos_code text, pos_name text, sales_count bigint, total numeric, paid numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin(p_shop) then raise exception 'admin only' using errcode = '42501'; end if;
  return query
    select p.id, p.code, p.name, count(s.id), coalesce(sum(s.total), 0), coalesce(sum(s.paid), 0)
    from public.pos_points p
    left join public.sales s on s.pos_id = p.id and s.created_at >= p_from and s.created_at < p_to
    where p.shop_id = p_shop group by p.id, p.code, p.name order by p.code;
end $$;

revoke all on function public.import_snapshot(uuid,uuid,jsonb), public.receive_stock(uuid,uuid,uuid,numeric,numeric,date,text),
  public.shop_totals(uuid), public.pos_sales_summary(uuid,timestamptz,timestamptz) from public, anon;
grant execute on function public.import_snapshot(uuid,uuid,jsonb), public.receive_stock(uuid,uuid,uuid,numeric,numeric,date,text),
  public.shop_totals(uuid), public.pos_sales_summary(uuid,timestamptz,timestamptz) to authenticated;
