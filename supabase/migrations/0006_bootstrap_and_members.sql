-- المرحلة 2 / الملف 1: إنشاء المحل، معرفة دور المستخدم، وإدارة البائعين ونقاط البيع.
-- إنشاء حسابات البائعين نفسه يتم في دالة Edge (بمفتاح الخدمة على الخادم، لا في التطبيق).

alter table public.shops
  add column login_code text unique
  default substr(md5(random()::text || clock_timestamp()::text), 1, 6);
update public.shops set login_code = substr(md5(random()::text || id::text), 1, 6) where login_code is null;
alter table public.shops alter column login_code set not null;

alter table public.shop_members add column username text;
create unique index shop_members_username_uq on public.shop_members (shop_id, username)
  where username is not null;

create or replace function public.my_membership()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'shop_id', s.id, 'shop_name', s.name, 'login_code', s.login_code,
    'role', m.role, 'pos_id', m.pos_id, 'pos_code', p.code, 'pos_name', p.name,
    'display_name', m.display_name, 'active', m.active)
  from public.shop_members m
  join public.shops s on s.id = m.shop_id
  left join public.pos_points p on p.id = m.pos_id
  where m.user_id = (select auth.uid())
  order by m.created_at limit 1;
$$;

create or replace function public.create_shop(p_name text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := (select auth.uid()); v_shop uuid;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'name required'; end if;
  if exists (select 1 from public.shop_members where user_id = v_uid) then
    raise exception 'already a member of a shop';
  end if;
  insert into public.shops(name) values (trim(p_name)) returning id into v_shop;
  insert into public.shop_members(shop_id, user_id, role, display_name)
    values (v_shop, v_uid, 'admin', 'admin');
  perform private.write_audit(v_shop, v_uid, null, 'shop.create', 'shops', v_shop::text,
    jsonb_build_object('name', p_name));
  return public.my_membership();
end $$;

create or replace function public.list_members(p_shop uuid)
returns table(user_id uuid, role text, pos_id uuid, username text, display_name text, active boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin(p_shop) then raise exception 'admin only' using errcode = '42501'; end if;
  return query select m.user_id, m.role, m.pos_id, m.username, m.display_name, m.active
    from public.shop_members m where m.shop_id = p_shop order by m.created_at;
end $$;

create or replace function public.set_member_active(p_shop uuid, p_user uuid, p_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := (select auth.uid()); v_role text;
begin
  if not private.is_admin(p_shop) then raise exception 'admin only' using errcode = '42501'; end if;
  select role into v_role from public.shop_members where shop_id = p_shop and user_id = p_user;
  if v_role is null then raise exception 'member not found'; end if;
  if v_role = 'admin' then raise exception 'cannot change an admin'; end if;
  update public.shop_members set active = p_active where shop_id = p_shop and user_id = p_user;
  perform private.write_audit(p_shop, v_uid, null,
    case when p_active then 'member.activate' else 'member.suspend' end,
    'shop_members', p_user::text, '{}'::jsonb);
end $$;

create or replace function public.set_pos_active(p_shop uuid, p_pos uuid, p_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := (select auth.uid());
begin
  if not private.is_admin(p_shop) then raise exception 'admin only' using errcode = '42501'; end if;
  update public.pos_points set active = p_active where id = p_pos and shop_id = p_shop;
  if not found then raise exception 'pos not found'; end if;
  perform private.write_audit(p_shop, v_uid, p_pos,
    case when p_active then 'pos.activate' else 'pos.suspend' end, 'pos_points', p_pos::text, '{}'::jsonb);
end $$;

revoke all on function public.my_membership(), public.create_shop(text),
  public.list_members(uuid), public.set_member_active(uuid,uuid,boolean),
  public.set_pos_active(uuid,uuid,boolean) from public, anon;
grant execute on function public.my_membership(), public.create_shop(text),
  public.list_members(uuid), public.set_member_active(uuid,uuid,boolean),
  public.set_pos_active(uuid,uuid,boolean) to authenticated;
