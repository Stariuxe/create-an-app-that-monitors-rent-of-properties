-- Subscription billing is deliberately separate from tenant rent payments.
-- Plans are not seeded: prices must be approved and configured before checkout can run.

create table if not exists private.subscription_plans (
  code text primary key check (code ~ '^[a-z0-9_-]{2,40}$'),
  display_name text not null check (char_length(btrim(display_name)) between 2 and 80),
  price_kes integer check (price_kes is null or price_kes between 1 and 250000),
  duration_days integer not null check (duration_days between 1 and 3660),
  active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists private.organization_subscriptions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null unique references public.organizations(id) on delete cascade,
  plan_code text not null references private.subscription_plans(code),
  status text not null check (status in ('active','expired','cancelled','past_due')),
  current_period_start timestamptz not null,
  current_period_end timestamptz not null,
  updated_at timestamptz not null default now(),
  check (current_period_end > current_period_start)
);

create table if not exists private.subscription_payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  plan_code text not null references private.subscription_plans(code),
  amount_kes integer not null check (amount_kes between 1 and 250000),
  currency text not null default 'KES' check (currency = 'KES'),
  status text not null default 'pending'
    check (status in ('pending','succeeded','failed','review','reconciliation_required')),
  phone_number text not null check (phone_number ~ '^254[17][0-9]{8}$'),
  account_reference text not null unique check (account_reference ~ '^POS[A-Z0-9]{9}$'),
  merchant_shortcode text not null,
  merchant_request_id text,
  checkout_request_id text unique,
  receipt_number text unique,
  result_code integer,
  callback_payload jsonb,
  expires_at timestamptz not null default (now() + interval '30 minutes'),
  created_at timestamptz not null default now(),
  confirmed_at timestamptz
);

create index if not exists subscription_payments_org_created_idx
  on private.subscription_payments (organization_id, created_at desc);
create index if not exists subscription_payments_pending_idx
  on private.subscription_payments (expires_at)
  where status in ('pending','reconciliation_required');
create unique index if not exists subscription_one_unresolved_payment_per_org
  on private.subscription_payments (organization_id)
  where status in ('pending','reconciliation_required');

revoke all on table private.subscription_plans,
  private.organization_subscriptions, private.subscription_payments
  from public, anon, authenticated;
grant all on table private.subscription_plans,
  private.organization_subscriptions, private.subscription_payments
  to service_role;

create or replace function public.create_subscription_payment(
  p_organization_id uuid,
  p_plan_code text,
  p_phone_number text,
  p_merchant_shortcode text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_plan private.subscription_plans%rowtype;
  v_payment private.subscription_payments%rowtype;
  v_phone text;
  v_reference text;
  v_shortcode text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not private.is_org_staff(p_organization_id) then
    raise exception 'Workspace access denied' using errcode = '42501';
  end if;
  v_phone := regexp_replace(coalesce(p_phone_number, ''), '[^0-9]', '', 'g');
  if left(v_phone, 1) = '0' then
    v_phone := '254' || substr(v_phone, 2);
  elsif left(v_phone, 1) in ('7','1') then
    v_phone := '254' || v_phone;
  end if;
  if v_phone !~ '^254[17][0-9]{8}$' then
    raise exception 'Valid Kenyan M-Pesa phone required' using errcode = '22023';
  end if;

  select * into v_plan from private.subscription_plans
  where code = p_plan_code and active = true and price_kes is not null;
  if not found then
    raise exception 'Selected subscription plan is not configured for checkout' using errcode = '22023';
  end if;

  if exists (
    select 1 from private.subscription_payments
    where organization_id = p_organization_id
      and status in ('pending','reconciliation_required')
  ) then
    raise exception 'A subscription payment is already pending reconciliation' using errcode = '23505';
  end if;

  v_shortcode := nullif(btrim(p_merchant_shortcode), '');
  if v_shortcode is null or v_shortcode !~ '^[0-9]{5,7}

  v_reference := 'POS' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 9));
  insert into private.subscription_payments (
    organization_id, user_id, plan_code, amount_kes, phone_number,
    account_reference, merchant_shortcode
  ) values (
    p_organization_id, v_user_id, v_plan.code, v_plan.price_kes, v_phone,
    v_reference, v_shortcode
  ) returning * into v_payment;

  return jsonb_build_object(
    'payment_id', v_payment.id,
    'amount_kes', v_payment.amount_kes,
    'phone_number', v_payment.phone_number,
    'account_reference', v_payment.account_reference,
    'plan_code', v_payment.plan_code
  );
end;
$function$;

revoke all on function public.create_subscription_payment(uuid,text,text,text) from public, anon;
grant execute on function public.create_subscription_payment(uuid,text,text) to authenticated;

create or replace function public.attach_subscription_stk_request(
  p_payment_id uuid,
  p_merchant_request_id text,
  p_checkout_request_id text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_merchant_request_id is null or p_checkout_request_id is null then
    raise exception 'Provider request identifiers required' using errcode = '22023';
  end if;
  update private.subscription_payments
  set merchant_request_id = p_merchant_request_id,
      checkout_request_id = p_checkout_request_id
  where id = p_payment_id and status = 'pending'
    and checkout_request_id is null;
  return found;
end;
$function$;

revoke all on function public.attach_subscription_stk_request(uuid,text,text) from public, anon, authenticated;
grant execute on function public.attach_subscription_stk_request(uuid,text,text) to service_role;

create or replace function public.complete_subscription_payment(
  p_checkout_request_id text,
  p_receipt_number text,
  p_paid_amount integer,
  p_paid_phone text,
  p_merchant_shortcode text,
  p_callback_payload jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_payment private.subscription_payments%rowtype;
  v_plan private.subscription_plans%rowtype;
  v_now timestamptz := now();
  v_start timestamptz;
  v_end timestamptz;
  v_phone text;
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  select * into v_payment from private.subscription_payments
  where checkout_request_id = p_checkout_request_id
  for update;
  if not found then return 'unmatched'; end if;
  if v_payment.status = 'succeeded' then return 'duplicate'; end if;
  if v_payment.status <> 'pending' then return 'not_pending'; end if;

  v_phone := regexp_replace(coalesce(p_paid_phone, ''), '[^0-9]', '', 'g');
  if p_paid_amount is null or p_paid_amount <> v_payment.amount_kes
     or p_receipt_number is null or char_length(btrim(p_receipt_number)) < 6
     or v_phone <> v_payment.phone_number
     or p_merchant_shortcode is distinct from v_payment.merchant_shortcode
     or v_payment.expires_at < v_now then
    update private.subscription_payments
    set status = 'review', callback_payload = p_callback_payload
    where id = v_payment.id;
    return 'review';
  end if;

  select * into v_plan from private.subscription_plans
  where code = v_payment.plan_code and active = true;
  if not found then
    update private.subscription_payments set status = 'review' where id = v_payment.id;
    return 'review';
  end if;

  select greatest(current_period_end, v_now) into v_start
  from private.organization_subscriptions
  where organization_id = v_payment.organization_id and status = 'active'
  for update;
  if v_start is null then v_start := v_now; end if;
  v_end := v_start + make_interval(days => v_plan.duration_days);

  insert into private.organization_subscriptions (
    organization_id, plan_code, status, current_period_start, current_period_end, updated_at
  ) values (
    v_payment.organization_id, v_payment.plan_code, 'active', v_start, v_end, v_now
  )
  on conflict (organization_id) do update
  set plan_code = excluded.plan_code,
      status = 'active',
      current_period_start = excluded.current_period_start,
      current_period_end = excluded.current_period_end,
      updated_at = excluded.updated_at;

  update private.subscription_payments
  set status = 'succeeded',
      receipt_number = p_receipt_number,
      result_code = 0,
      callback_payload = p_callback_payload,
      confirmed_at = v_now
  where id = v_payment.id;

  return 'confirmed';
end;
$function$;

revoke all on function public.complete_subscription_payment(text,text,integer,text,text,jsonb) from public, anon, authenticated;
grant execute on function public.complete_subscription_payment(text,text,integer,text,jsonb) to service_role;

create or replace function public.fail_subscription_payment(
  p_checkout_request_id text,
  p_result_code integer,
  p_callback_payload jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare v_payment private.subscription_payments%rowtype;
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  select * into v_payment from private.subscription_payments
  where checkout_request_id = p_checkout_request_id for update;
  if not found then return 'unmatched'; end if;
  if v_payment.status <> 'pending' then return 'duplicate'; end if;
  update private.subscription_payments
  set status = 'failed', result_code = p_result_code,
      callback_payload = p_callback_payload
  where id = v_payment.id;
  return 'failed';
end;
$function$;

revoke all on function public.fail_subscription_payment(text,integer,jsonb) from public, anon, authenticated;
grant execute on function public.fail_subscription_payment(text,integer,jsonb) to service_role;
 then
    raise exception 'M-Pesa merchant shortcode is not configured' using errcode = '55000';
  end if;

  v_reference := 'POS' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 9));
  insert into private.subscription_payments (
    organization_id, user_id, plan_code, amount_kes, phone_number,
    account_reference, merchant_shortcode
  ) values (
    p_organization_id, v_user_id, v_plan.code, v_plan.price_kes, v_phone,
    v_reference, v_shortcode
  ) returning * into v_payment;

  return jsonb_build_object(
    'payment_id', v_payment.id,
    'amount_kes', v_payment.amount_kes,
    'phone_number', v_payment.phone_number,
    'account_reference', v_payment.account_reference,
    'plan_code', v_payment.plan_code
  );
end;
$function$;

revoke all on function public.create_subscription_payment(uuid,text,text) from public, anon;
grant execute on function public.create_subscription_payment(uuid,text,text) to authenticated;

create or replace function public.attach_subscription_stk_request(
  p_payment_id uuid,
  p_merchant_request_id text,
  p_checkout_request_id text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_merchant_request_id is null or p_checkout_request_id is null then
    raise exception 'Provider request identifiers required' using errcode = '22023';
  end if;
  update private.subscription_payments
  set merchant_request_id = p_merchant_request_id,
      checkout_request_id = p_checkout_request_id
  where id = p_payment_id and status = 'pending'
    and checkout_request_id is null;
  return found;
end;
$function$;

revoke all on function public.attach_subscription_stk_request(uuid,text,text) from public, anon, authenticated;
grant execute on function public.attach_subscription_stk_request(uuid,text,text) to service_role;

create or replace function public.complete_subscription_payment(
  p_checkout_request_id text,
  p_receipt_number text,
  p_paid_amount integer,
  p_paid_phone text,
  p_callback_payload jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_payment private.subscription_payments%rowtype;
  v_plan private.subscription_plans%rowtype;
  v_now timestamptz := now();
  v_start timestamptz;
  v_end timestamptz;
  v_phone text;
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  select * into v_payment from private.subscription_payments
  where checkout_request_id = p_checkout_request_id
  for update;
  if not found then return 'unmatched'; end if;
  if v_payment.status = 'succeeded' then return 'duplicate'; end if;
  if v_payment.status <> 'pending' then return 'not_pending'; end if;

  v_phone := regexp_replace(coalesce(p_paid_phone, ''), '[^0-9]', '', 'g');
  if p_paid_amount is null or p_paid_amount <> v_payment.amount_kes
     or p_receipt_number is null or char_length(btrim(p_receipt_number)) < 6
     or v_phone <> v_payment.phone_number
     or v_payment.expires_at < v_now then
    update private.subscription_payments
    set status = 'review', callback_payload = p_callback_payload
    where id = v_payment.id;
    return 'review';
  end if;

  select * into v_plan from private.subscription_plans
  where code = v_payment.plan_code and active = true;
  if not found then
    update private.subscription_payments set status = 'review' where id = v_payment.id;
    return 'review';
  end if;

  select greatest(current_period_end, v_now) into v_start
  from private.organization_subscriptions
  where organization_id = v_payment.organization_id and status = 'active'
  for update;
  if v_start is null then v_start := v_now; end if;
  v_end := v_start + make_interval(days => v_plan.duration_days);

  insert into private.organization_subscriptions (
    organization_id, plan_code, status, current_period_start, current_period_end, updated_at
  ) values (
    v_payment.organization_id, v_payment.plan_code, 'active', v_start, v_end, v_now
  )
  on conflict (organization_id) do update
  set plan_code = excluded.plan_code,
      status = 'active',
      current_period_start = excluded.current_period_start,
      current_period_end = excluded.current_period_end,
      updated_at = excluded.updated_at;

  update private.subscription_payments
  set status = 'succeeded',
      receipt_number = p_receipt_number,
      result_code = 0,
      callback_payload = p_callback_payload,
      confirmed_at = v_now
  where id = v_payment.id;

  return 'confirmed';
end;
$function$;

revoke all on function public.complete_subscription_payment(text,text,integer,text,jsonb) from public, anon, authenticated;
grant execute on function public.complete_subscription_payment(text,text,integer,text,jsonb) to service_role;

create or replace function public.fail_subscription_payment(
  p_checkout_request_id text,
  p_result_code integer,
  p_callback_payload jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare v_payment private.subscription_payments%rowtype;
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  select * into v_payment from private.subscription_payments
  where checkout_request_id = p_checkout_request_id for update;
  if not found then return 'unmatched'; end if;
  if v_payment.status <> 'pending' then return 'duplicate'; end if;
  update private.subscription_payments
  set status = 'failed', result_code = p_result_code,
      callback_payload = p_callback_payload
  where id = v_payment.id;
  return 'failed';
end;
$function$;

revoke all on function public.fail_subscription_payment(text,integer,jsonb) from public, anon, authenticated;
grant execute on function public.fail_subscription_payment(text,integer,jsonb) to service_role;

create or replace function public.mark_subscription_payment_reconciliation(
  p_payment_id uuid,
  p_merchant_request_id text default null,
  p_checkout_request_id text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if current_setting('request.jwt.claim.role', true) <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  update private.subscription_payments
  set status = 'reconciliation_required',
      merchant_request_id = coalesce(p_merchant_request_id, merchant_request_id),
      checkout_request_id = coalesce(p_checkout_request_id, checkout_request_id)
  where id = p_payment_id and status in ('pending','reconciliation_required');
  return found;
end;
$function$;

revoke all on function public.mark_subscription_payment_reconciliation(uuid,text,text) from public, anon, authenticated;
grant execute on function public.mark_subscription_payment_reconciliation(uuid,text,text) to service_role;
