#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL must point to a disposable PostgreSQL database}"

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/pending-payment-bootstrap.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261212103000_enforce_atomic_pending_payment_balance.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/pending-payment-assertions.sql

# The hardening migration intentionally revokes direct client payment writes
# in the product. Re-enable only the minimum tenant claim policy in this
# disposable test database so the trigger itself can be exercised as
# authenticated; this policy is never applied to hosted Supabase.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 <<'SQL'
grant insert on public.payments to authenticated;
create policy "Disposable test tenant pending claims"
on public.payments for insert to authenticated
with check (
  status = 'pending'
  and recorded_by is null
  and paid_at is null
  and exists (
    select 1
    from public.tenants t
    join public.leases l
      on l.tenant_id = t.id and l.organization_id = t.organization_id
    join public.rent_charges rc
      on rc.lease_id = l.id and rc.organization_id = l.organization_id
    where t.id = payments.tenant_id
      and t.organization_id = payments.organization_id
      and t.auth_user_id = (select auth.uid())
      and rc.id = payments.rent_charge_id
  )
);
SQL

# Two separate authenticated tenant sessions race to claim 600 against the
# same 1,000 balance. The row lock must serialize them so exactly one commits.
claim_sql() {
  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c "
    SET ROLE authenticated;
    SET request.jwt.claims = '{\"role\":\"authenticated\",\"sub\":\"00000000-0000-0000-0000-000000000003\"}';
    SET request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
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
claim_sql >/tmp/propertyos-claim-a.log 2>&1 &
pid_a=$!
sleep 0.15
claim_sql >/tmp/propertyos-claim-b.log 2>&1 &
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

echo "Concurrent payment claims passed: one 600 claim accepted, the other rejected."
