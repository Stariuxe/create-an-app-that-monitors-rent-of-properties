
create or replace function private.is_org_staff(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.organization_members m
    where m.organization_id = target_org
      and m.user_id = (select auth.uid())
      and m.role in (
        'landlord'::public.app_role,
        'property_manager'::public.app_role,
        'accountant'::public.app_role,
        'caretaker'::public.app_role,
        'platform_admin'::public.app_role
      )
  );
$$;
revoke all on function private.is_org_staff(uuid) from public, anon;
grant execute on function private.is_org_staff(uuid) to authenticated;

create table public.properties (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  property_type text not null default 'residential' check (property_type in ('residential','commercial','mixed_use','other')),
  address text,
  county text,
  town text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id)
);
create table public.units (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  property_id uuid not null,
  unit_number text not null,
  bedrooms smallint check (bedrooms is null or bedrooms >= 0),
  bathrooms numeric(3,1) check (bathrooms is null or bathrooms >= 0),
  monthly_rent numeric(12,2) not null check (monthly_rent >= 0),
  currency char(3) not null default 'KES' check (currency = 'KES'),
  status text not null default 'vacant' check (status in ('vacant','occupied','maintenance','inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  unique (property_id, unit_number),
  foreign key (property_id, organization_id) references public.properties(id, organization_id) on delete cascade
);
create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  auth_user_id uuid references auth.users(id) on delete set null,
  full_name text not null,
  email text,
  phone text,
  national_id_last4 text,
  emergency_contact_name text,
  emergency_contact_phone text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id)
);
create table public.leases (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  unit_id uuid not null,
  tenant_id uuid not null,
  start_date date not null,
  end_date date,
  monthly_rent numeric(12,2) not null check (monthly_rent >= 0),
  deposit_amount numeric(12,2) not null default 0 check (deposit_amount >= 0),
  rent_due_day smallint not null default 1 check (rent_due_day between 1 and 28),
  status text not null default 'active' check (status in ('draft','active','ended','terminated')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  foreign key (unit_id, organization_id) references public.units(id, organization_id),
  foreign key (tenant_id, organization_id) references public.tenants(id, organization_id),
  check (end_date is null or end_date >= start_date)
);
create table public.rent_charges (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  lease_id uuid not null,
  billing_period date not null,
  due_date date not null,
  amount numeric(12,2) not null check (amount > 0),
  amount_paid numeric(12,2) not null default 0 check (amount_paid >= 0),
  status text not null default 'unpaid' check (status in ('unpaid','partially_paid','paid','waived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  unique (lease_id, billing_period),
  foreign key (lease_id, organization_id) references public.leases(id, organization_id),
  check (amount_paid <= amount)
);
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  rent_charge_id uuid not null,
  tenant_id uuid not null,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null default 'KES' check (currency = 'KES'),
  method text not null check (method in ('mpesa','bank','cash','card','other')),
  status text not null default 'pending' check (status in ('pending','confirmed','failed','reversed')),
  provider_reference text,
  provider_checkout_id text,
  paid_at timestamptz,
  recorded_by uuid references auth.users(id) on delete set null,
  notes text,
  created_at timestamptz not null default now(),
  foreign key (rent_charge_id, organization_id) references public.rent_charges(id, organization_id),
  foreign key (tenant_id, organization_id) references public.tenants(id, organization_id)
);
create unique index payments_provider_reference_unique on public.payments(method, provider_reference) where provider_reference is not null;
create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  rent_charge_id uuid not null,
  tenant_id uuid not null,
  channel text not null default 'sms' check (channel in ('sms','email','whatsapp','in_app')),
  scheduled_for timestamptz not null,
  sent_at timestamptz,
  status text not null default 'scheduled' check (status in ('scheduled','sent','failed','cancelled')),
  message text,
  created_at timestamptz not null default now(),
  foreign key (rent_charge_id, organization_id) references public.rent_charges(id, organization_id),
  foreign key (tenant_id, organization_id) references public.tenants(id, organization_id)
);
create table public.maintenance_requests (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  property_id uuid not null,
  unit_id uuid,
  tenant_id uuid,
  title text not null,
  description text,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  status text not null default 'open' check (status in ('open','in_progress','on_hold','completed','cancelled')),
  reported_at timestamptz not null default now(),
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (property_id, organization_id) references public.properties(id, organization_id),
  foreign key (unit_id, organization_id) references public.units(id, organization_id),
  foreign key (tenant_id, organization_id) references public.tenants(id, organization_id)
);

create index properties_org_idx on public.properties(organization_id);
create index units_org_property_idx on public.units(organization_id, property_id);
create index tenants_org_idx on public.tenants(organization_id);
create index tenants_auth_user_idx on public.tenants(auth_user_id) where auth_user_id is not null;
create index leases_org_status_idx on public.leases(organization_id, status);
create index leases_tenant_idx on public.leases(tenant_id);
create index rent_charges_org_due_idx on public.rent_charges(organization_id, due_date, status);
create index rent_charges_lease_idx on public.rent_charges(lease_id);
create index payments_org_created_idx on public.payments(organization_id, created_at desc);
create index payments_charge_idx on public.payments(rent_charge_id);
create index reminders_org_schedule_idx on public.reminders(organization_id, scheduled_for, status);
create index maintenance_org_status_idx on public.maintenance_requests(organization_id, status);

alter table public.properties enable row level security;
alter table public.units enable row level security;
alter table public.tenants enable row level security;
alter table public.leases enable row level security;
alter table public.rent_charges enable row level security;
alter table public.payments enable row level security;
alter table public.reminders enable row level security;
alter table public.maintenance_requests enable row level security;

create policy "Staff manage properties" on public.properties for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Staff manage units" on public.units for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Staff manage tenants" on public.tenants for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own tenant record" on public.tenants for select to authenticated
using (auth_user_id = (select auth.uid()));
create policy "Staff manage leases" on public.leases for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own leases" on public.leases for select to authenticated
using (exists (select 1 from public.tenants t where t.id = tenant_id and t.organization_id = organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage rent charges" on public.rent_charges for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own rent charges" on public.rent_charges for select to authenticated
using (exists (select 1 from public.leases l join public.tenants t on t.id = l.tenant_id and t.organization_id = l.organization_id where l.id = lease_id and l.organization_id = rent_charges.organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage payments" on public.payments for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own payments" on public.payments for select to authenticated
using (exists (select 1 from public.tenants t where t.id = tenant_id and t.organization_id = payments.organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage reminders" on public.reminders for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own reminders" on public.reminders for select to authenticated
using (exists (select 1 from public.tenants t where t.id = tenant_id and t.organization_id = reminders.organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage maintenance" on public.maintenance_requests for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their maintenance requests" on public.maintenance_requests for select to authenticated
using (exists (select 1 from public.tenants t where t.id = tenant_id and t.organization_id = maintenance_requests.organization_id and t.auth_user_id = (select auth.uid())));

grant select, insert, update, delete on public.properties, public.units, public.tenants, public.leases, public.rent_charges, public.payments, public.reminders, public.maintenance_requests to authenticated;
