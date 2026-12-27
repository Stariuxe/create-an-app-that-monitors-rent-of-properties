-- PayPal recurring billing for PropertyOS platform subscriptions.
-- This is separate from tenant rent payments and M-Pesa rent collection.
-- Apply only after the complete original production migration chain is recovered
-- and replayed in a disposable database. Do not apply directly to Production.

alter table private.organization_subscriptions
  add column if not exists billing_provider text not null default 'mpesa',
  add column if not exists provider_subscription_id text,
  add column if not exists billing_currency text,
  add column if not exists billing_amount numeric(12,2);

alter table private.organization_subscriptions
  drop constraint if exists organization_subscriptions_billing_provider_check;
alter table private.organization_subscriptions
  add constraint organization_subscriptions_billing_provider_check
  check (billing_provider in ('mpesa','paypal','manual'));

create unique index if not exists organization_subscriptions_provider_id_uidx
  on private.organization_subscriptions (provider_subscription_id)
  where provider_subscription_id is not null;

create table if not exists private.paypal_subscription_checkouts (
  custom_id uuid primary key,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  plan_code text not null references private.subscription_plans(code),
  paypal_plan_id text not null,
  expected_amount numeric(12,2) not null check (expected_amount > 0),
  currency_code text not null check (currency_code ~ '^[A-Z]{3}$'),
  paypal_subscription_id text unique,
  status text not null default 'creating'
    check (status in ('creating','approval_pending','approved','active','failed','cancelled','expired','past_due','reconciliation_required')),
  payer_email text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists paypal_subscription_checkouts_org_created_idx
  on private.paypal_subscription_checkouts (organization_id, created_at desc);

create unique index if not exists paypal_one_open_checkout_per_org_uidx
  on private.paypal_subscription_checkouts (organization_id)
  where status in ('creating','approval_pending','approved','reconciliation_required');

create table if not exists private.paypal_webhook_events (
  event_id text primary key,
  event_type text not null,
  resource_id text,
  payload jsonb not null,
  processing_status text not null default 'received'
    check (processing_status in ('received','processed','failed')),
  received_at timestamptz not null default now(),
  processed_at timestamptz
);

alter table private.subscription_plans enable row level security;
alter table private.organization_subscriptions enable row level security;
alter table private.subscription_payments enable row level security;
alter table private.paypal_subscription_checkouts enable row level security;
alter table private.paypal_webhook_events enable row level security;
revoke all on table private.paypal_subscription_checkouts, private.paypal_webhook_events
  from public, anon, authenticated;
grant all on table private.paypal_subscription_checkouts, private.paypal_webhook_events
  to service_role;

create or replace function public.create_paypal_subscription_checkout(
  p_custom_id uuid,
  p_organization_id uuid,
  p_user_id uuid,
  p_plan_code text,
  p_paypal_plan_id text,
  p_expected_amount numeric,
  p_currency_code text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_custom_id is null or p_user_id is null or p_organization_id is null
     or p_plan_code is distinct from 'founder'
     or p_paypal_plan_id is null or p_paypal_plan_id !~ '^P-[A-Z0-9-]+$'
     or p_expected_amount is null or p_expected_amount <= 0
     or p_currency_code is null or p_currency_code !~ '^[A-Z]{3}$' then
    raise exception 'Invalid PayPal subscription checkout details' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.organization_members m
    where m.organization_id = p_organization_id
      and m.user_id = p_user_id
      and m.role in ('landlord'::public.app_role, 'property_manager'::public.app_role, 'accountant'::public.app_role)
  ) then
    raise exception 'Workspace billing permission denied' using errcode = '42501';
  end if;
  if exists (
    select 1 from private.organization_subscriptions s
    where s.organization_id = p_organization_id
      and s.status = 'active'
      and s.current_period_end > now()
  ) then
    raise exception 'Workspace already has an active subscription' using errcode = '23505';
  end if;
  if not exists (
    select 1 from private.subscription_plans p
    where p.code = p_plan_code and p.active = true
  ) then
    raise exception 'PropertyOS subscription plan is not active' using errcode = '22023';
  end if;
  insert into private.paypal_subscription_checkouts (
    custom_id, organization_id, user_id, plan_code, paypal_plan_id,
    expected_amount, currency_code, status
  ) values (
    p_custom_id, p_organization_id, p_user_id, p_plan_code, p_paypal_plan_id,
    p_expected_amount, p_currency_code, 'creating'
  );
  return true;
end;
$function$;

create or replace function public.attach_paypal_subscription_checkout(
  p_custom_id uuid,
  p_paypal_subscription_id text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_paypal_subscription_id is null or p_paypal_subscription_id !~ '^I-[A-Z0-9]+$' then
    raise exception 'Invalid PayPal subscription identifier' using errcode = '22023';
  end if;
  update private.paypal_subscription_checkouts
  set paypal_subscription_id = p_paypal_subscription_id,
      status = 'approval_pending',
      updated_at = now()
  where custom_id = p_custom_id and status = 'creating';
  return found;
end;
$function$;

create or replace function public.record_paypal_webhook_event(
  p_event_id text,
  p_event_type text,
  p_resource_id text,
  p_payload jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_event_id is null or char_length(p_event_id) < 5 or char_length(p_event_id) > 200
     or p_event_type is null or char_length(p_event_type) > 120 or p_payload is null then
    raise exception 'Invalid PayPal webhook event' using errcode = '22023';
  end if;
  insert into private.paypal_webhook_events(event_id,event_type,resource_id,payload)
  values (p_event_id,p_event_type,p_resource_id,p_payload)
  on conflict (event_id) do nothing;
  select processing_status into v_status
  from private.paypal_webhook_events where event_id = p_event_id;
  return v_status;
end;
$function$;

create or replace function public.complete_paypal_subscription_payment(
  p_custom_id uuid,
  p_paypal_subscription_id text,
  p_currency_code text,
  p_paid_amount numeric,
  p_period_start timestamptz,
  p_period_end timestamptz,
  p_payer_email text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_checkout private.paypal_subscription_checkouts%rowtype;
  v_plan private.subscription_plans%rowtype;
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  select * into v_checkout
  from private.paypal_subscription_checkouts
  where custom_id = p_custom_id
    and (paypal_subscription_id = p_paypal_subscription_id or paypal_subscription_id is null)
  for update;
  if not found then return 'unmatched'; end if;
  -- Each webhook event is deduplicated by event_id. Reprocessing a failed
  -- delivery is safe, and later successful sale events must extend renewals.
  if v_checkout.status not in ('creating','approval_pending','approved','active','past_due','reconciliation_required') then return 'not_pending'; end if;
  if p_currency_code is distinct from v_checkout.currency_code
     or p_paid_amount is distinct from v_checkout.expected_amount
     or p_period_start is null or p_period_end is null
     or p_period_end <= p_period_start then
    return 'mismatch';
  end if;
  select * into v_plan
  from private.subscription_plans
  where code = v_checkout.plan_code and active = true;
  if not found then return 'plan_inactive'; end if;

  insert into private.organization_subscriptions (
    organization_id, plan_code, status, current_period_start, current_period_end,
    updated_at, billing_provider, provider_subscription_id, billing_currency, billing_amount
  ) values (
    v_checkout.organization_id, v_checkout.plan_code, 'active', p_period_start, p_period_end,
    now(), 'paypal', p_paypal_subscription_id, p_currency_code, p_paid_amount
  )
  on conflict (organization_id) do update
  set plan_code = excluded.plan_code,
      status = 'active',
      current_period_start = excluded.current_period_start,
      current_period_end = excluded.current_period_end,
      updated_at = excluded.updated_at,
      billing_provider = 'paypal',
      provider_subscription_id = excluded.provider_subscription_id,
      billing_currency = excluded.billing_currency,
      billing_amount = excluded.billing_amount;

  update private.paypal_subscription_checkouts
  set paypal_subscription_id = p_paypal_subscription_id,
      status = 'active',
      payer_email = coalesce(p_payer_email, payer_email),
      updated_at = now()
  where custom_id = p_custom_id;
  return 'confirmed';
end;
$function$;

create or replace function public.update_paypal_subscription_status(
  p_paypal_subscription_id text,
  p_status text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_status not in ('cancelled','expired','past_due') then
    raise exception 'Invalid subscription status' using errcode = '22023';
  end if;
  update private.organization_subscriptions
  set status = p_status, updated_at = now()
  where billing_provider = 'paypal'
    and provider_subscription_id = p_paypal_subscription_id;
  update private.paypal_subscription_checkouts
  set status = p_status, updated_at = now()
  where paypal_subscription_id = p_paypal_subscription_id;
  return found;
end;
$function$;

create or replace function public.finish_paypal_webhook_event(
  p_event_id text,
  p_status text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_status not in ('processed','failed') then
    raise exception 'Invalid webhook processing status' using errcode = '22023';
  end if;
  update private.paypal_webhook_events
  set processing_status = p_status,
      processed_at = case when p_status = 'processed' then now() else null end
  where event_id = p_event_id;
  return found;
end;
$function$;

create or replace function public.mark_paypal_subscription_checkout_reconciliation(p_custom_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  update private.paypal_subscription_checkouts
  set status = 'reconciliation_required', updated_at = now()
  where custom_id = p_custom_id and status = 'creating';
  return found;
end;
$function$;

create or replace function public.fail_paypal_subscription_checkout(p_custom_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  update private.paypal_subscription_checkouts
  set status = 'failed', updated_at = now()
  where custom_id = p_custom_id and status = 'creating';
  return found;
end;
$function$;

revoke all on function public.create_paypal_subscription_checkout(uuid,uuid,uuid,text,text,numeric,text) from public, anon, authenticated;
revoke all on function public.attach_paypal_subscription_checkout(uuid,text) from public, anon, authenticated;
revoke all on function public.record_paypal_webhook_event(text,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.complete_paypal_subscription_payment(uuid,text,text,numeric,timestamptz,timestamptz,text) from public, anon, authenticated;
revoke all on function public.update_paypal_subscription_status(text,text) from public, anon, authenticated;
revoke all on function public.finish_paypal_webhook_event(text,text) from public, anon, authenticated;
revoke all on function public.fail_paypal_subscription_checkout(uuid) from public, anon, authenticated;
revoke all on function public.mark_paypal_subscription_checkout_reconciliation(uuid) from public, anon, authenticated;

grant execute on function public.create_paypal_subscription_checkout(uuid,uuid,uuid,text,text,numeric,text) to service_role;
grant execute on function public.attach_paypal_subscription_checkout(uuid,text) to service_role;
grant execute on function public.record_paypal_webhook_event(text,text,text,jsonb) to service_role;
grant execute on function public.complete_paypal_subscription_payment(uuid,text,text,numeric,timestamptz,timestamptz,text) to service_role;
grant execute on function public.update_paypal_subscription_status(text,text) to service_role;
grant execute on function public.finish_paypal_webhook_event(text,text) to service_role;
grant execute on function public.fail_paypal_subscription_checkout(uuid) to service_role;
grant execute on function public.mark_paypal_subscription_checkout_reconciliation(uuid) to service_role;
