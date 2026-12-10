
drop policy if exists "Tenants view their own leases" on public.leases;
create policy "Tenants view their own leases"
on public.leases for select to authenticated
using (
  exists (
    select 1 from public.tenants t
    where t.id = leases.tenant_id
      and t.organization_id = leases.organization_id
      and t.auth_user_id = (select auth.uid())
  )
);

drop policy if exists "Tenants create their own maintenance requests" on public.maintenance_requests;
create policy "Tenants create their own maintenance requests"
on public.maintenance_requests for insert to authenticated
with check (
  tenant_id is not null
  and status = 'open'
  and exists (
    select 1 from public.tenants t
    join public.leases l
      on l.tenant_id = t.id and l.organization_id = t.organization_id
    where t.id = maintenance_requests.tenant_id
      and t.organization_id = maintenance_requests.organization_id
      and t.auth_user_id = (select auth.uid())
      and l.unit_id = maintenance_requests.unit_id
      and l.status = 'active'
  )
);

drop policy if exists "Tenants create pending payments" on public.payments;
create policy "Tenants create pending payments"
on public.payments for insert to authenticated
with check (
  status = 'pending'
  and recorded_by is null
  and paid_at is null
  and exists (
    select 1 from public.tenants t
    join public.leases l on l.tenant_id = t.id and l.organization_id = t.organization_id
    join public.rent_charges rc on rc.lease_id = l.id and rc.organization_id = l.organization_id
    where t.id = payments.tenant_id
      and t.organization_id = payments.organization_id
      and t.auth_user_id = (select auth.uid())
      and rc.id = payments.rent_charge_id
  )
);

create unique index if not exists payments_provider_reference_unique
on public.payments(provider_reference) where provider_reference is not null;

grant select, insert, update, delete on public.properties, public.units, public.tenants,
  public.leases, public.rent_charges, public.payments, public.maintenance_requests, public.reminders
to authenticated;
