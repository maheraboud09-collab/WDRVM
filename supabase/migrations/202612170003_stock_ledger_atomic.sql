begin;
create table if not exists public.wdrvm_stock_movements(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null references public.wdrvm_organizations(id) on delete cascade,
 material_id uuid not null references public.materials(id) on delete restrict,
 movement_type text not null check(movement_type in ('receipt','issue','adjustment')),
 quantity_delta numeric(18,3) not null check(quantity_delta<>0),
 balance_after numeric(18,3) not null check(balance_after>=0),
 reference_text text,
 notes text,
 created_by uuid not null default auth.uid(),
 created_at timestamptz not null default now()
);
create index if not exists wdrvm_stock_movements_org_date_idx on public.wdrvm_stock_movements(organization_id,created_at desc);
create index if not exists wdrvm_stock_movements_material_date_idx on public.wdrvm_stock_movements(material_id,created_at desc);
alter table public.wdrvm_stock_movements enable row level security;
drop policy if exists stock_movements_member_read on public.wdrvm_stock_movements;
create policy stock_movements_member_read on public.wdrvm_stock_movements for select to authenticated using(public.wdrvm_is_member(organization_id));
create or replace function public.wdrvm_stock_move(p_org uuid,p_material uuid,p_type text,p_delta numeric,p_reference text default null,p_notes text default null)
returns table(movement_id uuid,new_balance numeric)
language plpgsql security definer set search_path=pg_catalog,public,auth
as $$
declare v_balance numeric(18,3); v_id uuid;
begin
 if auth.uid() is null then raise exception 'authentication_required'; end if;
 if p_type not in ('receipt','issue','adjustment') then raise exception 'invalid_movement_type'; end if;
 if p_delta is null or p_delta=0 then raise exception 'quantity_delta_must_be_nonzero'; end if;
 if (p_type='receipt' and p_delta<0) or (p_type='issue' and p_delta>0) then raise exception 'movement_sign_mismatch'; end if;
 if not public.wdrvm_materials_write_allowed(p_org,array['owner','admin','manager']) then raise exception 'membership_or_subscription_required'; end if;
 select coalesce(quantity,0) into v_balance from public.materials where id=p_material and organization_id=p_org for update;
 if not found then raise exception 'material_not_found_in_organization'; end if;
 if v_balance+p_delta<0 then raise exception 'insufficient_stock'; end if;
 update public.materials set quantity=v_balance+p_delta where id=p_material and organization_id=p_org;
 insert into public.wdrvm_stock_movements(organization_id,material_id,movement_type,quantity_delta,balance_after,reference_text,notes,created_by)
 values(p_org,p_material,p_type,p_delta,v_balance+p_delta,left(p_reference,160),left(p_notes,1000),auth.uid())
 returning id into v_id;
 return query select v_id,v_balance+p_delta;
end;
$$;
revoke all on function public.wdrvm_stock_move(uuid,uuid,text,numeric,text,text) from public,anon;
grant execute on function public.wdrvm_stock_move(uuid,uuid,text,numeric,text,text) to authenticated;
commit;