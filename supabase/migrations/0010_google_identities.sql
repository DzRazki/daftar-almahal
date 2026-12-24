-- ربط هوية Google (معرّف sub الثابت) بمستخدم نقاط البيع. لا يُربط أبداً بالبريد.
-- الجدول مغلق على العملاء كلياً: تقرؤه وتكتبه دالة Edge بمفتاح الخدمة فقط.
create table public.google_identities (
  google_sub text primary key,
  user_id uuid not null unique references auth.users(id) on delete cascade,
  email text,
  created_at timestamptz not null default now()
);
alter table public.google_identities enable row level security;
revoke all on public.google_identities from anon, authenticated;
