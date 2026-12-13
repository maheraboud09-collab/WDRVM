-- WDRVM 2027: factory equipment registry and maintenance work orders.
-- Apply after 202612130005_membership_audit.sql.

create table if not exists public.wdrvm_assets (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  asset_code text not null,
  name text not null,
  location text,
  criticality text not null default 'medium'
    check (criticality in ('low','medium','high','critical')),
  status text not null default 'operational'
    check (status in ('operational','stopped','under_maintenance','retired')),
  meter_reading numeric(14,2) not null default 0 check (meter_reading >= 0),
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, asset_code),
  unique (organization_id, id),
  check (length(trim(asset_code)) between 1 and 40),
  check (length(trim(name)) between 1 and 160)
);

create table if not exists public.wdrvm_maintenance_orders (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  asset_id uuid not null,
  order_no bigint generated always as identity,
  order_type text not null default 'corrective'
    check (order_type in ('corrective','preventive','inspection')),
  priority text not null default 'normal'
    check (priority in ('low','normal','high','urgent')),
  status text not null default 'open'
    check (status in ('open','in_progress','completed','cancelled')),
  description text not null,
  assigned_to uuid references auth.users(id) on delete set null,
  scheduled_at timestamptz,
  completed_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (organization_id, asset_id)
    references public.wdrvm_assets(organization_id, id) on delete cascade,
  check (length(trim(description)) between 3 and 2000)
);

create index if not exists wdrvm_assets_org_status_idx
  on public.wdrvm_assets(organization_id, status);
create index if not exists wdrvm_maintenance_org_status_idx
  on public.wdrvm_maintenance_orders(organization_id, status, created_at desc);
create index if not exists wdrvm_maintenance_asset_idx
  on public.wdrvm_maintenance_orders(organization_id, asset_id, created_at desc);

alter table public.wdrvm_assets enable row level security;
alter table public.wdrvm_maintenance_orders enable row level security;
revoke all on public.wdrvm_assets from anon, authenticated;
revoke all on public.wdrvm_maintenance_orders from anon, authenticated;

create or replace function public.wdrvm_list_assets(p_org uuid)
returns table (
  id uuid, asset_code text, name text, location text, criticality text,
  status text, meter_reading numeric, notes text, created_at timestamptz
)
language plpgsql stable security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org and m.user_id = auth.uid()
  ) then
    raise exception 'غير مصرح: لست عضواً في هذه المنشأة';
  end if;
  return query
    select a.id,a.asset_code,a.name,a.location,a.criticality,a.status,
           a.meter_reading,a.notes,a.created_at
    from public.wdrvm_assets a
    where a.organization_id = p_org
    order by a.asset_code;
end;
$$;

create or replace function public.wdrvm_save_asset(
  p_org uuid, p_code text, p_name text, p_location text default null,
  p_criticality text default 'medium', p_notes text default null
)
returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare v_id uuid; v_role text;
begin
  select m.role into v_role from public.wdrvm_memberships m
  where m.organization_id=p_org and m.user_id=auth.uid();
  if coalesce(v_role,'') not in ('owner','admin','manager') then
    raise exception 'غير مصرح: تسجيل المعدات للمديرين فقط';
  end if;
  if nullif(trim(p_code),'') is null or nullif(trim(p_name),'') is null then
    raise exception 'رمز المعدة واسمها مطلوبان';
  end if;
  if p_criticality is null or p_criticality not in ('low','medium','high','critical') then
    raise exception 'درجة الأهمية غير صالحة';
  end if;
  insert into public.wdrvm_assets
    (organization_id,asset_code,name,location,criticality,notes,created_by)
  values
    (p_org,trim(p_code),trim(p_name),nullif(trim(p_location),''),p_criticality,
     nullif(trim(p_notes),''),auth.uid())
  on conflict (organization_id,asset_code) do update
    set name=excluded.name, location=excluded.location,
        criticality=excluded.criticality, notes=excluded.notes,
        updated_at=now()
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.wdrvm_create_maintenance_order(
  p_org uuid, p_asset_id uuid, p_description text,
  p_order_type text default 'corrective', p_priority text default 'normal',
  p_assigned_to uuid default null, p_scheduled_at timestamptz default null
)
returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare v_id uuid;
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id=p_org and m.user_id=auth.uid()
  ) then
    raise exception 'غير مصرح: لست عضواً في هذه المنشأة';
  end if;
  if not exists (
    select 1 from public.wdrvm_assets a
    where a.organization_id=p_org and a.id=p_asset_id
  ) then raise exception 'المعدة غير موجودة'; end if;
  if p_order_type is null or p_order_type not in ('corrective','preventive','inspection')
     or p_priority is null or p_priority not in ('low','normal','high','urgent') then
    raise exception 'نوع الطلب أو أولويته غير صالح';
  end if;
  if length(trim(coalesce(p_description,''))) < 3 then
    raise exception 'اكتب وصفاً واضحاً للعطل أو مهمة الصيانة';
  end if;
  if p_assigned_to is not null and not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id=p_org and m.user_id=p_assigned_to
  ) then raise exception 'المكلف ليس عضواً في المنشأة'; end if;

  insert into public.wdrvm_maintenance_orders
    (organization_id,asset_id,description,order_type,priority,assigned_to,
     scheduled_at,created_by)
  values
    (p_org,p_asset_id,trim(p_description),p_order_type,p_priority,p_assigned_to,
     p_scheduled_at,auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.wdrvm_list_maintenance_orders(p_org uuid, p_limit integer default 100)
returns table (
  id uuid, order_no bigint, asset_id uuid, asset_code text, asset_name text,
  order_type text, priority text, status text, description text,
  assigned_to uuid, scheduled_at timestamptz, completed_at timestamptz,
  created_at timestamptz
)
language plpgsql stable security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id=p_org and m.user_id=auth.uid()
  ) then raise exception 'غير مصرح: لست عضواً في هذه المنشأة'; end if;
  return query
    select o.id,o.order_no,o.asset_id,a.asset_code,a.name,o.order_type,
           o.priority,o.status,o.description,o.assigned_to,o.scheduled_at,
           o.completed_at,o.created_at
    from public.wdrvm_maintenance_orders o
    join public.wdrvm_assets a
      on a.organization_id=o.organization_id and a.id=o.asset_id
    where o.organization_id=p_org
    order by case o.priority when 'urgent' then 1 when 'high' then 2
             when 'normal' then 3 else 4 end, o.created_at desc
    limit greatest(1,least(coalesce(p_limit,100),300));
end;
$$;

create or replace function public.wdrvm_update_maintenance_status(
  p_org uuid, p_order_id uuid, p_status text
)
returns boolean
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare v_role text; v_assignee uuid;
begin
  select m.role into v_role from public.wdrvm_memberships m
  where m.organization_id=p_org and m.user_id=auth.uid();
  if v_role is null then raise exception 'غير مصرح'; end if;
  if p_status is null or p_status not in ('open','in_progress','completed','cancelled') then
    raise exception 'حالة أمر الصيانة غير صالحة';
  end if;
  select o.assigned_to into v_assignee
  from public.wdrvm_maintenance_orders o
  where o.organization_id=p_org and o.id=p_order_id;
  if not found then raise exception 'أمر الصيانة غير موجود'; end if;
  if v_role not in ('owner','admin','manager') and v_assignee is distinct from auth.uid() then
    raise exception 'يمكنك تحديث أوامر الصيانة المسندة إليك فقط';
  end if;
  update public.wdrvm_maintenance_orders
  set status=p_status,
      completed_at=case when p_status='completed' then now() else null end,
      updated_at=now()
  where organization_id=p_org and id=p_order_id;
  if p_status='completed' then
    update public.wdrvm_assets a set status='operational',updated_at=now()
    where a.organization_id=p_org and a.id=(
      select o.asset_id from public.wdrvm_maintenance_orders o
      where o.organization_id=p_org and o.id=p_order_id
    );
  end if;
  return true;
end;
$$;

revoke all on function public.wdrvm_list_assets(uuid) from public;
revoke all on function public.wdrvm_save_asset(uuid,text,text,text,text,text) from public;
revoke all on function public.wdrvm_create_maintenance_order(uuid,uuid,text,text,text,uuid,timestamptz) from public;
revoke all on function public.wdrvm_list_maintenance_orders(uuid,integer) from public;
revoke all on function public.wdrvm_update_maintenance_status(uuid,uuid,text) from public;
grant execute on function public.wdrvm_list_assets(uuid) to authenticated;
grant execute on function public.wdrvm_save_asset(uuid,text,text,text,text,text) to authenticated;
grant execute on function public.wdrvm_create_maintenance_order(uuid,uuid,text,text,text,uuid,timestamptz) to authenticated;
grant execute on function public.wdrvm_list_maintenance_orders(uuid,integer) to authenticated;
grant execute on function public.wdrvm_update_maintenance_status(uuid,uuid,text) to authenticated;
