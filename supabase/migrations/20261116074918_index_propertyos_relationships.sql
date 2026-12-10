
create index if not exists leases_tenant_org_fk_idx on public.leases(tenant_id, organization_id);
create index if not exists leases_unit_org_fk_idx on public.leases(unit_id, organization_id);
create index if not exists maintenance_property_org_fk_idx on public.maintenance_requests(property_id, organization_id);
create index if not exists maintenance_tenant_org_fk_idx on public.maintenance_requests(tenant_id, organization_id);
create index if not exists maintenance_unit_org_fk_idx on public.maintenance_requests(unit_id, organization_id);
create index if not exists payments_recorded_by_fk_idx on public.payments(recorded_by);
create index if not exists payments_charge_org_fk_idx on public.payments(rent_charge_id, organization_id);
create index if not exists payments_tenant_org_fk_idx on public.payments(tenant_id, organization_id);
create index if not exists reminders_charge_org_fk_idx on public.reminders(rent_charge_id, organization_id);
create index if not exists reminders_tenant_org_fk_idx on public.reminders(tenant_id, organization_id);
create index if not exists rent_charges_lease_org_fk_idx on public.rent_charges(lease_id, organization_id);
create index if not exists units_property_org_fk_idx on public.units(property_id, organization_id);
