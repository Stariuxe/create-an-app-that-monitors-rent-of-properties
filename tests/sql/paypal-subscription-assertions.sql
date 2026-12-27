set role service_role;
set request.jwt.claims = '{"role":"service_role"}';
set request.jwt.claim.sub = '';

do $$
begin
  if public.create_paypal_subscription_checkout(
    '00000000-0000-0000-0000-000000000040',
    '00000000-0000-0000-0000-000000000030',
    '00000000-0000-0000-0000-000000000031',
    'founder',
    'P-TEST123',
    12.00,
    'USD'
  ) is not true then
    raise exception 'PayPal checkout record was not created';
  end if;

  if public.attach_paypal_subscription_checkout(
    '00000000-0000-0000-0000-000000000040',
    'I-TEST123'
  ) is not true then
    raise exception 'PayPal subscription ID was not attached';
  end if;

  if public.record_paypal_webhook_event(
    'PAYPAL-EVENT-001',
    'PAYMENT.SALE.COMPLETED',
    'I-TEST123',
    '{"id":"PAYPAL-EVENT-001","event_type":"PAYMENT.SALE.COMPLETED"}'::jsonb
  ) <> 'received' then
    raise exception 'First PayPal webhook event was not recorded as received';
  end if;

  if public.complete_paypal_subscription_payment(
    '00000000-0000-0000-0000-000000000040',
    'I-TEST123',
    'USD',
    12.00,
    '2026-12-27T00:00:00Z',
    '2027-01-27T00:00:00Z',
    'paypal-owner@example.test'
  ) <> 'confirmed' then
    raise exception 'Verified PayPal payment did not activate the subscription';
  end if;

  if public.finish_paypal_webhook_event('PAYPAL-EVENT-001','processed') is not true then
    raise exception 'PayPal webhook event was not marked processed';
  end if;

  if public.record_paypal_webhook_event(
    'PAYPAL-EVENT-001',
    'PAYMENT.SALE.COMPLETED',
    'I-TEST123',
    '{"id":"PAYPAL-EVENT-001","event_type":"PAYMENT.SALE.COMPLETED"}'::jsonb
  ) <> 'processed' then
    raise exception 'Duplicate PayPal webhook event was not idempotent';
  end if;

  if public.record_paypal_webhook_event(
    'PAYPAL-EVENT-002',
    'PAYMENT.SALE.COMPLETED',
    'I-TEST123',
    '{"id":"PAYPAL-EVENT-002","event_type":"PAYMENT.SALE.COMPLETED"}'::jsonb
  ) <> 'received' then
    raise exception 'Renewal webhook event was not recorded';
  end if;

  if public.complete_paypal_subscription_payment(
    '00000000-0000-0000-0000-000000000040',
    'I-TEST123',
    'USD',
    12.00,
    '2027-01-27T00:00:00Z',
    '2027-02-27T00:00:00Z',
    'paypal-owner@example.test'
  ) <> 'confirmed' then
    raise exception 'Recurring PayPal renewal did not extend the subscription';
  end if;

  if public.complete_paypal_subscription_payment(
    '00000000-0000-0000-0000-000000000040',
    'I-TEST123',
    'USD',
    99.00,
    '2027-02-27T00:00:00Z',
    '2027-03-27T00:00:00Z',
    'paypal-owner@example.test'
  ) <> 'mismatch' then
    raise exception 'Mismatched PayPal payment amount was not rejected';
  end if;

  if public.update_paypal_subscription_status('I-TEST123','past_due') is not true then
    raise exception 'PayPal failed-payment status was not recorded';
  end if;

  if not exists (
    select 1 from private.organization_subscriptions
    where organization_id = '00000000-0000-0000-0000-000000000030'
      and billing_provider = 'paypal'
      and provider_subscription_id = 'I-TEST123'
      and billing_currency = 'USD'
      and billing_amount = 12.00
      and current_period_end = '2027-02-27T00:00:00Z'
      and status = 'past_due'
  ) then
    raise exception 'PayPal subscription ledger did not retain the verified plan, payment period and failure status';
  end if;
end $$;

reset role;

do $$
begin
  if not (
    select relrowsecurity
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'private' and c.relname = 'subscription_plans'
  ) then
    raise exception 'Private subscription_plans must have RLS enabled';
  end if;
  if not (
    select relrowsecurity
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'private' and c.relname = 'organization_subscriptions'
  ) then
    raise exception 'Private organization_subscriptions must have RLS enabled';
  end if;
  if has_table_privilege('authenticated','private.paypal_subscription_checkouts','SELECT')
     or has_table_privilege('authenticated','private.paypal_webhook_events','SELECT') then
    raise exception 'Authenticated users must not read private PayPal billing ledgers';
  end if;
end $$;

select 'PayPal subscription checkout, webhook, renewal, amount and RLS assertions passed' as result;
