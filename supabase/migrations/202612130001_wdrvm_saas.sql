-- WDRVM 2027 multi-tenant foundation
-- Run this file in Supabase SQL Editor. Existing localStorage data is untouched.
create extension if not exists pgcrypto;

create table if not exists public.wdrvm_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  platform_role text not null default 'user' check (platform_role in ('user','platform_admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.wdrvm_factories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  factory_code text unique,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.wdrvm_factory_members (
  factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'operator' check (role in ('owner','manager','engineer','operator','viewer')),
  created_at timestamptz not null default now(),
  primary key (factory_id,user_id)
);

create or replace function public.wdrvm_is_member(fid uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.wdrvm_factory_members m where m.factory_id=fid and m.user_id=auth.uid()) $$;

create or replace function public.wdrvm_has_role(fid uuid, allowed text[])
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.wdrvm_factory_members m where m.factory_id=fid and m.user_id=auth.uid() and m.role=any(allowed)) $$;

create or replace function public.wdrvm_is_platform_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.wdrvm_profiles p where p.user_id=auth.uid() and p.platform_role='platform_admin') $$;

create or replace function public.wdrvm_create_factory(factory_name text, factory_code text default null)
returns uuid language plpgsql security definer set search_path = public
as $$
declare new_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(factory_name,''))) < 2 then raise exception 'Factory name is required'; end if;
  insert into public.wdrvm_profiles(user_id) values(auth.uid()) on conflict(user_id) do nothing;
  insert into public.wdrvm_factories(name,factory_code,created_by)
  values(trim(factory_name),nullif(trim(factory_code),''),auth.uid()) returning id into new_id;
  insert into public.wdrvm_factory_members(factory_id,user_id,role) values(new_id,auth.uid(),'owner');
  return new_id;
end $$;

create table if not exists public.wdrvm_production (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  product_name text not null, quantity numeric(16,3) not null default 0 check(quantity>=0),
  waste numeric(16,3) not null default 0 check(waste>=0), produced_on date not null default current_date,
  notes text, created_by uuid default auth.uid(), created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_machines (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  machine_name text not null, department text, status text not null default 'working',
  last_service date, created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_workers (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  full_name text not null, job_title text, hours numeric(8,2) not null default 0,
  shift text, active boolean not null default true, created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_maintenance (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  machine_name text not null, description text, priority text not null default 'normal',
  status text not null default 'open', reported_at timestamptz not null default now(),
  resolved_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_inventory (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  item_name text not null, quantity numeric(16,3) not null default 0 check(quantity>=0),
  unit_price numeric(16,3) not null default 0 check(unit_price>=0),
  reorder_level numeric(16,3) not null default 0 check(reorder_level>=0),
  updated_at timestamptz not null default now()
);
create table if not exists public.wdrvm_quality_checks (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  product_name text not null, inspected_quantity numeric(16,3) not null default 0,
  passed_quantity numeric(16,3) not null default 0, notes text,
  checked_at timestamptz not null default now()
);
create table if not exists public.wdrvm_orders (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  order_number text not null, customer_name text, product_name text not null,
  quantity numeric(16,3) not null default 0, status text not null default 'new',
  due_date date, created_at timestamptz not null default now(), unique(factory_id,order_number)
);
create table if not exists public.wdrvm_financial_entries (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  entry_type text not null check(entry_type in ('income','expense')), category text not null,
  amount numeric(16,2) not null check(amount>=0), currency text, entry_date date not null default current_date,
  notes text, created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_energy_readings (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null references public.wdrvm_factories(id) on delete cascade,
  source_name text not null, consumption_kwh numeric(16,3) not null default 0,
  unit_rate numeric(16,4) not null default 0, reading_date date not null default current_date,
  created_at timestamptz not null default now()
);
create table if not exists public.wdrvm_subscriptions (
  id uuid primary key default gen_random_uuid(), factory_id uuid not null unique references public.wdrvm_factories(id) on delete cascade,
  plan_code text not null default 'trial', status text not null default 'pending',
  billing_cycle text check(billing_cycle in ('monthly','yearly')), starts_at timestamptz,
  ends_at timestamptz, external_reference text, created_at timestamptz not null default now()
);

-- Enable row-level security on every tenant-owned table.
alter table public.wdrvm_profiles enable row level security;
alter table public.wdrvm_factories enable row level security;
alter table public.wdrvm_factory_members enable row level security;
alter table public.wdrvm_production enable row level security;
alter table public.wdrvm_machines enable row level security;
alter table public.wdrvm_workers enable row level security;
alter table public.wdrvm_maintenance enable row level security;
alter table public.wdrvm_inventory enable row level security;
alter table public.wdrvm_quality_checks enable row level security;
alter table public.wdrvm_orders enable row level security;
alter table public.wdrvm_financial_entries enable row level security;
alter table public.wdrvm_energy_readings enable row level security;
alter table public.wdrvm_subscriptions enable row level security;

drop policy if exists "profile self read" on public.wdrvm_profiles;
create policy "profile self read" on public.wdrvm_profiles for select to authenticated using (user_id=auth.uid() or public.wdrvm_is_platform_admin());
drop policy if exists "profile self update" on public.wdrvm_profiles;
create policy "profile self update" on public.wdrvm_profiles for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid() and platform_role='user');

drop policy if exists "factory members read" on public.wdrvm_factories;
create policy "factory members read" on public.wdrvm_factories for select to authenticated using(public.wdrvm_is_member(id) or public.wdrvm_is_platform_admin());
drop policy if exists "factory owners update" on public.wdrvm_factories;
create policy "factory owners update" on public.wdrvm_factories for update to authenticated using(public.wdrvm_has_role(id,array['owner','manager']) or public.wdrvm_is_platform_admin()) with check(public.wdrvm_has_role(id,array['owner','manager']) or public.wdrvm_is_platform_admin());

drop policy if exists "members view membership" on public.wdrvm_factory_members;
create policy "members view membership" on public.wdrvm_factory_members for select to authenticated using(public.wdrvm_is_member(factory_id) or public.wdrvm_is_platform_admin());
drop policy if exists "owners manage membership" on public.wdrvm_factory_members;
create policy "owners manage membership" on public.wdrvm_factory_members for all to authenticated using(public.wdrvm_has_role(factory_id,array['owner','manager']) or public.wdrvm_is_platform_admin()) with check(public.wdrvm_has_role(factory_id,array['owner','manager']) or public.wdrvm_is_platform_admin());

-- Standard tenant isolation policies. Members can read; only operational roles can write.
do $policies$
declare t text;
begin
 foreach t in array array['wdrvm_production','wdrvm_machines','wdrvm_workers','wdrvm_maintenance','wdrvm_inventory','wdrvm_quality_checks','wdrvm_orders','wdrvm_financial_entries','wdrvm_energy_readings'] loop
  execute format('drop policy if exists tenant_read on public.%I',t);
  execute format('create policy tenant_read on public.%I for select to authenticated using(public.wdrvm_is_member(factory_id) or public.wdrvm_is_platform_admin())',t);
  execute format('drop policy if exists tenant_insert on public.%I',t);
  execute format('create policy tenant_insert on public.%I for insert to authenticated with check(public.wdrvm_has_role(factory_id,array[''owner'',''manager'',''engineer'',''operator'']) or public.wdrvm_is_platform_admin())',t);
  execute format('drop policy if exists tenant_update on public.%I',t);
  execute format('create policy tenant_update on public.%I for update to authenticated using(public.wdrvm_has_role(factory_id,array[''owner'',''manager'',''engineer'',''operator'']) or public.wdrvm_is_platform_admin()) with check(public.wdrvm_has_role(factory_id,array[''owner'',''manager'',''engineer'',''operator'']) or public.wdrvm_is_platform_admin())',t);
  execute format('drop policy if exists tenant_delete on public.%I',t);
  execute format('create policy tenant_delete on public.%I for delete to authenticated using(public.wdrvm_has_role(factory_id,array[''owner'',''manager'']) or public.wdrvm_is_platform_admin())',t);
 end loop;
end $policies$;

drop policy if exists "subscription owner read" on public.wdrvm_subscriptions;
create policy "subscription owner read" on public.wdrvm_subscriptions for select to authenticated using(public.wdrvm_has_role(factory_id,array['owner']) or public.wdrvm_is_platform_admin());
drop policy if exists "subscription admin manage" on public.wdrvm_subscriptions;
create policy "subscription admin manage" on public.wdrvm_subscriptions for all to authenticated using(public.wdrvm_is_platform_admin()) with check(public.wdrvm_is_platform_admin());

grant execute on function public.wdrvm_create_factory(text,text) to authenticated;
grant execute on function public.wdrvm_is_member(uuid) to authenticated;
grant execute on function public.wdrvm_has_role(uuid,text[]) to authenticated;
grant execute on function public.wdrvm_is_platform_admin() to authenticated;
