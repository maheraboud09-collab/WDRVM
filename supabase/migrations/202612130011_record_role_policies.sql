-- WDRVM 2027: role-aware access policies for shared operational records.
-- Apply after 202612130010_operational_subscription_guard.sql.
-- All organization members can read their tenant's records. Viewers are read-only.
-- Employees can add records; only owner/admin/manager can edit or delete shared records.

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
using (
  public.wdrvm_is_member(org_id)
  and exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = org_id
      and m.user_id = auth.uid()
      and m.role in ('owner','admin','manager')
  )
  and public.wdrvm_subscription_allows_write(org_id)
)
with check (
  public.wdrvm_is_member(org_id)
  and user_id = auth.uid()
  and exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = org_id
      and m.user_id = auth.uid()
      and m.role in ('owner','admin','manager')
  )
  and public.wdrvm_subscription_allows_write(org_id)
);

drop policy if exists wdrvm_records_delete on public.wdrvm_records;
create policy wdrvm_records_delete on public.wdrvm_records
for delete to authenticated
using (
  public.wdrvm_is_member(org_id)
  and exists (
    select 1 from public.wdrvm_memberships m
    where m.organization_id = org_id
      and m.user_id = auth.uid()
      and m.role in ('owner','admin','manager')
  )
  and public.wdrvm_subscription_allows_write(org_id)
);
