-- المرحلة 1 / الملف 3: الصلاحيات. تُفرض في الخادم، لا في واجهة التطبيق.
-- المبدأ: لا وصول لـ anon إطلاقاً، وكل جدول RLS مفعّل، والكتابة الحساسة عبر دوال فقط.

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

alter table public.shops                        enable row level security;
alter table public.pos_points                   enable row level security;
alter table public.shop_members                 enable row level security;
alter table public.products                     enable row level security;
alter table public.stock_batches                enable row level security;
alter table public.suppliers                    enable row level security;
alter table public.purchase_invoices            enable row level security;
alter table public.customers                    enable row level security;
alter table public.sales                        enable row level security;
alter table public.sale_items                   enable row level security;
alter table public.sale_item_batch_allocations  enable row level security;
alter table public.customer_payments            enable row level security;
alter table public.processed_commands           enable row level security;
alter table public.oversell_log                 enable row level security;
alter table public.audit_log                    enable row level security;

-- المحل ونقاط البيع والأعضاء
grant select on public.shops, public.pos_points, public.shop_members to authenticated;
create policy shops_read on public.shops for select to authenticated
  using (private.is_member(id));
create policy pos_read on public.pos_points for select to authenticated
  using (private.is_admin(shop_id) or id = private.my_pos(shop_id));
create policy members_read on public.shop_members for select to authenticated
  using (private.is_admin(shop_id) or user_id = (select auth.uid()));

-- الأصناف: الكل يقرأ ما عدا سعر الشراء (صلاحية على مستوى العمود)، والأدمن وحده يكتب
grant select (id, shop_id, name, barcode, unit, sale_price, stock_qty, min_offline_stock,
              active, created_at, updated_at, deleted_at) on public.products to authenticated;
grant insert (id, shop_id, name, barcode, unit, sale_price, buy_price, min_offline_stock)
  on public.products to authenticated;
grant update (name, barcode, unit, sale_price, buy_price, min_offline_stock, active,
              deleted_at, updated_at) on public.products to authenticated;
create policy products_read on public.products for select to authenticated
  using (private.is_member(shop_id));
create policy products_admin_insert on public.products for insert to authenticated
  with check (private.is_admin(shop_id));
create policy products_admin_update on public.products for update to authenticated
  using (private.is_admin(shop_id)) with check (private.is_admin(shop_id));

-- عرض للأدمن فقط يتضمن سعر الشراء
create view public.products_admin with (security_barrier = true) as
  select * from public.products where private.is_admin(shop_id);
grant select on public.products_admin to authenticated;

-- جداول الشراء والتكلفة: أدمن فقط (قراءة)، والكتابة لاحقاً عبر دوال
grant select on public.stock_batches, public.suppliers, public.purchase_invoices,
                public.sale_item_batch_allocations, public.oversell_log,
                public.processed_commands to authenticated;
create policy batches_admin on public.stock_batches for select to authenticated
  using (private.is_admin(shop_id));
create policy suppliers_admin on public.suppliers for select to authenticated
  using (private.is_admin(shop_id));
create policy purchases_admin on public.purchase_invoices for select to authenticated
  using (private.is_admin(shop_id));
create policy allocations_admin on public.sale_item_batch_allocations for select to authenticated
  using (private.is_admin(shop_id));
create policy oversell_admin on public.oversell_log for select to authenticated
  using (private.is_admin(shop_id));
create policy commands_admin on public.processed_commands for select to authenticated
  using (private.is_admin(shop_id));

-- الزبائن: كل أعضاء المحل يرون ويضيفون ويعدّلون الاسم والهاتف؛ الرصيد عبر الدوال فقط
grant select on public.customers to authenticated;
grant insert (id, shop_id, name, phone, created_by) on public.customers to authenticated;
grant update (name, phone, updated_at) on public.customers to authenticated;
create policy customers_read on public.customers for select to authenticated
  using (private.is_member(shop_id));
create policy customers_insert on public.customers for insert to authenticated
  with check (private.is_member(shop_id) and created_by = (select auth.uid()));
create policy customers_update on public.customers for update to authenticated
  using (private.is_member(shop_id)) with check (private.is_member(shop_id));

-- المبيعات: الأدمن يرى الكل، والبائع نقطته فقط. لا كتابة مباشرة إطلاقاً
grant select on public.sales, public.customer_payments to authenticated;
create policy sales_read on public.sales for select to authenticated
  using (private.is_admin(shop_id) or pos_id = private.my_pos(shop_id));
create policy payments_read on public.customer_payments for select to authenticated
  using (private.is_admin(shop_id) or pos_id = private.my_pos(shop_id));

grant select (id, sale_id, shop_id, product_id, product_name, qty, unit_price, line_total)
  on public.sale_items to authenticated;      -- بلا cost_total
create policy sale_items_read on public.sale_items for select to authenticated
  using (exists (select 1 from public.sales s where s.id = sale_items.sale_id));
create view public.sale_items_admin with (security_barrier = true) as
  select * from public.sale_items where private.is_admin(shop_id);
grant select on public.sale_items_admin to authenticated;

-- سجل التدقيق: الأدمن يرى الكل، والبائع عمليات نقطته فقط
grant select on public.audit_log to authenticated;
create policy audit_read on public.audit_log for select to authenticated
  using (private.is_admin(shop_id) or pos_id = private.my_pos(shop_id));
