-- WDRVM tenant data policy correction.
-- Removes a legacy DELETE policy that bypassed organization membership checks.
-- Restricts record updates to the authenticated record owner within an organization
-- where the user remains a member. Adds indexes for common tenant-scoped lookups.
begin;
drop policy if exists "Users delete own records" on public.wdrvm_records;
drop policy if exists wdrvm_records_update on public.wdrvm_records;
create policy wdrvm_records_update on public.wdrvm_records
for update to authenticated
using (public.wdrvm_is_member(org_id) and user_id = (select auth.uid()))
with check (public.wdrvm_is_member(org_id) and user_id = (select auth.uid()));
create index if not exists wdrvm_memberships_user_org_idx
on public.wdrvm_memberships(user_id, organization_id);
create index if not exists wdrvm_records_org_category_created_idx
on public.wdrvm_records(org_id, category, created_at desc);
commit;
