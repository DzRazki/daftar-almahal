-- المرحلة 1 / الملف 2: دوال مساعدة في مخطط خاص (غير مكشوف عبر API) وحماية سجل التدقيق.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.is_member(p_shop uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.shop_members m
    where m.shop_id = p_shop and m.user_id = (select auth.uid()) and m.active);
$$;

create or replace function private.is_admin(p_shop uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.shop_members m
    where m.shop_id = p_shop and m.user_id = (select auth.uid())
      and m.active and m.role = 'admin');
$$;

-- نقطة بيع البائع (null للأدمن أو لغير العضو)
create or replace function private.my_pos(p_shop uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select m.pos_id from public.shop_members m
  where m.shop_id = p_shop and m.user_id = (select auth.uid())
    and m.active and m.role = 'seller';
$$;

create or replace function private.write_audit(
  p_shop uuid, p_user uuid, p_pos uuid, p_action text,
  p_entity text, p_entity_id text, p_details jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_log(shop_id, user_id, pos_id, action, entity, entity_id, details)
  values (p_shop, p_user, p_pos, p_action, p_entity, p_entity_id, coalesce(p_details, '{}'::jsonb));
$$;

revoke all on function private.write_audit(uuid,uuid,uuid,text,text,text,jsonb) from public;
revoke all on function private.is_member(uuid), private.is_admin(uuid), private.my_pos(uuid) from public;
grant execute on function private.is_member(uuid), private.is_admin(uuid), private.my_pos(uuid) to authenticated;

-- سجل التدقيق للإضافة فقط: لا تعديل ولا حذف ولا تفريغ
create or replace function private.audit_append_only()
returns trigger language plpgsql as $$
begin
  raise exception 'audit_log is append-only' using errcode = '42501';
end $$;

create trigger audit_log_no_change
  before update or delete on public.audit_log
  for each row execute function private.audit_append_only();
create trigger audit_log_no_truncate
  before truncate on public.audit_log
  for each statement execute function private.audit_append_only();
