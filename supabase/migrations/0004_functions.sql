-- المرحلة 1 / الملف 4: عمليات الخادم. كل دالة تتحقق من هوية المستدعي ودوره من الجدول لا من العميل.

-- إنشاء نقطة بيع (أدمن فقط)
create or replace function public.create_pos(p_shop uuid, p_code text, p_name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := (select auth.uid()); v_id uuid;
begin
  if v_uid is null or not private.is_admin(p_shop) then
    raise exception 'admin only' using errcode = '42501';
  end if;
  if coalesce(trim(p_code), '') = '' or coalesce(trim(p_name), '') = '' then
    raise exception 'code and name required';
  end if;
  insert into public.pos_points(shop_id, code, name) values (p_shop, trim(p_code), trim(p_name))
    returning id into v_id;
  perform private.write_audit(p_shop, v_uid, null, 'pos.create', 'pos_points', v_id::text,
    jsonb_build_object('code', p_code, 'name', p_name));
  return v_id;
end $$;

-- بيع: أمر idempotent. السعر من الخادم، والخصم FEFO بقفل الصفوف، والتكلفة تُحسب في الخادم.
-- p_items مثال: [{"product_id":"...","qty":2}]
create or replace function public.create_sale(
  p_shop uuid, p_command uuid, p_pos uuid, p_customer uuid,
  p_payment text, p_paid numeric, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_role text; v_member_pos uuid; v_pos uuid;
  v_code text; v_seq bigint; v_sale uuid := gen_random_uuid(); v_sale_no text;
  v_total numeric(14,2) := 0; v_paid numeric(14,2); v_debt numeric(14,2);
  v_it record; v_prod record; v_batch record;
  v_need numeric; v_take numeric; v_cost numeric; v_line numeric(14,2);
  v_item_id uuid; v_short_total numeric := 0; v_inserted int;
  v_prev jsonb; v_result jsonb;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;

  select m.role, m.pos_id into v_role, v_member_pos
    from public.shop_members m where m.shop_id = p_shop and m.user_id = v_uid and m.active;
  if v_role is null then raise exception 'not a member' using errcode = '42501'; end if;

  v_pos := case when v_role = 'seller' then v_member_pos else p_pos end;
  if v_pos is null then raise exception 'pos required'; end if;
  perform 1 from public.pos_points where id = v_pos and shop_id = p_shop and active;
  if not found then raise exception 'pos not found or inactive'; end if;

  if p_payment is null or p_payment not in ('cash','card','transfer','other') then
    raise exception 'invalid payment method';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'items required';
  end if;

  -- منع التكرار: الأمر نفسه مرتين = نتيجة واحدة
  insert into public.processed_commands(command_uuid, shop_id, user_id, kind)
    values (p_command, p_shop, v_uid, 'create_sale') on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    select result into v_prev from public.processed_commands
      where command_uuid = p_command and shop_id = p_shop and user_id = v_uid;
    if v_prev is null then raise exception 'command id already used'; end if;
    return v_prev || jsonb_build_object('duplicate', true);
  end if;

  -- ترقيم لكل نقطة بيع (يقفل صف النقطة حتى نهاية العملية)
  update public.pos_points set sale_seq = sale_seq + 1
    where id = v_pos returning code, sale_seq into v_code, v_seq;
  v_sale_no := v_code || '-' || lpad(v_seq::text, 6, '0');

  insert into public.sales(id, shop_id, pos_id, sale_no, seller_id, customer_id,
                           total, paid, payment_method, command_uuid)
    values (v_sale, p_shop, v_pos, v_sale_no, v_uid, p_customer, 0, 0, p_payment, p_command);

  -- ترتيب ثابت حسب الصنف لتفادي التشابك (deadlock) بين عمليات متزامنة
  for v_it in
    select (e->>'product_id')::uuid as pid, sum((e->>'qty')::numeric) as qty
      from jsonb_array_elements(p_items) e group by 1 order by 1
  loop
    if v_it.qty is null or v_it.qty <= 0 then raise exception 'invalid quantity'; end if;

    select * into v_prod from public.products
      where id = v_it.pid and shop_id = p_shop and active and deleted_at is null for update;
    if not found then raise exception 'product not found: %', v_it.pid; end if;

    v_line := round(v_prod.sale_price * v_it.qty, 2);
    v_total := v_total + v_line;
    v_item_id := gen_random_uuid();
    insert into public.sale_items(id, sale_id, shop_id, product_id, product_name, qty, unit_price, line_total)
      values (v_item_id, v_sale, p_shop, v_prod.id, v_prod.name, v_it.qty, v_prod.sale_price, v_line);

    -- FEFO: الأقرب انتهاءً أولاً، وتُستثنى المنتهية الصلاحية
    v_need := v_it.qty; v_cost := 0;
    for v_batch in
      select b.id, b.qty_remaining, b.unit_cost from public.stock_batches b
       where b.product_id = v_prod.id and b.shop_id = p_shop and b.qty_remaining > 0
         and (b.expiry_date is null or b.expiry_date >= current_date)
       order by b.expiry_date nulls last, b.received_at, b.id for update
    loop
      exit when v_need <= 0;
      v_take := least(v_need, v_batch.qty_remaining);
      update public.stock_batches set qty_remaining = qty_remaining - v_take where id = v_batch.id;
      insert into public.sale_item_batch_allocations(sale_item_id, shop_id, batch_id, qty, unit_cost)
        values (v_item_id, p_shop, v_batch.id, v_take, v_batch.unit_cost);
      v_cost := v_cost + v_take * v_batch.unit_cost;
      v_need := v_need - v_take;
    end loop;

    -- عجز: يُقبل البيع ويُسجَّل لينبَّه الأدمن (التكلفة من سعر الشراء الحالي)
    if v_need > 0 then
      insert into public.sale_item_batch_allocations(sale_item_id, shop_id, batch_id, qty, unit_cost)
        values (v_item_id, p_shop, null, v_need, v_prod.buy_price);
      v_cost := v_cost + v_need * v_prod.buy_price;
      insert into public.oversell_log(shop_id, pos_id, product_id, sale_id, shortfall)
        values (p_shop, v_pos, v_prod.id, v_sale, v_need);
      v_short_total := v_short_total + v_need;
    end if;

    update public.sale_items set cost_total = round(v_cost, 2) where id = v_item_id;
    update public.products set stock_qty = stock_qty - v_it.qty, updated_at = now()
      where id = v_prod.id;
  end loop;

  v_paid := coalesce(p_paid, v_total);
  if v_paid < 0 or v_paid > v_total then raise exception 'invalid paid amount'; end if;
  v_debt := v_total - v_paid;
  if v_debt > 0 then
    if p_customer is null then raise exception 'customer required for unpaid amount'; end if;
    update public.customers set balance = balance + v_debt, updated_at = now()
      where id = p_customer and shop_id = p_shop and deleted_at is null;
    if not found then raise exception 'customer not found'; end if;
  end if;

  update public.sales set total = v_total, paid = v_paid where id = v_sale;

  v_result := jsonb_build_object('sale_id', v_sale, 'sale_no', v_sale_no,
                                 'total', v_total, 'paid', v_paid, 'shortfall', v_short_total,
                                 'duplicate', false);
  update public.processed_commands set result = v_result where command_uuid = p_command;
  perform private.write_audit(p_shop, v_uid, v_pos, 'sale.create', 'sales', v_sale::text,
    jsonb_build_object('sale_no', v_sale_no, 'total', v_total, 'paid', v_paid, 'shortfall', v_short_total));
  return v_result;
end $$;

-- تسديد دين زبون من أي نقطة (idempotent)
create or replace function public.record_payment(
  p_shop uuid, p_command uuid, p_pos uuid, p_customer uuid, p_amount numeric, p_method text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_role text; v_member_pos uuid; v_pos uuid; v_bal numeric(14,2);
  v_inserted int; v_prev jsonb; v_result jsonb;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select m.role, m.pos_id into v_role, v_member_pos
    from public.shop_members m where m.shop_id = p_shop and m.user_id = v_uid and m.active;
  if v_role is null then raise exception 'not a member' using errcode = '42501'; end if;
  v_pos := case when v_role = 'seller' then v_member_pos else p_pos end;
  if v_pos is null then raise exception 'pos required'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'invalid amount'; end if;
  if p_method is null or p_method not in ('cash','card','transfer','other') then
    raise exception 'invalid payment method';
  end if;

  insert into public.processed_commands(command_uuid, shop_id, user_id, kind)
    values (p_command, p_shop, v_uid, 'record_payment') on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    select result into v_prev from public.processed_commands
      where command_uuid = p_command and shop_id = p_shop and user_id = v_uid;
    if v_prev is null then raise exception 'command id already used'; end if;
    return v_prev || jsonb_build_object('duplicate', true);
  end if;

  select balance into v_bal from public.customers
    where id = p_customer and shop_id = p_shop and deleted_at is null for update;
  if not found then raise exception 'customer not found'; end if;
  if p_amount > v_bal then raise exception 'payment exceeds balance'; end if;

  update public.customers set balance = balance - p_amount, updated_at = now() where id = p_customer;
  insert into public.customer_payments(shop_id, pos_id, customer_id, user_id, amount, method, command_uuid)
    values (p_shop, v_pos, p_customer, v_uid, p_amount, p_method, p_command);

  v_result := jsonb_build_object('customer_id', p_customer, 'balance', v_bal - p_amount, 'duplicate', false);
  update public.processed_commands set result = v_result where command_uuid = p_command;
  perform private.write_audit(p_shop, v_uid, v_pos, 'payment.record', 'customers', p_customer::text,
    jsonb_build_object('amount', p_amount, 'method', p_method));
  return v_result;
end $$;

revoke all on function public.create_pos(uuid,text,text) from public, anon;
revoke all on function public.create_sale(uuid,uuid,uuid,uuid,text,numeric,jsonb) from public, anon;
revoke all on function public.record_payment(uuid,uuid,uuid,uuid,numeric,text) from public, anon;
grant execute on function public.create_pos(uuid,text,text) to authenticated;
grant execute on function public.create_sale(uuid,uuid,uuid,uuid,text,numeric,jsonb) to authenticated;
grant execute on function public.record_payment(uuid,uuid,uuid,uuid,numeric,text) to authenticated;
