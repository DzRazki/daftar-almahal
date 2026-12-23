-- اختبارات المرحلة 1 (SQL). تُشغَّل على matjari-test فقط داخل معاملة تنتهي بـ ROLLBACK،
-- فلا تبقى أي بيانات. النتيجة: جدول فيه اسم كل اختبار ونجاحه.
begin;
create temp table t_results(name text, ok boolean, info text);
grant all on t_results to public;

do $$
declare
  admin1 uuid := '00000000-0000-0000-0000-0000000000a1';
  sell1  uuid := '00000000-0000-0000-0000-0000000000b1';
  sell2  uuid := '00000000-0000-0000-0000-0000000000b2';
  other_admin uuid := '00000000-0000-0000-0000-0000000000c1';
  shop uuid; shop2 uuid; pos1 uuid; pos2 uuid; prod uuid; prod2 uuid; cust uuid;
  r jsonb; n int; v numeric; ok boolean; msg text;
  log jsonb := '[]'::jsonb;
  cmd uuid;
begin
  -- تجهيز (بصلاحية postgres)
  insert into auth.users(id, email, aud, role) values
    (admin1,'a1@test.local','authenticated','authenticated'),
    (sell1,'s1@test.local','authenticated','authenticated'),
    (sell2,'s2@test.local','authenticated','authenticated'),
    (other_admin,'o1@test.local','authenticated','authenticated');
  insert into public.shops(name) values ('shop A') returning id into shop;
  insert into public.shops(name) values ('shop B') returning id into shop2;
  insert into public.pos_points(shop_id, code, name) values (shop,'P1','نقطة 1') returning id into pos1;
  insert into public.pos_points(shop_id, code, name) values (shop,'P2','نقطة 2') returning id into pos2;
  insert into public.shop_members(shop_id,user_id,role,pos_id) values
    (shop,admin1,'admin',null),(shop,sell1,'seller',pos1),(shop,sell2,'seller',pos2);
  insert into public.pos_points(shop_id, code, name) values (shop2,'P1','x');
  insert into public.shop_members(shop_id,user_id,role) values (shop2,other_admin,'admin');
  insert into public.products(shop_id,name,sale_price,buy_price,stock_qty)
    values (shop,'أرز',20,11,10) returning id into prod;
  insert into public.products(shop_id,name,sale_price,buy_price,stock_qty)
    values (shop,'سكر',5,3,0) returning id into prod2;
  insert into public.stock_batches(shop_id,product_id,qty_remaining,unit_cost,expiry_date) values
    (shop,prod,5,10,date '2099-01-10'),
    (shop,prod,5,12,date '2099-03-01'),
    (shop,prod,100,1,date '2000-01-01');          -- منتهية: يجب ألا تُستعمل
  insert into public.suppliers(shop_id,name) values (shop,'مورد');
  insert into public.purchase_invoices(shop_id,invoice_no) values (shop,'F1');
  insert into public.customers(shop_id,name) values (shop,'زبون') returning id into cust;

  -- ===== البائع 1 =====
  perform set_config('request.jwt.claims', json_build_object('sub',sell1,'role','authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.stock_batches;
  log := log || jsonb_build_object('t','seller cannot read stock_batches','ok', n=0);
  select count(*) into n from public.suppliers;
  log := log || jsonb_build_object('t','seller cannot read suppliers','ok', n=0);
  select count(*) into n from public.purchase_invoices;
  log := log || jsonb_build_object('t','seller cannot read purchase_invoices','ok', n=0);

  begin perform buy_price from public.products; ok := false;
  exception when insufficient_privilege then ok := true; end;
  log := log || jsonb_build_object('t','seller cannot read buy_price column','ok', ok);

  select count(*) into n from public.products_admin;
  log := log || jsonb_build_object('t','seller sees nothing in products_admin','ok', n=0);

  select count(*) into n from public.products;
  log := log || jsonb_build_object('t','seller can read products (non-cost columns)','ok', n=2);

  update public.products set sale_price = 1 where id = prod;
  get diagnostics n = row_count;
  log := log || jsonb_build_object('t','seller cannot change product price','ok', n=0);

  begin insert into public.products(shop_id,name) values (shop,'x'); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','seller cannot add product','ok', ok);

  begin insert into public.sales(shop_id,pos_id,sale_no,seller_id,payment_method,command_uuid)
        values (shop,pos1,'HACK',sell1,'cash',gen_random_uuid()); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','seller cannot insert sales directly','ok', ok);

  begin perform public.create_pos(shop,'P9','x'); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','seller cannot create POS','ok', ok);

  -- بيع: 7 وحدات = 5 من الأقرب انتهاءً + 2 من التالية، وتُتجاهل المنتهية
  cmd := gen_random_uuid();
  r := public.create_sale(shop, cmd, null, null, 'cash', null,
        jsonb_build_array(jsonb_build_object('product_id',prod,'qty',7)));
  log := log || jsonb_build_object('t','sale number is per POS (P1-000001)','ok', r->>'sale_no' = 'P1-000001');
  log := log || jsonb_build_object('t','sale total uses server price (140)','ok', (r->>'total')::numeric = 140);

  -- نفس الأمر مرة ثانية = لا خصم إضافي
  r := public.create_sale(shop, cmd, null, null, 'cash', null,
        jsonb_build_array(jsonb_build_object('product_id',prod,'qty',7)));
  log := log || jsonb_build_object('t','same command twice returns duplicate','ok', (r->>'duplicate')::boolean);
  select count(*) into n from public.sales;
  log := log || jsonb_build_object('t','same command twice makes one sale','ok', n=1);
  select stock_qty into v from public.products where id = prod;
  log := log || jsonb_build_object('t','same command twice deducts once (stock 3)','ok', v=3);

  -- عجز: يُقبل ويُسجَّل
  r := public.create_sale(shop, gen_random_uuid(), null, null, 'cash', null,
        jsonb_build_array(jsonb_build_object('product_id',prod,'qty',5)));
  log := log || jsonb_build_object('t','oversell accepted with shortfall 2','ok', (r->>'shortfall')::numeric = 2);

  -- بيع بالدين مع زبون
  r := public.create_sale(shop, gen_random_uuid(), null, cust, 'cash', 10,
        jsonb_build_array(jsonb_build_object('product_id',prod2,'qty',6)));   -- 30 دفع 10
  select balance into v from public.customers where id = cust;
  log := log || jsonb_build_object('t','unpaid part added to customer balance (20)','ok', v=20);

  begin perform public.create_sale(shop, gen_random_uuid(), null, null, 'cash', 1,
        jsonb_build_array(jsonb_build_object('product_id',prod2,'qty',1))); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','partial payment without customer rejected','ok', ok);

  r := public.record_payment(shop, gen_random_uuid(), null, cust, 15, 'cash');
  log := log || jsonb_build_object('t','payment reduces balance (5)','ok', (r->>'balance')::numeric = 5);
  begin perform public.record_payment(shop, gen_random_uuid(), null, cust, 99, 'cash'); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','overpayment rejected','ok', ok);

  select count(*) into n from public.audit_log;
  log := log || jsonb_build_object('t','seller sees own POS audit only','ok', n >= 4);

  begin update public.audit_log set action = 'x'; ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','audit_log cannot be updated','ok', ok);

  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub',sell2,'role','authenticated')::text, true);
  set local role authenticated;

  -- ===== البائع 2 (نقطة أخرى) =====
  select count(*) into n from public.sales;
  log := log || jsonb_build_object('t','seller2 cannot see POS1 sales','ok', n=0);
  select count(*) into n from public.audit_log;
  log := log || jsonb_build_object('t','seller2 cannot see POS1 audit','ok', n=0);
  r := public.create_sale(shop, gen_random_uuid(), null, null, 'cash', null,
        jsonb_build_array(jsonb_build_object('product_id',prod2,'qty',1)));
  log := log || jsonb_build_object('t','POS2 numbering starts at P2-000001','ok', r->>'sale_no' = 'P2-000001');
  r := public.record_payment(shop, gen_random_uuid(), null, cust, 5, 'cash');
  log := log || jsonb_build_object('t','payment from another POS accepted (balance 0)','ok', (r->>'balance')::numeric = 0);

  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub',admin1,'role','authenticated')::text, true);
  set local role authenticated;

  -- ===== الأدمن =====
  select count(*) into n from public.sales;
  log := log || jsonb_build_object('t','admin sees all sales (4)','ok', n=4);
  select count(*) into n from public.stock_batches;
  log := log || jsonb_build_object('t','admin reads batches','ok', n=3);
  select buy_price into v from public.products_admin where id = prod;
  log := log || jsonb_build_object('t','admin reads buy_price via products_admin','ok', v=11);
  select sum(cost_total) into v from public.sale_items_admin where product_id = prod;
  -- 5*10 + 2*12 = 74 للبيع الأول؛ 5 عجز*11 = 55 للثاني (5 متبقية: 3 دفعة + 2 عجز => 3*12+2*11=58)
  log := log || jsonb_build_object('t','FEFO cost: first sale 74 + second 58 = 132','ok', v=132);
  select count(*) into n from public.sale_item_batch_allocations a join public.stock_batches b on b.id=a.batch_id
    where b.expiry_date < current_date;
  log := log || jsonb_build_object('t','expired batch never allocated','ok', n=0);
  select count(*), coalesce(sum(shortfall),0) into n, v from public.oversell_log;
  log := log || jsonb_build_object('t','admin sees oversell log (3 rows, total shortfall 9)','ok', n=3 and v=9);
  select count(*) into n from public.audit_log;
  log := log || jsonb_build_object('t','admin sees all audit rows (6)','ok', n = 6);
  declare v_pos uuid; begin
    v_pos := public.create_pos(shop,'P3','نقطة 3');
    log := log || jsonb_build_object('t','admin creates POS','ok', v_pos is not null);
  end;

  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub',other_admin,'role','authenticated')::text, true);
  set local role authenticated;

  -- ===== عزل محل عن محل =====
  select count(*) into n from public.sales;
  log := log || jsonb_build_object('t','other shop admin sees no sales','ok', n=0);
  select count(*) into n from public.products;
  log := log || jsonb_build_object('t','other shop admin sees no products','ok', n=0);
  select count(*) into n from public.audit_log;
  log := log || jsonb_build_object('t','other shop admin sees no audit','ok', n=0);
  begin perform public.create_sale(shop, gen_random_uuid(), pos1, null, 'cash', null,
        jsonb_build_array(jsonb_build_object('product_id',prod,'qty',1))); ok := false;
  exception when others then ok := true; end;
  log := log || jsonb_build_object('t','other shop admin cannot sell in this shop','ok', ok);

  reset role;
  set local role anon;
  begin perform count(*) from public.products; ok := false;
  exception when insufficient_privilege then ok := true; end;
  log := log || jsonb_build_object('t','anon has no access','ok', ok);
  reset role;

  insert into t_results select e->>'t', (e->>'ok')::boolean, null from jsonb_array_elements(log) e;
end $$;

select name, ok from t_results order by ok, name;
rollback;
