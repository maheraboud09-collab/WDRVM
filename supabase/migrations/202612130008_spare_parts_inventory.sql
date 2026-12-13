-- WDRVM 2027: spare-parts inventory with atomic stock movements linked to maintenance orders.
-- Apply after 202612130007_maintenance_assignment_state.sql.

create table if not exists public.wdrvm_spare_parts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  part_code text not null,
  name text not null,
  unit text not null default 'قطعة',
  on_hand numeric(14,3) not null default 0 check (on_hand >= 0),
  reorder_level numeric(14,3) not null default 0 check (reorder_level >= 0),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, part_code),
  unique (organization_id, id),
  check (length(trim(part_code)) between 1 and 50),
  check (length(trim(name)) between 1 and 160),
  check (length(trim(unit)) between 1 and 30)
);

create table if not exists public.wdrvm_spare_part_movements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  part_id uuid not null,
  maintenance_order_id uuid,
  movement_type text not null check (movement_type in ('receipt','issue','return')),
  quantity numeric(14,3) not null check (quantity > 0),
  note text,
  actor_user_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  foreign key (organization_id, part_id)
    references public.wdrvm_spare_parts(organization_id, id) on delete cascade,
  foreign key (organization_id, maintenance_order_id)
    references public.wdrvm_maintenance_orders(organization_id, id) on delete restrict,
  check (movement_type <> 'issue' or maintenance_order_id is not null)
);

create index if not exists wdrvm_spare_parts_org_name_idx
  on public.wdrvm_spare_parts(organization_id, name);
create index if not exists wdrvm_spare_movements_org_date_idx
  on public.wdrvm_spare_part_movements(organization_id, created_at desc);
create index if not exists wdrvm_spare_movements_part_idx
  on public.wdrvm_spare_part_movements(organization_id, part_id, created_at desc);

alter table public.wdrvm_spare_parts enable row level security;
alter table public.wdrvm_spare_part_movements enable row level security;
revoke all on public.wdrvm_spare_parts from anon, authenticated;
revoke all on public.wdrvm_spare_part_movements from anon, authenticated;

create or replace function public.wdrvm_list_spare_parts(p_org uuid)
returns table (
  id uuid, part_code text, name text, unit text,
  on_hand numeric, reorder_level numeric, updated_at timestamptz
)
language plpgsql stable security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id=p_org and m.user_id=auth.uid()
  ) then raise exception 'غير مصرح'; end if;

  return query
    select p.id,p.part_code,p.name,p.unit,p.on_hand,p.reorder_level,p.updated_at
    from public.wdrvm_spare_parts p
    where p.organization_id=p_org
    order by p.name;
end;
$$;

create or replace function public.wdrvm_save_spare_part(
  p_org uuid, p_code text, p_name text, p_unit text default 'قطعة',
  p_reorder_level numeric default 0, p_opening_stock numeric default 0
)
returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_role text;
  v_id uuid;
  v_existing uuid;
begin
  select m.role into v_role
  from public.wdrvm_memberships m
  where m.organization_id=p_org and m.user_id=auth.uid();

  if coalesce(v_role,'') not in ('owner','admin','manager') then
    raise exception 'غير مصرح: إدارة تعريفات المخزون للمديرين فقط';
  end if;
  if nullif(trim(p_code),'') is null or length(trim(p_code))>50
     or nullif(trim(p_name),'') is null or length(trim(p_name))>160
     or nullif(trim(coalesce(p_unit,'')),'') is null or length(trim(p_unit))>30 then
    raise exception 'رمز القطعة والاسم ووحدة القياس مطلوبة وبحدود الطول المسموح';
  end if;
  if p_reorder_level is null or p_reorder_level<0
     or p_opening_stock is null or p_opening_stock<0 then
    raise exception 'الكميات وحد إعادة الطلب يجب ألا تكون سالبة';
  end if;

  select p.id into v_existing
  from public.wdrvm_spare_parts p
  where p.organization_id=p_org and p.part_code=trim(p_code);

  insert into public.wdrvm_spare_parts
    (organization_id,part_code,name,unit,reorder_level,on_hand,created_by)
  values
    (p_org,trim(p_code),trim(p_name),trim(p_unit),p_reorder_level,p_opening_stock,auth.uid())
  on conflict (organization_id,part_code) do update
    set name=excluded.name,unit=excluded.unit,
        reorder_level=excluded.reorder_level,updated_at=now()
  returning id into v_id;

  if v_existing is null and p_opening_stock>0 then
    insert into public.wdrvm_spare_part_movements
      (organization_id,part_id,movement_type,quantity,note,actor_user_id)
    values (p_org,v_id,'receipt',p_opening_stock,'الرصيد الافتتاحي',auth.uid());
  end if;
  return v_id;
end;
$$;

create or replace function public.wdrvm_adjust_spare_part_stock(
  p_org uuid, p_part_id uuid, p_quantity numeric,
  p_movement_type text, p_order_id uuid default null, p_note text default null
)
returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_role text;
  v_stock numeric(14,3);
  v_movement_id uuid;
begin
  select m.role into v_role
  from public.wdrvm_memberships m
  where m.organization_id=p_org and m.user_id=auth.uid();

  if coalesce(v_role,'') not in ('owner','admin','manager','employee') then
    raise exception 'غير مصرح: لا يمكنك إجراء حركة مخزون';
  end if;
  if p_quantity is null or p_quantity<=0 then
    raise exception 'الكمية يجب أن تكون أكبر من صفر';
  end if;
  if p_movement_type is null or p_movement_type not in ('receipt','issue','return') then
    raise exception 'نوع حركة المخزون غير صالح';
  end if;
  if p_movement_type='issue' and p_order_id is null then
    raise exception 'صرف القطع يتطلب ربطها بأمر صيانة';
  end if;
  if p_order_id is not null and not exists (
    select 1 from public.wdrvm_maintenance_orders o
    where o.organization_id=p_org and o.id=p_order_id
      and o.status in ('open','in_progress')
  ) then
    raise exception 'أمر الصيانة غير موجود أو مغلق';
  end if;

  select p.on_hand into v_stock
  from public.wdrvm_spare_parts p
  where p.organization_id=p_org and p.id=p_part_id
  for update;
  if not found then raise exception 'قطعة الغيار غير موجودة'; end if;

  if p_movement_type='issue' and v_stock<p_quantity then
    raise exception 'الرصيد غير كافٍ لصرف هذه الكمية';
  end if;

  update public.wdrvm_spare_parts
  set on_hand=case
      when p_movement_type='issue' then on_hand-p_quantity
      else on_hand+p_quantity
    end,
    updated_at=now()
  where organization_id=p_org and id=p_part_id;

  insert into public.wdrvm_spare_part_movements
    (organization_id,part_id,maintenance_order_id,movement_type,quantity,note,actor_user_id)
  values
    (p_org,p_part_id,p_order_id,p_movement_type,p_quantity,
     nullif(trim(p_note),''),auth.uid())
  returning id into v_movement_id;

  return v_movement_id;
end;
$$;

create or replace function public.wdrvm_list_spare_part_movements(
  p_org uuid, p_limit integer default 100
)
returns table (
  id uuid, part_id uuid, part_code text, part_name text,
  movement_type text, quantity numeric, order_no bigint,
  actor_user_id uuid, note text, created_at timestamptz
)
language plpgsql stable security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if not exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id=p_org and m.user_id=auth.uid()
  ) then raise exception 'غير مصرح'; end if;

  return query
    select x.id,x.part_id,p.part_code,p.name,x.movement_type,x.quantity,
           o.order_no,x.actor_user_id,x.note,x.created_at
    from public.wdrvm_spare_part_movements x
    join public.wdrvm_spare_parts p
      on p.organization_id=x.organization_id and p.id=x.part_id
    left join public.wdrvm_maintenance_orders o
      on o.organization_id=x.organization_id and o.id=x.maintenance_order_id
    where x.organization_id=p_org
    order by x.created_at desc
    limit greatest(1,least(coalesce(p_limit,100),300));
end;
$$;

revoke all on function public.wdrvm_list_spare_parts(uuid) from public;
revoke all on function public.wdrvm_save_spare_part(uuid,text,text,text,numeric,numeric) from public;
revoke all on function public.wdrvm_adjust_spare_part_stock(uuid,uuid,numeric,text,uuid,text) from public;
revoke all on function public.wdrvm_list_spare_part_movements(uuid,integer) from public;
grant execute on function public.wdrvm_list_spare_parts(uuid) to authenticated;
grant execute on function public.wdrvm_save_spare_part(uuid,text,text,text,numeric,numeric) to authenticated;
grant execute on function public.wdrvm_adjust_spare_part_stock(uuid,uuid,numeric,text,uuid,text) to authenticated;
grant execute on function public.wdrvm_list_spare_part_movements(uuid,integer) to authenticated;
