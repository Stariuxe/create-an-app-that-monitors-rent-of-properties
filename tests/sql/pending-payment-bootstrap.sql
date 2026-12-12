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
  raw_user_meta_data jsonb not null default '{}'::jsonb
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
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', 'platform_admin');
