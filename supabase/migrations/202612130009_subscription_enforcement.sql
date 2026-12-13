-- WDRVM 2027: enforce paid/trial access on the server while preserving read-only access to factory data.
-- Apply after 202612130008_spare_parts_inventory.sql.
-- Existing data is retained. Existing open-ended trial records receive a 14-day end date.

create or replace function public.wdrvm_subscription_allows_write(p_org uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth
as $$
  select exists (
    select 1
    from public.wdrvm_memberships m
    join public.wdrvm_org_subscriptions s on s.organization_id = m.organization_id
    where m.organization_id = p_org
      and m.user_id = auth.uid()
      and s.status in ('trial','active')
      and (s.ends_at is null or s.ends_at > now())
      and s.starts_at <= now()
  );
$$;

-- Close only legacy trial rows that had no expiry. Paid/other states are untouched.
update public.wdrvm_org_subscriptions
set ends_at = coalesce(starts_at, now()) + interval '14 days',
    updated_at = now()
where status = 'trial' and ends_at is null;

-- New organizations receive a finite 14-day trial, not an unlimited trial.
create or replace function public.wdrvm_bootstrap_org(p_name text default 'مصنعي')
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_org uuid;
begin
  if v_user is null then raise exception 'Authentication required'; end if;

  select organization_id into v_org
  from public.wdrvm_memberships
  where user_id = v_user
  order by created_at
  limit 1;

  if v_org is null then
    insert into public.wdrvm_organizations(name, owner_id)
    values (coalesce(nullif(trim(p_name), ''), 'مصنعي'), v_user)
    returning id into v_org;

    insert into public.wdrvm_memberships(organization_id, user_id, role)
    values (v_org, v_user, 'owner')
    on conflict do nothing;

    insert into public.wdrvm_org_subscriptions
      (organization_id, plan, status, starts_at, ends_at)
    values
      (v_org, 'trial', 'trial', now(), now() + interval '14 days')
    on conflict (organization_id) do nothing;
  end if;

  return v_org;
end;
$$;

-- Preserve read-only access to the tenant's records after expiry so the owner can
-- inspect/export their information. All data writes require a valid trial/active plan.
drop policy if exists wdrvm_records_insert on public.wdrvm_records;
create policy wdrvm_records_insert on public.wdrvm_records
for insert to authenticated
with check (
  public.wdrvm_is_member(org_id)
  and user_id = auth.uid()
  and public.wdrvm_subscription_allows_write(org_id)
);

drop policy if exists wdrvm_records_update on public.wdrvm_records;
create policy wdrvm_records_update on public.wdrvm_records
for update to authenticated
using (public.wdrvm_is_member(org_id))
with check (
  public.wdrvm_is_member(org_id)
  and user_id = auth.uid()
  and public.wdrvm_subscription_allows_write(org_id)
);

drop policy if exists wdrvm_records_delete on public.wdrvm_records;
create policy wdrvm_records_delete on public.wdrvm_records
for delete to authenticated
using (
  public.wdrvm_is_member(org_id)
  and public.wdrvm_subscription_allows_write(org_id)
);

create or replace function public.wdrvm_get_subscription_access()
returns table (
  organization_id uuid,
  status text,
  ends_at timestamptz,
  can_write boolean,
  days_remaining integer
)
language sql
stable
security definer
set search_path = pg_catalog, public, auth
as $$
  select s.organization_id, s.status, s.ends_at,
         (s.status in ('trial','active') and s.starts_at <= now()
          and (s.ends_at is null or s.ends_at > now())) as can_write,
         case when s.ends_at is null then null
              else greatest(0, ceil(extract(epoch from (s.ends_at-now()))/86400.0)::integer)
         end
  from public.wdrvm_org_subscriptions s
  join public.wdrvm_memberships m on m.organization_id=s.organization_id
  where m.user_id=auth.uid()
  order by s.starts_at desc;
$$;

revoke all on function public.wdrvm_subscription_allows_write(uuid) from public;
revoke all on function public.wdrvm_get_subscription_access() from public;
grant execute on function public.wdrvm_subscription_allows_write(uuid) to authenticated;
grant execute on function public.wdrvm_get_subscription_access() to authenticated;
grant execute on function public.wdrvm_bootstrap_org(text) to authenticated;
