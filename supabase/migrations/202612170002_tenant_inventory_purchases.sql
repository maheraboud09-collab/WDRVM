-- WDRVM 2027: tenant-aware legacy materials and purchases.
-- Additive migration: preserves existing rows as private owner records (organization_id NULL).
-- Shared records become visible to members of their organization; writes require an active entitlement.

begin;

alter table public.materials
  add column if not exists organization_id uuid
  references public.wdrvm_organizations(id) on delete cascade;

alter table public.purchases
  add column if not exists organization_id uuid
  references public.wdrvm_organizations(id) on delete cascade;

create index if not exists materials_org_created_idx
  on public.materials(organization_id, created_at desc)
  where organization_id is not null;
create index if not exists purchases_org_date_idx
  on public.purchases(organization_id, purchase_date desc, created_at desc)
  where organization_id is not null;

alter table public.materials enable row level security;
alter table public.purchases enable row level security;

drop policy if exists "Users manage own records" on public.materials;
drop policy if exists "Users manage own records" on public.purchases;

-- Personal legacy rows remain private to their creator.
create policy materials_personal_read on public.materials
for select to authenticated
using (organization_id is null and created_by = (select auth.uid()));

create policy materials_tenant_read on public.materials
for select to authenticated
using (organization_id is not null and public.wdrvm_is_member(organization_id));

create policy materials_insert on public.materials
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and (
    organization_id is null
    or (
      public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
      and public.wdrvm_subscription_allows_write(organization_id)
    )
  )
);

create policy materials_update on public.materials
for update to authenticated
using (
  (organization_id is null and created_by = (select auth.uid()))
  or (
    organization_id is not null
    and public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
    and public.wdrvm_subscription_allows_write(organization_id)
  )
)
with check (
  created_by = (select auth.uid())
  and (
    organization_id is null
    or (
      public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
      and public.wdrvm_subscription_allows_write(organization_id)
    )
  )
);

create policy materials_delete on public.materials
for delete to authenticated
using (
  (organization_id is null and created_by = (select auth.uid()))
  or (
    organization_id is not null
    and public.wdrvm_has_role(organization_id, array['owner','admin'])
    and public.wdrvm_subscription_allows_write(organization_id)
  )
);

create policy purchases_personal_read on public.purchases
for select to authenticated
using (organization_id is null and created_by = (select auth.uid()));

create policy purchases_tenant_read on public.purchases
for select to authenticated
using (organization_id is not null and public.wdrvm_is_member(organization_id));

create policy purchases_insert on public.purchases
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and (
    organization_id is null
    or (
      public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
      and public.wdrvm_subscription_allows_write(organization_id)
    )
  )
);

create policy purchases_update on public.purchases
for update to authenticated
using (
  (organization_id is null and created_by = (select auth.uid()))
  or (
    organization_id is not null
    and public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
    and public.wdrvm_subscription_allows_write(organization_id)
  )
)
with check (
  created_by = (select auth.uid())
  and (
    organization_id is null
    or (
      public.wdrvm_has_role(organization_id, array['owner','admin','manager'])
      and public.wdrvm_subscription_allows_write(organization_id)
    )
  )
);

create policy purchases_delete on public.purchases
for delete to authenticated
using (
  (organization_id is null and created_by = (select auth.uid()))
  or (
    organization_id is not null
    and public.wdrvm_has_role(organization_id, array['owner','admin'])
    and public.wdrvm_subscription_allows_write(organization_id)
  )
);

commit;
