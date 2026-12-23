-- المرحلة 4: إرجاع user_id مع my_membership ليعمل إنشاء الزبائن دون إنترنت بعد إعادة فتح التطبيق.
create or replace function public.my_membership()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'user_id', m.user_id,
    'shop_id', s.id, 'shop_name', s.name, 'login_code', s.login_code,
    'role', m.role, 'pos_id', m.pos_id, 'pos_code', p.code, 'pos_name', p.name,
    'display_name', m.display_name, 'active', m.active)
  from public.shop_members m
  join public.shops s on s.id = m.shop_id
  left join public.pos_points p on p.id = m.pos_id
  where m.user_id = (select auth.uid())
  order by m.created_at limit 1;
$$;
