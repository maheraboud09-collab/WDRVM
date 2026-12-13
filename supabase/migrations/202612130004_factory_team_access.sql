-- WDRVM 2027: secure factory team and role management.
-- Apply after 202612130003_subscription_control.sql.
-- Adds members through existing Supabase Auth accounts; no passwords or secrets are exposed.

create or replace function public.wdrvm_my_role(p_org uuid)
returns text
language sql stable security definer
set search_path = public, auth
as $$
  select m.role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = auth.uid()
  limit 1;
$$;

create or replace function public.wdrvm_list_members(p_org uuid)
returns table (
  user_id uuid,
  email text,
  display_name text,
  role text,
  joined_at timestamptz
)
language plpgsql stable security definer
set search_path = public, auth
as $$
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org
      and m.user_id = auth.uid()
      and m.role in ('owner','admin','manager')
  ) then
    raise exception 'غير مصرح: لا تملك صلاحية عرض فريق المنشأة';
  end if;

  return query
    select m.user_id,
           coalesce(u.email, ''),
           coalesce(nullif(u.raw_user_meta_data->>'full_name',''),
                    nullif(u.raw_user_meta_data->>'name',''),
                    u.email, 'مستخدم'),
           m.role,
           m.created_at
    from public.wdrvm_memberships m
    join auth.users u on u.id = m.user_id
    where m.organization_id = p_org
    order by case m.role when 'owner' then 1 when 'admin' then 2 when 'manager' then 3 when 'employee' then 4 else 5 end,
             m.created_at;
end;
$$;

create or replace function public.wdrvm_add_member_by_email(
  p_org uuid,
  p_email text,
  p_role text default 'employee'
)
returns uuid
language plpgsql security definer
set search_path = public, auth
as $$
declare
  v_actor uuid := auth.uid();
  v_target uuid;
  v_actor_role text;
begin
  if v_actor is null then raise exception 'Authentication required'; end if;

  select m.role into v_actor_role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = v_actor;

  if coalesce(v_actor_role,'') not in ('owner','admin') then
    raise exception 'غير مصرح: إدارة أعضاء الفريق للمالك أو المدير فقط';
  end if;

  if p_role not in ('admin','manager','employee','viewer') then
    raise exception 'دور المستخدم غير صالح';
  end if;
  if p_role = 'admin' and v_actor_role <> 'owner' then
    raise exception 'منح صلاحية المدير متاح لمالك المنشأة فقط';
  end if;
  if length(trim(coalesce(p_email,''))) < 5 then
    raise exception 'أدخل بريداً إلكترونياً صالحاً';
  end if;

  select u.id into v_target
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  limit 1;

  if v_target is null then
    raise exception 'لا يوجد حساب بهذا البريد. يجب أن ينشئ المستخدم حسابه أولاً';
  end if;
  if exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org and m.user_id = v_target
  ) then
    raise exception 'هذا المستخدم عضو بالفعل في المنشأة';
  end if;

  insert into public.wdrvm_memberships(organization_id,user_id,role)
  values (p_org,v_target,p_role);

  return v_target;
end;
$$;

create or replace function public.wdrvm_update_member_role(
  p_org uuid,
  p_user_id uuid,
  p_role text
)
returns boolean
language plpgsql security definer
set search_path = public, auth
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target_role text;
  v_owner uuid;
begin
  select m.role into v_actor_role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = v_actor;

  if coalesce(v_actor_role,'') not in ('owner','admin') then
    raise exception 'غير مصرح: تعديل الصلاحيات للمالك أو المدير فقط';
  end if;
  if p_role not in ('admin','manager','employee','viewer') then
    raise exception 'دور المستخدم غير صالح';
  end if;

  select o.owner_id into v_owner
  from public.wdrvm_organizations o where o.id = p_org;
  if p_user_id = v_owner then
    raise exception 'لا يمكن تغيير صلاحية مالك المنشأة';
  end if;

  select m.role into v_target_role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = p_user_id;
  if v_target_role is null then raise exception 'العضو غير موجود'; end if;

  if v_actor_role = 'admin' and (v_target_role = 'admin' or p_role = 'admin') then
    raise exception 'لا يمكن للمدير تعديل صلاحيات مدير آخر أو منح صلاحية مدير';
  end if;

  update public.wdrvm_memberships
  set role = p_role
  where organization_id = p_org and user_id = p_user_id;

  return true;
end;
$$;

create or replace function public.wdrvm_remove_member(
  p_org uuid,
  p_user_id uuid
)
returns boolean
language plpgsql security definer
set search_path = public, auth
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target_role text;
  v_owner uuid;
begin
  select m.role into v_actor_role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = v_actor;

  if coalesce(v_actor_role,'') not in ('owner','admin') then
    raise exception 'غير مصرح: إزالة الأعضاء للمالك أو المدير فقط';
  end if;

  select o.owner_id into v_owner
  from public.wdrvm_organizations o where o.id = p_org;
  if p_user_id = v_owner then
    raise exception 'لا يمكن إزالة مالك المنشأة';
  end if;

  select m.role into v_target_role
  from public.wdrvm_memberships m
  where m.organization_id = p_org and m.user_id = p_user_id;
  if v_target_role is null then raise exception 'العضو غير موجود'; end if;

  if v_actor_role = 'admin' and v_target_role = 'admin' then
    raise exception 'لا يمكن للمدير إزالة مدير آخر';
  end if;

  delete from public.wdrvm_memberships
  where organization_id = p_org and user_id = p_user_id;

  return true;
end;
$$;

revoke all on function public.wdrvm_my_role(uuid) from public;
revoke all on function public.wdrvm_list_members(uuid) from public;
revoke all on function public.wdrvm_add_member_by_email(uuid,text,text) from public;
revoke all on function public.wdrvm_update_member_role(uuid,uuid,text) from public;
revoke all on function public.wdrvm_remove_member(uuid,uuid) from public;

grant execute on function public.wdrvm_my_role(uuid) to authenticated;
grant execute on function public.wdrvm_list_members(uuid) to authenticated;
grant execute on function public.wdrvm_add_member_by_email(uuid,text,text) to authenticated;
grant execute on function public.wdrvm_update_member_role(uuid,uuid,text) to authenticated;
grant execute on function public.wdrvm_remove_member(uuid,uuid) to authenticated;
