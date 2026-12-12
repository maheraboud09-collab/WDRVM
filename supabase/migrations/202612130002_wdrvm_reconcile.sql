-- WDRVM 2027: canonical organization-based data layer
-- Safe, additive reconciliation migration. Does not delete existing records.
create extension if not exists pgcrypto;

create table if not exists public.wdrvm_organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'مصنعي',
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.wdrvm_memberships (
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'owner' check (role in ('owner','admin','manager','employee','viewer')),
  created_at timestamptz not null default now(),
  primary key (organization_id,user_id)
);

create table if not exists public.wdrvm_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  org_id uuid references public.wdrvm_organizations(id) on delete cascade,
  category text not null default 'production',
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.wdrvm_records add column if not exists user_id uuid references auth.users(id) on delete cascade;
alter table public.wdrvm_records add column if not exists org_id uuid references public.wdrvm_organizations(id) on delete cascade;
alter table public.wdrvm_records add column if not exists category text not null default 'production';
alter table public.wdrvm_records add column if not exists data jsonb not null default '{}'::jsonb;
alter table public.wdrvm_records add column if not exists created_at timestamptz not null default now();

-- Keep billing data separate from legacy tables that may have incompatible shapes.
create table if not exists public.wdrvm_org_subscriptions (
  organization_id uuid primary key references public.wdrvm_organizations(id) on delete cascade,
  plan text not null default 'trial' check (plan in ('trial','monthly','yearly')),
  status text not null default 'trial' check (status in ('trial','active','past_due','cancelled','expired','suspended')),
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  updated_at timestamptz not null default now()
);

create or replace function public.wdrvm_is_member(p_org uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$
  select exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org and m.user_id = auth.uid()
  );
$$;

create or replace function public.wdrvm_bootstrap_org(p_name text default 'مصنعي')
returns uuid language plpgsql security definer set search_path = public, auth
as $$
declare v_user uuid := auth.uid(); v_org uuid;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select organization_id into v_org
  from public.wdrvm_memberships
  where user_id = v_user
  order by created_at limit 1;

  if v_org is null then
    insert into public.wdrvm_organizations(name,owner_id)
    values (coalesce(nullif(trim(p_name),''),'مصنعي'),v_user)
    returning id into v_org;
    insert into public.wdrvm_memberships(organization_id,user_id,role)
    values (v_org,v_user,'owner') on conflict do nothing;
    insert into public.wdrvm_org_subscriptions(organization_id,plan,status)
    values (v_org,'trial','trial') on conflict do nothing;
  end if;
  return v_org;
end;
$$;

-- Attach any legacy records to the existing user's organization without deleting them.
insert into public.wdrvm_organizations(name,owner_id)
select 'مصنعي', r.user_id
from (select distinct user_id from public.wdrvm_records where user_id is not null) r
where not exists (select 1 from public.wdrvm_organizations o where o.owner_id = r.user_id);

insert into public.wdrvm_memberships(organization_id,user_id,role)
select o.id,o.owner_id,'owner'
from public.wdrvm_organizations o
on conflict do nothing;

insert into public.wdrvm_org_subscriptions(organization_id,plan,status)
select o.id,'trial','trial'
from public.wdrvm_organizations o
on conflict do nothing;

update public.wdrvm_records r
set org_id = o.id
from public.wdrvm_organizations o
where r.org_id is null and r.user_id = o.owner_id;

create index if not exists wdrvm_records_org_created_idx
on public.wdrvm_records(org_id,created_at desc);

alter table public.wdrvm_organizations enable row level security;
alter table public.wdrvm_memberships enable row level security;
alter table public.wdrvm_org_subscriptions enable row level security;
alter table public.wdrvm_records enable row level security;

do $$
declare p record;
begin
  for p in select policyname,tablename from pg_policies
    where schemaname='public' and tablename in ('wdrvm_organizations','wdrvm_memberships','wdrvm_org_subscriptions','wdrvm_records')
  loop
    execute format('drop policy if exists %I on public.%I',p.policyname,p.tablename);
  end loop;
end $$;

create policy wdrvm_org_read on public.wdrvm_organizations
for select to authenticated using (public.wdrvm_is_member(id));
create policy wdrvm_members_read on public.wdrvm_memberships
for select to authenticated using (public.wdrvm_is_member(organization_id));
create policy wdrvm_subscription_read on public.wdrvm_org_subscriptions
for select to authenticated using (public.wdrvm_is_member(organization_id));

create policy wdrvm_records_read on public.wdrvm_records
for select to authenticated using (public.wdrvm_is_member(org_id));
create policy wdrvm_records_insert on public.wdrvm_records
for insert to authenticated with check (public.wdrvm_is_member(org_id) and user_id = auth.uid());
create policy wdrvm_records_update on public.wdrvm_records
for update to authenticated using (public.wdrvm_is_member(org_id))
with check (public.wdrvm_is_member(org_id) and user_id = auth.uid());
create policy wdrvm_records_delete on public.wdrvm_records
for delete to authenticated using (public.wdrvm_is_member(org_id) and user_id = auth.uid());

revoke all on function public.wdrvm_bootstrap_org(text) from public;
grant execute on function public.wdrvm_bootstrap_org(text) to authenticated;
grant execute on function public.wdrvm_is_member(uuid) to authenticated;
