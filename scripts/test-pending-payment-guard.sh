#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL must point to a disposable PostgreSQL database}"

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/pending-payment-bootstrap.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261212103000_enforce_atomic_pending_payment_balance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/pending-payment-assertions.sql

# Two separate sessions race to claim 600 against the same 1,000 balance.
# The row lock in the trigger must serialize them so exactly one can commit.
claim_sql() {
  local user_id="$1"
  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c "
    SET ROLE service_role;
    SET request.jwt.claims = '{\"role\":\"service_role\"}';
    SET request.jwt.claim.sub = '';
    BEGIN;
    INSERT INTO public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
    VALUES ('00000000-0000-0000-0000-000000000001',
            '00000000-0000-0000-0000-000000000009',
            '00000000-0000-0000-0000-000000000002',
            600, 'mpesa', 'pending');
    SELECT pg_sleep(1.5);
    COMMIT;
  "
}

set +e
claim_sql "00000000-0000-0000-0000-000000000003" >/tmp/propertyos-claim-a.log 2>&1 &
pid_a=$!
sleep 0.15
claim_sql "00000000-0000-0000-0000-000000000003" >/tmp/propertyos-claim-b.log 2>&1 &
pid_b=$!
wait "$pid_a"; status_a=$?
wait "$pid_b"; status_b=$?
set -e

if [[ "$status_a" -eq "$status_b" ]]; then
  cat /tmp/propertyos-claim-a.log /tmp/propertyos-claim-b.log
  echo "Expected exactly one concurrent claim to succeed."
  exit 1
fi

pending_total="$(psql "$DATABASE_URL" -At -v ON_ERROR_STOP=1 -c "
  SELECT coalesce(sum(amount), 0)
  FROM public.payments
  WHERE rent_charge_id = '00000000-0000-0000-0000-000000000009'
    AND status = 'pending';
")"

if [[ "$pending_total" != "600" ]]; then
  cat /tmp/propertyos-claim-a.log /tmp/propertyos-claim-b.log
  echo "Concurrent claims left an unexpected pending total: $pending_total"
  exit 1
fi


echo "Existing pending-payment and concurrency tests passed."

# Validate PayPal subscription billing in the same disposable PostgreSQL
# container. This never connects to the hosted Supabase project.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/paypal-subscription-bootstrap.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261227232000_add_paypal_platform_subscription_billing.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/paypal-subscription-assertions.sql
