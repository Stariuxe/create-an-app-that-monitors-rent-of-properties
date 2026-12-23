-- Disposable PostgreSQL fixture for the PropertyOS pending-payment trigger.
-- This file must never be run against the hosted Supabase project.

create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

create schema auth;
create schema private;

create table auth.users (
  id uuid primary key,
  email text not null,
  invited_at timestamptz,
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  raw_app_meta_data jsonb not null default '{}'::jsonb
);

create type public.app_role as enum (
  'landlord', 'property_manager', 'accountant', 'caretaker', 'platform_admin', 'tenant'
);

create function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create function auth.jwt()
returns jsonb
language sql
stable
as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
$$;

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null
);
alter table public.organizations enable row level security;
grant select, insert on public.organizations to authenticated, service_role;
create policy "Authenticated users can create their own organization"
on public.organizations for insert to authenticated
with check ((select auth.uid()) = created_by);

create table public.organization_members (
  organization_id uuid not null,
  user_id uuid not null,
  role public.app_role not null,
  created_at timestamptz not null default now()
);
alter table public.organization_members enable row level security;
grant insert, update, delete on public.organization_members to authenticated, service_role;

create function private.is_org_staff(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.organization_members m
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
grant execute on function private.is_org_staff(uuid) to authenticated, service_role;

create function private.is_org_creator(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.organizations o
    where o.id = target_org and o.created_by = (select auth.uid())
  );
$$;

create function private.create_workspace_for_current_user_impl(p_name text)
returns uuid
language sql
security definer
set search_path = ''
as $$
  select null::uuid;
$$;

create function public.create_workspace_for_current_user(p_name text)
returns uuid
language sql
set search_path = ''
as $$
  select private.create_workspace_for_current_user_impl(p_name);
$$;

grant execute on function private.is_org_creator(uuid) to authenticated;
grant execute on function private.create_workspace_for_current_user_impl(text) to authenticated;
grant execute on function public.create_workspace_for_current_user(text) to authenticated;

create policy "Organization creators can add themselves as landlord"
on public.organization_members for insert to authenticated
with check (
  user_id = (select auth.uid())
  and role = 'landlord'::public.app_role
  and private.is_org_creator(organization_id)
);

create table public.tenants (
  id uuid primary key,
  organization_id uuid not null,
  auth_user_id uuid not null
);

create table public.leases (
  id uuid primary key,
  tenant_id uuid not null,
  organization_id uuid not null,
  status text not null
);

create table public.rent_charges (
  id uuid primary key,
  organization_id uuid not null,
  lease_id uuid not null,
  billing_period date not null default date '2026-12-01',
  due_date date not null default date '2026-12-31',
  amount numeric not null,
  amount_paid numeric not null default 0,
  status text not null,
  updated_at timestamptz not null default now()
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  rent_charge_id uuid not null,
  tenant_id uuid not null,
  amount numeric,
  currency text not null default 'KES',
  method text not null,
  status text not null,
  provider_checkout_id text,
  provider_reference text,
  notes text,
  recorded_by uuid,
  paid_at timestamptz
);
alter table public.payments enable row level security;
create policy "Staff manage payments"
on public.payments for all to authenticated
using (private.is_org_staff(organization_id))
with check (private.is_org_staff(organization_id));

create policy "Tenants create pending payments"
on public.payments for insert to authenticated
with check (
  status = 'pending' and recorded_by is null and paid_at is null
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

create policy "Tenants view their own payments"
on public.payments for select to authenticated
using (exists (
  select 1 from public.tenants t
  where t.id = payments.tenant_id
    and t.organization_id = payments.organization_id
    and t.auth_user_id = (select auth.uid())
));

grant usage on schema auth, private to authenticated, service_role;
grant execute on function auth.uid() to authenticated, service_role;
grant execute on function auth.jwt() to authenticated, service_role;
grant select on public.organization_members, public.tenants, public.leases,
  public.rent_charges, public.payments to authenticated, service_role;
grant insert, update on public.payments to authenticated, service_role;


-- Mirror the application-owned organization tables and their production RLS
-- shape so cross-workspace regressions are exercised in the disposable DB.
create table public.properties (
  id uuid primary key, organization_id uuid not null, name text not null
);
create table public.units (
  id uuid primary key, organization_id uuid not null, property_id uuid not null, unit_number text not null
);
create table public.reminders (
  id uuid primary key, organization_id uuid not null, rent_charge_id uuid not null, tenant_id uuid not null, status text not null
);
create table public.maintenance_requests (
  id uuid primary key, organization_id uuid not null, property_id uuid not null, unit_id uuid, tenant_id uuid, title text not null, status text not null
);
create table public.property_wellbeing_reports (
  id uuid primary key, organization_id uuid not null, property_id uuid not null, title text not null, created_by uuid not null
);

alter table public.properties enable row level security;
alter table public.units enable row level security;
alter table public.tenants enable row level security;
alter table public.leases enable row level security;
alter table public.rent_charges enable row level security;
alter table public.reminders enable row level security;
alter table public.maintenance_requests enable row level security;
alter table public.property_wellbeing_reports enable row level security;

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
using (exists (select 1 from public.tenants t where t.id = leases.tenant_id and t.organization_id = leases.organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage rent charges" on public.rent_charges for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Tenants view their own rent charges" on public.rent_charges for select to authenticated
using (exists (select 1 from public.leases l join public.tenants t on t.id = l.tenant_id and t.organization_id = l.organization_id where l.id = rent_charges.lease_id and l.organization_id = rent_charges.organization_id and t.auth_user_id = (select auth.uid())));
create policy "Staff manage reminders" on public.reminders for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Staff manage maintenance" on public.maintenance_requests for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));
create policy "Staff manage wellbeing reports" on public.property_wellbeing_reports for all to authenticated
using (private.is_org_staff(organization_id)) with check (private.is_org_staff(organization_id));

grant select, insert, update, delete on public.properties, public.units, public.tenants,
  public.leases, public.rent_charges, public.reminders, public.maintenance_requests,
  public.property_wellbeing_reports to authenticated;

insert into public.properties (id, organization_id, name) values
 ('00000000-0000-0000-0000-000000000031','00000000-0000-0000-0000-000000000001','Landlord A property'),
 ('00000000-0000-0000-0000-000000000032','00000000-0000-0000-0000-000000000099','Landlord B property');
insert into public.units (id, organization_id, property_id, unit_number) values
 ('00000000-0000-0000-0000-000000000033','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000031','A-1'),
 ('00000000-0000-0000-0000-000000000034','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000032','B-1');
insert into public.tenants (id, organization_id, auth_user_id) values
 ('00000000-0000-0000-0000-000000000035','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000036','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000020');
insert into public.leases (id, tenant_id, organization_id, status) values
 ('00000000-0000-0000-0000-000000000037','00000000-0000-0000-0000-000000000035','00000000-0000-0000-0000-000000000001','active'),
 ('00000000-0000-0000-0000-000000000038','00000000-0000-0000-0000-000000000036','00000000-0000-0000-0000-000000000099','active');
insert into public.rent_charges (id, organization_id, lease_id, amount, amount_paid, status) values
 ('00000000-0000-0000-0000-000000000039','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000037',500,0,'unpaid'),
 ('00000000-0000-0000-0000-000000000040','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000038',500,0,'unpaid');
insert into public.reminders (id, organization_id, rent_charge_id, tenant_id, status) values
 ('00000000-0000-0000-0000-000000000041','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000039','00000000-0000-0000-0000-000000000035','scheduled'),
 ('00000000-0000-0000-0000-000000000042','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000040','00000000-0000-0000-0000-000000000036','scheduled');
insert into public.maintenance_requests (id, organization_id, property_id, unit_id, tenant_id, title, status) values
 ('00000000-0000-0000-0000-000000000043','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000031',null,'00000000-0000-0000-0000-000000000035','A maintenance','open'),
 ('00000000-0000-0000-0000-000000000044','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000032',null,'00000000-0000-0000-0000-000000000036','B maintenance','open');
insert into public.property_wellbeing_reports (id, organization_id, property_id, title, created_by) values
 ('00000000-0000-0000-0000-000000000045','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000031','A report','00000000-0000-0000-0000-00000000000e'),
 ('00000000-0000-0000-0000-000000000046','00000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000032','B report','00000000-0000-0000-0000-000000000020');

insert into public.tenants (id, organization_id, auth_user_id) values
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000008');

insert into public.leases (id, tenant_id, organization_id, status) values
  ('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000001', 'active'),
  ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-000000000001', 'active');

insert into public.rent_charges (id, organization_id, lease_id, amount, amount_paid, status) values
  ('00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 1000, 0, 'unpaid'),
  ('00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 1000, 0, 'unpaid'),
  ('00000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 1000, 0, 'unpaid'),
  ('00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 1000, 0, 'unpaid');

-- Existing malformed historical rent charge: migration must preserve it so
-- the related pending payment can still be reconciled and settled.
insert into public.rent_charges (
  id, organization_id, lease_id, billing_period, due_date, amount, amount_paid, status
) values (
  '00000000-0000-0000-0000-00000000001a',
  '00000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000004',
  date '2537-02-01', date '4363-05-31', 1000, 0, 'unpaid'
);

-- Simulate a malformed historical row: tenant 1 is attached to tenant 2's
-- charge. The tenant payment-read policy must hide this mismatched row.
insert into public.payments (id, organization_id, rent_charge_id, tenant_id, amount, method, status)
values ('00000000-0000-0000-0000-00000000000d', '00000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-000000000002', 50, 'cash', 'confirmed');

-- A payment in a different landlord's organization must never be visible to
-- the first landlord, even when both users know the payment UUID.
insert into public.payments (id, organization_id, rent_charge_id, tenant_id, amount, method, status)
values ('00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000099',
        '00000000-0000-0000-0000-000000000022', '00000000-0000-0000-0000-000000000023', 125, 'cash', 'confirmed');

insert into public.organization_members (organization_id, user_id, role) values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'caretaker'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000e', 'landlord'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000f', 'property_manager'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000010', 'accountant'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', 'platform_admin');
  
-- A second, independent landlord workspace for cross-organization RLS tests.
insert into public.organization_members (organization_id, user_id, role) values
  ('00000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-000000000020', 'landlord');
