-- WDRVM 2027: secure subscription control for canonical organization tenants.
-- Apply after 202612130002_wdrvm_reconcile.sql in Supabase SQL Editor.
-- No existing records are deleted or rewritten.

create table if not exists public.wdrvm_platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.wdrvm_platform_admins enable row level security;
-- Deliberately no client-facing policies: only SECURITY DEFINER RPCs can inspect this table.

alter table public.wdrvm_org_subscriptions
  add column if not exists billing_cycle text,
  add column if not exists amount numeric(12,2) not null default 0,
  add column if not exists currency text not null default 'USD',
  add column if not exists notes text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'wdrvm_org_subscriptions_billing_cycle_check'
      and conrelid = 'public.wdrvm_org_subscriptions'::regclass
  ) then
    alter table public.wdrvm_org_subscriptions
      add constraint wdrvm_org_subscriptions_billing_cycle_check
      check (billing_cycle is null or billing_cycle in ('monthly','yearly'));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'wdrvm_org_subscriptions_amount_check'
      and conrelid = 'public.wdrvm_org_subscriptions'::regclass
  ) then
    alter table public.wdrvm_org_subscriptions
      add constraint wdrvm_org_subscriptions_amount_check check (amount >= 0);
  end if;
end $$;

create or replace function public.wdrvm_get_my_subscription()
returns table (
  organization_id uuid,
  organization_name text,
  plan text,
  status text,
  billing_cycle text,
  starts_at timestamptz,
  ends_at timestamptz,
  amount numeric,
  currency text
)
language sql
stable
security definer
set search_path = public, auth
as $$
  select o.id, o.name, s.plan, s.status, s.billing_cycle,
         s.starts_at, s.ends_at, s.amount, s.currency
  from public.wdrvm_organizations o
  join public.wdrvm_org_subscriptions s on s.organization_id = o.id
  where public.wdrvm_is_member(o.id)
  order by o.created_at;
$$;

create or replace function public.wdrvm_admin_list_subscriptions()
returns table (
  organization_id uuid,
  organization_name text,
  owner_id uuid,
  plan text,
  status text,
  billing_cycle text,
  starts_at timestamptz,
  ends_at timestamptz,
  amount numeric,
  currency text
)
language plpgsql
stable
security definer
set search_path = public, auth
as $$
begin
  if not exists (select 1 from public.wdrvm_platform_admins a where a.user_id = auth.uid()) then
    raise exception 'غير مصرح: صلاحية مدير المنصة مطلوبة';
  end if;
  return query
    select o.id, o.name, o.owner_id, s.plan, s.status, s.billing_cycle,
           s.starts_at, s.ends_at, s.amount, s.currency
    from public.wdrvm_organizations o
    join public.wdrvm_org_subscriptions s on s.organization_id = o.id
    order by o.created_at desc;
end;
$$;

create or replace function public.wdrvm_admin_set_subscription(
  p_organization_id uuid,
  p_plan text,
  p_status text,
  p_billing_cycle text default null,
  p_starts_at timestamptz default now(),
  p_ends_at timestamptz default null,
  p_amount numeric default 0,
  p_currency text default 'USD',
  p_notes text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if not exists (select 1 from public.wdrvm_platform_admins a where a.user_id = auth.uid()) then
    raise exception 'غير مصرح: صلاحية مدير المنصة مطلوبة';
  end if;
  if p_plan not in ('trial','monthly','yearly') then raise exception 'خطة غير صالحة'; end if;
  if p_status not in ('trial','active','past_due','cancelled','expired','suspended') then raise exception 'حالة اشتراك غير صالحة'; end if;
  if p_billing_cycle is not null and p_billing_cycle not in ('monthly','yearly') then raise exception 'دورة فوترة غير صالحة'; end if;
  if coalesce(p_amount,0) < 0 then raise exception 'قيمة الاشتراك لا يمكن أن تكون سالبة'; end if;
  if not exists (select 1 from public.wdrvm_organizations o where o.id = p_organization_id) then
    raise exception 'المنشأة غير موجودة';
  end if;
  insert into public.wdrvm_org_subscriptions
    (organization_id,plan,status,billing_cycle,starts_at,ends_at,amount,currency,notes,updated_at)
  values
    (p_organization_id,p_plan,p_status,p_billing_cycle,coalesce(p_starts_at,now()),p_ends_at,
     coalesce(p_amount,0),coalesce(nullif(trim(p_currency),''),'USD'),p_notes,now())
  on conflict (organization_id) do update set
    plan=excluded.plan, status=excluded.status, billing_cycle=excluded.billing_cycle,
    starts_at=excluded.starts_at, ends_at=excluded.ends_at, amount=excluded.amount,
    currency=excluded.currency, notes=excluded.notes, updated_at=now();
  return true;
end;
$$;

revoke all on function public.wdrvm_get_my_subscription() from public;
revoke all on function public.wdrvm_admin_list_subscriptions() from public;
revoke all on function public.wdrvm_admin_set_subscription(uuid,text,text,text,timestamptz,timestamptz,numeric,text,text) from public;
grant execute on function public.wdrvm_get_my_subscription() to authenticated;
grant execute on function public.wdrvm_admin_list_subscriptions() to authenticated;
grant execute on function public.wdrvm_admin_set_subscription(uuid,text,text,text,timestamptz,timestamptz,numeric,text,text) to authenticated;
