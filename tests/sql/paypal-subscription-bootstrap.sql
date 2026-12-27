-- Disposable PostgreSQL fixture. Run only after pending-payment-bootstrap.sql.
-- Reuses its auth schema, Supabase role stubs, organizations and memberships.

create table private.subscription_plans (
  code text primary key,
  display_name text not null,
  price_kes integer,
  duration_days integer not null,
  active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table private.organization_subscriptions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null unique,
  plan_code text not null,
  status text not null check (status in ('active','expired','cancelled','past_due')),
  current_period_start timestamptz not null,
  current_period_end timestamptz not null,
  updated_at timestamptz not null default now()
);

create table private.subscription_payments (
  id uuid primary key default gen_random_uuid()
);

grant all on table private.subscription_plans,
  private.organization_subscriptions, private.subscription_payments
  to service_role;

insert into auth.users (id, email, invited_at, raw_user_meta_data, raw_app_meta_data)
values ('00000000-0000-0000-0000-000000000031', 'paypal-owner@example.test', now(), '{}', '{}');

insert into public.organizations (id, name, created_by)
values (
  '00000000-0000-0000-0000-000000000030',
  'PayPal Billing Test Workspace',
  '00000000-0000-0000-0000-000000000031'
);

insert into public.organization_members (organization_id, user_id, role)
values (
  '00000000-0000-0000-0000-000000000030',
  '00000000-0000-0000-0000-000000000031',
  'landlord'
);

insert into private.subscription_plans (code, display_name, price_kes, duration_days, active)
values ('founder', 'Founding Landlord', 1500, 30, true);
