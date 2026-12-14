-- Atomic first-tenant onboarding for the WDRVM SaaS schema.
-- Apply after 202612140001_wdrvm_saas_core.sql in staging first.
begin;

create or replace function public.wdrvm_create_org_with_owner(p_name text, p_industry text default 'general')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_org uuid;
  v_name text := nullif(trim(p_name), '');
  v_slug text;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if v_name is null or length(v_name) > 160 then
    raise exception 'invalid_organization_name' using errcode = '22023';
  end if;

  -- Reuse an existing active tenant for this identity; onboarding is idempotent.
  select m.organization_id into v_org
  from public.wdrvm_memberships m
  where m.user_id = v_user and m.status = 'active' and m.role = 'owner'
  order by m.created_at
  limit 1;

  if v_org is not null then
    return v_org;
  end if;

  v_slug := 'org-' || replace(gen_random_uuid()::text, '-', '');
  insert into public.wdrvm_organizations(name, slug, industry, created_by)
  values (v_name, v_slug, coalesce(nullif(trim(p_industry), ''), 'general'), v_user)
  returning id into v_org;

  insert into public.wdrvm_memberships(organization_id, user_id, role, status)
  values (v_org, v_user, 'owner', 'active');

  return v_org;
end;
$$;

revoke all on function public.wdrvm_create_org_with_owner(text,text) from public;
grant execute on function public.wdrvm_create_org_with_owner(text,text) to authenticated;

commit;
