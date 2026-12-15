-- WDRVM 2027 security hardening: tenant-scoped RLS and authenticated-only RPC execution.
-- Applied to the connected Supabase project on 2026-12-16. Safe to re-run.
drop policy if exists wdrvm_assets_delete on public.wdrvm_assets;
create policy wdrvm_assets_delete on public.wdrvm_assets for delete to authenticated
using (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_assets.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager')));
drop policy if exists wdrvm_assets_insert on public.wdrvm_assets;
create policy wdrvm_assets_insert on public.wdrvm_assets for insert to authenticated
with check (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_assets.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')));
drop policy if exists wdrvm_assets_update on public.wdrvm_assets;
create policy wdrvm_assets_update on public.wdrvm_assets for update to authenticated
using (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_assets.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')))
with check (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_assets.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')));
drop policy if exists wdrvm_maintenance_delete on public.wdrvm_maintenance_orders;
create policy wdrvm_maintenance_delete on public.wdrvm_maintenance_orders for delete to authenticated
using (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_maintenance_orders.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager')));
drop policy if exists wdrvm_maintenance_insert on public.wdrvm_maintenance_orders;
create policy wdrvm_maintenance_insert on public.wdrvm_maintenance_orders for insert to authenticated
with check (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_maintenance_orders.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')));
drop policy if exists wdrvm_maintenance_update on public.wdrvm_maintenance_orders;
create policy wdrvm_maintenance_update on public.wdrvm_maintenance_orders for update to authenticated
using (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_maintenance_orders.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')))
with check (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_maintenance_orders.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager','employee')));
drop policy if exists wdrvm_membership_audit_read on public.wdrvm_membership_audit;
create policy wdrvm_membership_audit_read on public.wdrvm_membership_audit for select to authenticated
using (exists (select 1 from public.wdrvm_memberships m where m.organization_id = wdrvm_membership_audit.organization_id and m.user_id = (select auth.uid()) and m.role in ('owner','admin','manager')));
revoke all on function public.wdrvm_add_member_by_email(uuid,text,text) from public, anon;
grant execute on function public.wdrvm_add_member_by_email(uuid,text,text) to authenticated;
revoke all on function public.wdrvm_admin_list_subscriptions() from public, anon;
grant execute on function public.wdrvm_admin_list_subscriptions() to authenticated;
revoke all on function public.wdrvm_admin_set_subscription(uuid,text,text,text,timestamptz,timestamptz,numeric,text,text) from public, anon;
grant execute on function public.wdrvm_admin_set_subscription(uuid,text,text,text,timestamptz,timestamptz,numeric,text,text) to authenticated;
revoke all on function public.wdrvm_bootstrap_org(text) from public, anon;
grant execute on function public.wdrvm_bootstrap_org(text) to authenticated;
revoke all on function public.wdrvm_capture_membership_audit() from public, anon, authenticated;
revoke all on function public.wdrvm_create_maintenance_order(uuid,uuid,text,text,text,uuid,timestamptz) from public, anon;
grant execute on function public.wdrvm_create_maintenance_order(uuid,uuid,text,text,text,uuid,timestamptz) to authenticated;
revoke all on function public.wdrvm_get_my_subscription() from public, anon;
grant execute on function public.wdrvm_get_my_subscription() to authenticated;
revoke all on function public.wdrvm_is_member(uuid) from public, anon;
grant execute on function public.wdrvm_is_member(uuid) to authenticated;
revoke all on function public.wdrvm_list_assets(uuid) from public, anon;
grant execute on function public.wdrvm_list_assets(uuid) to authenticated;
revoke all on function public.wdrvm_list_maintenance_orders(uuid,integer) from public, anon;
grant execute on function public.wdrvm_list_maintenance_orders(uuid,integer) to authenticated;
revoke all on function public.wdrvm_list_members(uuid) from public, anon;
grant execute on function public.wdrvm_list_members(uuid) to authenticated;
revoke all on function public.wdrvm_list_membership_audit(uuid,integer) from public, anon;
grant execute on function public.wdrvm_list_membership_audit(uuid,integer) to authenticated;
revoke all on function public.wdrvm_my_role(uuid) from public, anon;
grant execute on function public.wdrvm_my_role(uuid) to authenticated;
revoke all on function public.wdrvm_remove_member(uuid,uuid) from public, anon;
grant execute on function public.wdrvm_remove_member(uuid,uuid) to authenticated;
revoke all on function public.wdrvm_save_asset(uuid,text,text,text,text,text) from public, anon;
grant execute on function public.wdrvm_save_asset(uuid,text,text,text,text,text) to authenticated;
revoke all on function public.wdrvm_update_maintenance_status(uuid,uuid,text) from public, anon;
grant execute on function public.wdrvm_update_maintenance_status(uuid,uuid,text) to authenticated;
revoke all on function public.wdrvm_update_member_role(uuid,uuid,text) from public, anon;
grant execute on function public.wdrvm_update_member_role(uuid,uuid,text) to authenticated;
revoke all on function public.rls_auto_enable() from public, anon, authenticated;