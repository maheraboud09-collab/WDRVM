-- WDRVM SaaS foundation: tenant isolation and industrial asset registry.
-- Apply only to a staging Supabase project after reviewing existing schema and backups.
begin;

create extension if not exists pgcrypto;

create table if not exists public.wdrvm_organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 160),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,62}$'),
  industry text not null default 'general',
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.wdrvm_memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','admin','engineer','supervisor','operator','viewer','billing')),
  status text not null default 'active' check (status in ('invited','active','suspended')),
  created_at timestamptz not null default now(),
  unique (organization_id,user_id)
);
create index if not exists wdrvm_memberships_user_idx on public.wdrvm_memberships(user_id,organization_id);

create table if not exists public.wdrvm_sites (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  name text not null,
  timezone text not null default 'UTC',
  location_label text,
  created_at timestamptz not null default now(),
  unique (organization_id,id)
);
create index if not exists wdrvm_sites_org_idx on public.wdrvm_sites(organization_id);

create table if not exists public.wdrvm_assets (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  site_id uuid not null,
  asset_code text not null,
  name text not null,
  asset_type text not null default 'machine',
  manufacturer text,
  model text,
  status text not null default 'unknown' check (status in ('running','stopped','maintenance','alarm','unknown')),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id,asset_code),
  foreign key (organization_id,site_id) references public.wdrvm_sites(organization_id,id) on delete cascade
);
create index if not exists wdrvm_assets_org_site_idx on public.wdrvm_assets(organization_id,site_id);

create table if not exists public.wdrvm_telemetry (
  id bigint generated always as identity primary key,
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  site_id uuid not null,
  asset_id uuid not null,
  tag text not null,
  value_numeric double precision,
  value_text text,
  unit text,
  quality text not null default 'unknown' check (quality in ('good','uncertain','bad','unknown')),
  observed_at timestamptz not null,
  ingested_at timestamptz not null default now(),
  source_id text,
  foreign key (organization_id,site_id) references public.wdrvm_sites(organization_id,id) on delete cascade,
  foreign key (organization_id,asset_id) references public.wdrvm_assets(organization_id,id) on delete cascade,
  check (value_numeric is not null or value_text is not null)
);
create index if not exists wdrvm_telemetry_org_time_idx on public.wdrvm_telemetry(organization_id,observed_at desc);
create index if not exists wdrvm_telemetry_asset_tag_time_idx on public.wdrvm_telemetry(asset_id,tag,observed_at desc);

create table if not exists public.wdrvm_audit_events (
  id bigint generated always as identity primary key,
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  event_type text not null,
  resource_type text not null,
  resource_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists wdrvm_audit_org_time_idx on public.wdrvm_audit_events(organization_id,created_at desc);

-- SECURITY DEFINER helper avoids recursive membership RLS checks.
create or replace function public.wdrvm_is_member(p_org uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org
      and m.user_id = auth.uid()
      and m.status = 'active'
  );
$$;

create or replace function public.wdrvm_has_role(p_org uuid, p_roles text[])
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = p_org
      and m.user_id = auth.uid()
      and m.status = 'active'
      and m.role = any(p_roles)
  );
$$;

alter table public.wdrvm_organizations enable row level security;
alter table public.wdrvm_memberships enable row level security;
alter table public.wdrvm_sites enable row level security;
alter table public.wdrvm_assets enable row level security;
alter table public.wdrvm_telemetry enable row level security;
alter table public.wdrvm_audit_events enable row level security;

drop policy if exists wdrvm_org_select on public.wdrvm_organizations;
create policy wdrvm_org_select on public.wdrvm_organizations for select to authenticated using (public.wdrvm_is_member(id));
drop policy if exists wdrvm_org_insert on public.wdrvm_organizations;
create policy wdrvm_org_insert on public.wdrvm_organizations for insert to authenticated with check (created_by = auth.uid());
drop policy if exists wdrvm_org_update on public.wdrvm_organizations;
create policy wdrvm_org_update on public.wdrvm_organizations for update to authenticated using (public.wdrvm_has_role(id,array['owner','admin'])) with check (public.wdrvm_has_role(id,array['owner','admin']));

drop policy if exists wdrvm_members_select on public.wdrvm_memberships;
create policy wdrvm_members_select on public.wdrvm_memberships for select to authenticated using (public.wdrvm_is_member(organization_id));
drop policy if exists wdrvm_members_manage on public.wdrvm_memberships;
drop policy if exists wdrvm_members_insert on public.wdrvm_memberships;
drop policy if exists wdrvm_members_update on public.wdrvm_memberships;
drop policy if exists wdrvm_members_delete on public.wdrvm_memberships;
-- Owner role assignment is reserved for the trusted onboarding workflow.
create policy wdrvm_members_insert on public.wdrvm_memberships for insert to authenticated
with check (
  public.wdrvm_has_role(organization_id,array['owner','admin'])
  and role <> 'owner'
);
create policy wdrvm_members_update on public.wdrvm_memberships for update to authenticated
using (
  public.wdrvm_has_role(organization_id,array['owner','admin'])
  and role <> 'owner'
)
with check (
  public.wdrvm_has_role(organization_id,array['owner','admin'])
  and role <> 'owner'
);
create policy wdrvm_members_delete on public.wdrvm_memberships for delete to authenticated
using (
  public.wdrvm_has_role(organization_id,array['owner','admin'])
  and role <> 'owner'
);

drop policy if exists wdrvm_sites_select on public.wdrvm_sites;
create policy wdrvm_sites_select on public.wdrvm_sites for select to authenticated using (public.wdrvm_is_member(organization_id));
drop policy if exists wdrvm_sites_write on public.wdrvm_sites;
create policy wdrvm_sites_write on public.wdrvm_sites for all to authenticated
using (public.wdrvm_has_role(organization_id,array['owner','admin','engineer']))
with check (public.wdrvm_has_role(organization_id,array['owner','admin','engineer']));

drop policy if exists wdrvm_assets_select on public.wdrvm_assets;
create policy wdrvm_assets_select on public.wdrvm_assets for select to authenticated using (public.wdrvm_is_member(organization_id));
drop policy if exists wdrvm_assets_write on public.wdrvm_assets;
create policy wdrvm_assets_write on public.wdrvm_assets for all to authenticated
using (public.wdrvm_has_role(organization_id,array['owner','admin','engineer']))
with check (public.wdrvm_has_role(organization_id,array['owner','admin','engineer']));

drop policy if exists wdrvm_telemetry_select on public.wdrvm_telemetry;
create policy wdrvm_telemetry_select on public.wdrvm_telemetry for select to authenticated using (public.wdrvm_is_member(organization_id));
-- Telemetry ingestion is server/edge-gateway only; do not grant client insert policy.
drop policy if exists wdrvm_audit_select on public.wdrvm_audit_events;
create policy wdrvm_audit_select on public.wdrvm_audit_events for select to authenticated using (public.wdrvm_has_role(organization_id,array['owner','admin']));
-- Audit writes are server-only; no client insert/update/delete policies.

revoke all on function public.wdrvm_is_member(uuid) from public;
revoke all on function public.wdrvm_has_role(uuid,text[]) from public;
grant execute on function public.wdrvm_is_member(uuid) to authenticated;
grant execute on function public.wdrvm_has_role(uuid,text[]) to authenticated;

commit;
