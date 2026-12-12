-- Disposable PostgreSQL fixture for the PropertyOS pending-payment trigger.
-- This file must never be run against the hosted Supabase project.

create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

create schema auth;
create schema private;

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

create table public.organization_members (
  organization_id uuid not null,
  user_id uuid not null,
  role public.app_role not null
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
  amount numeric not null,
  amount_paid numeric not null default 0,
  status text not null
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  rent_charge_id uuid not null,
  tenant_id uuid not null,
  amount numeric,
  method text not null,
  status text not null,
  recorded_by uuid,
  paid_at timestamptz
);

grant usage on schema auth, private to authenticated, service_role;
grant execute on function auth.uid() to authenticated, service_role;
grant execute on function auth.jwt() to authenticated, service_role;
grant select on public.organization_members, public.tenants, public.leases,
  public.rent_charges, public.payments to authenticated, service_role;
grant insert, update on public.payments to authenticated, service_role;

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

-- Simulate a malformed historical row: tenant 1 is attached to tenant 2's
-- charge. The tenant payment-read policy must hide this mismatched row.
insert into public.payments (id, organization_id, rent_charge_id, tenant_id, amount, method, status)
values ('00000000-0000-0000-0000-00000000000d', '00000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-000000000002', 50, 'cash', 'confirmed');

insert into public.organization_members (organization_id, user_id, role) values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'caretaker'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000e', 'landlord'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000f', 'property_manager'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000010', 'accountant'),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', 'platform_admin'),
  ('00000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-000000000011', 'platform_admin');
