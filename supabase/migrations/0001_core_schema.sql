-- المرحلة 1 / الملف 1: الجداول الأساسية للأدمن المركزي ونقاط البيع.
-- يُطبَّق على مشروع الاختبار matjari-test فقط. لا يُطبَّق على metjari الحقيقي دون موافقة.

create table public.shops (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table public.pos_points (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  code text not null,                       -- مثل P1
  name text not null,
  active boolean not null default true,
  sale_seq bigint not null default 0,       -- عدّاد ترقيم الفواتير لهذه النقطة
  created_at timestamptz not null default now(),
  unique (shop_id, code),
  unique (shop_id, id)
);

create table public.shop_members (
  shop_id uuid not null references public.shops(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin','seller')),
  pos_id uuid,
  display_name text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (shop_id, user_id),
  foreign key (shop_id, pos_id) references public.pos_points(shop_id, id),
  check (role <> 'seller' or pos_id is not null)
);
create index on public.shop_members (user_id);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  barcode text,
  unit text,
  sale_price numeric(14,2) not null default 0 check (sale_price >= 0),
  buy_price numeric(14,2) not null default 0 check (buy_price >= 0),  -- سرّي: للأدمن فقط
  stock_qty numeric(14,3) not null default 0,                         -- قد يصير سالباً عند عجز مسجَّل
  min_offline_stock numeric(14,3) not null default 0,                 -- حدّ منع البيع دون إنترنت
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (shop_id, id)
);
create index on public.products (shop_id, barcode);

create table public.stock_batches (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null references public.products(id),
  qty_remaining numeric(14,3) not null check (qty_remaining >= 0),
  unit_cost numeric(14,2) not null default 0,
  expiry_date date,
  received_at timestamptz not null default now()
);
create index on public.stock_batches (product_id, expiry_date, received_at);

create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  phone text,
  created_at timestamptz not null default now()
);

create table public.purchase_invoices (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  supplier_id uuid references public.suppliers(id),
  invoice_no text,
  invoice_date date,
  total numeric(14,2) not null default 0,
  created_at timestamptz not null default now()
);

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  phone text,
  balance numeric(14,2) not null default 0,   -- الدين: لا يُعدَّل إلا عبر الدوال
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (shop_id, id)
);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  pos_id uuid not null,
  sale_no text not null,
  seller_id uuid not null,
  customer_id uuid references public.customers(id),
  total numeric(14,2) not null default 0,
  paid numeric(14,2) not null default 0,
  payment_method text not null,
  command_uuid uuid not null unique,
  created_at timestamptz not null default now(),
  foreign key (shop_id, pos_id) references public.pos_points(shop_id, id),
  unique (shop_id, sale_no)
);
create index on public.sales (shop_id, pos_id, created_at);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  shop_id uuid not null,
  product_id uuid not null references public.products(id),
  product_name text not null,
  qty numeric(14,3) not null check (qty > 0),
  unit_price numeric(14,2) not null,
  line_total numeric(14,2) not null,
  cost_total numeric(14,2) not null default 0      -- سرّي: للأدمن فقط
);

create table public.sale_item_batch_allocations (
  id uuid primary key default gen_random_uuid(),
  sale_item_id uuid not null references public.sale_items(id) on delete cascade,
  shop_id uuid not null,
  batch_id uuid references public.stock_batches(id),  -- null = عجز بلا دفعة
  qty numeric(14,3) not null,
  unit_cost numeric(14,2) not null
);

create table public.customer_payments (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  pos_id uuid not null,
  customer_id uuid not null references public.customers(id),
  user_id uuid not null,
  amount numeric(14,2) not null check (amount > 0),
  method text not null,
  command_uuid uuid not null unique,
  created_at timestamptz not null default now()
);

create table public.processed_commands (
  command_uuid uuid primary key,
  shop_id uuid not null,
  user_id uuid not null,
  kind text not null,
  result jsonb,
  created_at timestamptz not null default now()
);

create table public.oversell_log (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null,
  pos_id uuid not null,
  product_id uuid not null,
  sale_id uuid not null,
  shortfall numeric(14,3) not null,
  resolved boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.audit_log (
  id bigint generated always as identity primary key,
  shop_id uuid not null,
  user_id uuid,
  pos_id uuid,
  action text not null,
  entity text,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index on public.audit_log (shop_id, created_at desc);
create index on public.audit_log (shop_id, pos_id, created_at desc);
