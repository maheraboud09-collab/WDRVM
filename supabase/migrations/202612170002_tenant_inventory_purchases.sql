begin;
alter table public.materials add column if not exists organization_id uuid references public.wdrvm_organizations(id) on delete cascade;
alter table public.purchases add column if not exists organization_id uuid references public.wdrvm_organizations(id) on delete cascade;
create index if not exists materials_org_created_idx on public.materials(organization_id,created_at desc) where organization_id is not null;
create index if not exists purchases_org_date_idx on public.purchases(organization_id,purchase_date desc,created_at desc) where organization_id is not null;
create or replace function public.wdrvm_materials_write_allowed(p_org uuid,p_roles text[])
returns boolean language sql stable security definer set search_path=pg_catalog,public,auth
as $$
 select exists(select 1 from public.wdrvm_memberships m join public.wdrvm_org_subscriptions s on s.organization_id=m.organization_id
 where m.organization_id=p_org and m.user_id=auth.uid() and m.role=any(p_roles) and s.status in ('trial','active')
 and s.starts_at<=now() and (s.ends_at is null or s.ends_at>now()));
$$;
revoke all on function public.wdrvm_materials_write_allowed(uuid,text[]) from public,anon;
grant execute on function public.wdrvm_materials_write_allowed(uuid,text[]) to authenticated;
alter table public.materials enable row level security;
alter table public.purchases enable row level security;
drop policy if exists "Users manage own records" on public.materials;
drop policy if exists "Users manage own records" on public.purchases;
create policy materials_personal_read on public.materials for select to authenticated using(organization_id is null and created_by=(select auth.uid()));
create policy materials_tenant_read on public.materials for select to authenticated using(organization_id is not null and public.wdrvm_is_member(organization_id));
create policy materials_insert on public.materials for insert to authenticated with check(created_by=(select auth.uid()) and (organization_id is null or public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager'])));
create policy materials_update on public.materials for update to authenticated using((organization_id is null and created_by=(select auth.uid())) or (organization_id is not null and public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager']))) with check(created_by=(select auth.uid()) and (organization_id is null or public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager'])));
create policy materials_delete on public.materials for delete to authenticated using((organization_id is null and created_by=(select auth.uid())) or (organization_id is not null and public.wdrvm_materials_write_allowed(organization_id,array['owner','admin'])));
create policy purchases_personal_read on public.purchases for select to authenticated using(organization_id is null and created_by=(select auth.uid()));
create policy purchases_tenant_read on public.purchases for select to authenticated using(organization_id is not null and public.wdrvm_is_member(organization_id));
create policy purchases_insert on public.purchases for insert to authenticated with check(created_by=(select auth.uid()) and (organization_id is null or public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager'])));
create policy purchases_update on public.purchases for update to authenticated using((organization_id is null and created_by=(select auth.uid())) or (organization_id is not null and public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager']))) with check(created_by=(select auth.uid()) and (organization_id is null or public.wdrvm_materials_write_allowed(organization_id,array['owner','admin','manager'])));
create policy purchases_delete on public.purchases for delete to authenticated using((organization_id is null and created_by=(select auth.uid())) or (organization_id is not null and public.wdrvm_materials_write_allowed(organization_id,array['owner','admin'])));
commit;