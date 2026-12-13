-- WDRVM 2027: synchronize equipment state with active maintenance orders.
-- Apply after 202612130006_assets_maintenance.sql.

create or replace function public.wdrvm_update_maintenance_status(
  p_org uuid, p_order_id uuid, p_status text
)
returns boolean
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_role text;
  v_assignee uuid;
  v_asset_id uuid;
begin
  select m.role into v_role
  from public.wdrvm_memberships m
  where m.organization_id=p_org and m.user_id=auth.uid();

  if v_role is null then raise exception 'غير مصرح'; end if;
  if p_status is null or p_status not in ('open','in_progress','completed','cancelled') then
    raise exception 'حالة أمر الصيانة غير صالحة';
  end if;

  select o.assigned_to,o.asset_id into v_assignee,v_asset_id
  from public.wdrvm_maintenance_orders o
  where o.organization_id=p_org and o.id=p_order_id;
  if not found then raise exception 'أمر الصيانة غير موجود'; end if;

  if v_role not in ('owner','admin','manager') and v_assignee is distinct from auth.uid() then
    raise exception 'يمكنك تحديث أوامر الصيانة المسندة إليك فقط';
  end if;

  update public.wdrvm_maintenance_orders
  set status=p_status,
      completed_at=case when p_status='completed' then now() else null end,
      updated_at=now()
  where organization_id=p_org and id=p_order_id;

  if p_status='in_progress' then
    update public.wdrvm_assets
    set status='under_maintenance',updated_at=now()
    where organization_id=p_org and id=v_asset_id;
  elsif p_status in ('completed','cancelled','open') then
    if exists (
      select 1 from public.wdrvm_maintenance_orders o
      where o.organization_id=p_org and o.asset_id=v_asset_id
        and o.id<>p_order_id and o.status='in_progress'
    ) then
      update public.wdrvm_assets
      set status='under_maintenance',updated_at=now()
      where organization_id=p_org and id=v_asset_id;
    else
      update public.wdrvm_assets
      set status='operational',updated_at=now()
      where organization_id=p_org and id=v_asset_id
        and status='under_maintenance';
    end if;
  end if;
  return true;
end;
$$;

revoke all on function public.wdrvm_update_maintenance_status(uuid,uuid,text) from public;
grant execute on function public.wdrvm_update_maintenance_status(uuid,uuid,text) to authenticated;
