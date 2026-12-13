-- WDRVM 2027: immutable factory membership audit trail.
-- Apply after 202612130004_factory_team_access.sql.

create table if not exists public.wdrvm_membership_audit (
  id bigint generated always as identity primary key,
  organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  target_user_id uuid references auth.users(id) on delete set null,
  action text not null check (action in ('member_added','role_changed','member_removed')),
  old_role text,
  new_role text,
  created_at timestamptz not null default now()
);

create index if not exists wdrvm_membership_audit_org_created_idx
  on public.wdrvm_membership_audit (organization_id, created_at desc);

alter table public.wdrvm_membership_audit enable row level security;

create or replace function public.wdrvm_capture_membership_audit()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.wdrvm_membership_audit
      (organization_id, actor_user_id, target_user_id, action, old_role, new_role)
    values
      (new.organization_id, auth.uid(), new.user_id, 'member_added', null, new.role);
    return new;
  elsif tg_op = 'UPDATE' then
    if old.role is distinct from new.role then
      insert into public.wdrvm_membership_audit
        (organization_id, actor_user_id, target_user_id, action, old_role, new_role)
      values
        (new.organization_id, auth.uid(), new.user_id, 'role_changed', old.role, new.role);
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    insert into public.wdrvm_membership_audit
      (organization_id, actor_user_id, target_user_id, action, old_role, new_role)
    values
      (old.organization_id, auth.uid(), old.user_id, 'member_removed', old.role, null);
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists wdrvm_membership_audit_trigger on public.wdrvm_memberships;
create trigger wdrvm_membership_audit_trigger
after insert or update of role or delete on public.wdrvm_memberships
for each row execute function public.wdrvm_capture_membership_audit();

create or replace function public.wdrvm_list_membership_audit(p_org uuid, p_limit integer default 50)
returns table (
  id bigint,
  actor_user_id uuid,
  target_user_id uuid,
  action text,
  old_role text,
  new_role text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if not exists (
    select 1
    from public.wdrvm_memberships m
    where m.organization_id = p_org
      and m.user_id = auth.uid()
      and m.role in ('owner','admin','manager')
  ) then
    raise exception 'غير مصرح: عرض سجل التدقيق للمديرين فقط';
  end if;

  return query
    select a.id, a.actor_user_id, a.target_user_id, a.action,
           a.old_role, a.new_role, a.created_at
    from public.wdrvm_membership_audit a
    where a.organization_id = p_org
    order by a.created_at desc, a.id desc
    limit greatest(1, least(coalesce(p_limit, 50), 200));
end;
$$;

revoke all on public.wdrvm_membership_audit from public, anon, authenticated;
revoke all on function public.wdrvm_capture_membership_audit() from public, anon, authenticated;
revoke all on function public.wdrvm_list_membership_audit(uuid, integer) from public;

grant execute on function public.wdrvm_list_membership_audit(uuid, integer) to authenticated;
