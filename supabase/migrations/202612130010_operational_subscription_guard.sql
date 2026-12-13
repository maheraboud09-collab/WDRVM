-- WDRVM 2027: subscription and role enforcement for all normalized operational modules.
-- Apply after 202612130009_subscription_enforcement.sql.
-- Existing operational records are retained.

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
      and m.role in ('owner','admin','manager','employee')
      and s.status in ('trial','active')
      and (s.ends_at is null or s.ends_at > now())
      and s.starts_at <= now()
  );
$$;

-- Security-definer RPCs must enforce the same entitlement as the JSON records table.
create or replace function public.wdrvm_guard_subscription_write()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_org uuid;
begin
  if tg_op = 'DELETE' then
    v_org := coalesce(
      nullif(to_jsonb(old)->>'organization_id','')::uuid,
      nullif(to_jsonb(old)->>'org_id','')::uuid
    );
  else
    v_org := coalesce(
      nullif(to_jsonb(new)->>'organization_id','')::uuid,
      nullif(to_jsonb(new)->>'org_id','')::uuid
    );
  end if;

  if v_org is null or not public.wdrvm_subscription_allows_write(v_org) then
    raise exception 'الاشتراك غير فعال أو انتهت صلاحيته. يمكنك قراءة بيانات المنشأة وتجديد الاشتراك للمتابعة.';
  end if;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

drop trigger if exists wdrvm_assets_subscription_guard on public.wdrvm_assets;
create trigger wdrvm_assets_subscription_guard
before insert or update or delete on public.wdrvm_assets
for each row execute function public.wdrvm_guard_subscription_write();

drop trigger if exists wdrvm_maintenance_subscription_guard on public.wdrvm_maintenance_orders;
create trigger wdrvm_maintenance_subscription_guard
before insert or update or delete on public.wdrvm_maintenance_orders
for each row execute function public.wdrvm_guard_subscription_write();

drop trigger if exists wdrvm_spare_parts_subscription_guard on public.wdrvm_spare_parts;
create trigger wdrvm_spare_parts_subscription_guard
before insert or update or delete on public.wdrvm_spare_parts
for each row execute function public.wdrvm_guard_subscription_write();

drop trigger if exists wdrvm_spare_movements_subscription_guard on public.wdrvm_spare_part_movements;
create trigger wdrvm_spare_movements_subscription_guard
before insert or update or delete on public.wdrvm_spare_part_movements
for each row execute function public.wdrvm_guard_subscription_write();

revoke all on function public.wdrvm_guard_subscription_write() from public, anon, authenticated;
revoke all on function public.wdrvm_subscription_allows_write(uuid) from public, anon;
grant execute on function public.wdrvm_subscription_allows_write(uuid) to authenticated;
