# PropertyOS AI M-Pesa subscription checkout

## Current status

The subscription billing foundation is applied to the connected Supabase Production database. The database contains a private subscription ledger, an active KES 1,500 / 30-day Founding Landlord plan, authenticated catalog/status RPCs, and a separate payment callback path. The customer billing page and checkout form are implemented on this branch.

The latest GitHub Actions TypeScript validation and production build passed for the backend foundation. The customer billing UI and follow-up migration still require a fresh CI run. No live payment has been attempted.

The existing callback route under `app/api/payments/mpesa/callback/[token]/route.ts` remains separate and must not be reused as proof of a subscription payment.

## Merchant and environment requirements

- Keep `MPESA_ENVIRONMENT=sandbox` until the production Till/PayBill and Daraja credentials are verified.
- `MPESA_CONSUMER_KEY`, `MPESA_CONSUMER_SECRET`, `MPESA_SHORTCODE`, `MPESA_PASSKEY`, `MPESA_CALLBACK_URL`, and `MPESA_SUBSCRIPTION_CALLBACK_TOKEN` must be server-only.
- `MPESA_CALLBACK_URL` must be an HTTPS URL ending in `/api/subscriptions/mpesa/callback/<high-entropy-token>`.
- Production remains blocked unless `MPESA_LIVE_PAYMENTS_ENABLED=true`; do not enable it until Safaricom has verified production credentials and settlement details and the owner has explicitly approved live billing.
- Keep Preview and Production credentials isolated. Never put secrets in `NEXT_PUBLIC_*` variables.

## Customer flow

1. Signed-in landlord/property manager opens `/dashboard/billing`.
2. The app loads the active server-owned subscription catalog and current subscription status.
3. Customer enters their M-Pesa number and submits checkout.
4. The server checks membership and the stored plan price, records a pending subscription payment, and requests STK Push.
5. Customer approves the prompt on their phone.
6. The token-protected callback matches the stored CheckoutRequestID and verifies amount, phone, shortcode, receipt, expiry, and plan before activating the subscription.
7. Duplicate callbacks do not double-extend a subscription.

## QR code

A QR must encode the hosted billing URL, not a personal phone number or raw merchant number. The recommended authenticated destination is `https://propertyosai.cc.cd/dashboard/billing`; users who are not signed in will be sent through login first. Do not publish the QR for payment collection until the live merchant account and live callback have been verified. Scanning a QR alone never grants an upgrade.

## Operational safeguards and remaining tests

- STK Push acceptance is not proof of payment.
- Browser redirects or screenshots are not proof of payment.
- Timeouts are held for reconciliation; do not blindly retry.
- The migration is additive and separate from tenant rent/payment tables.
- Before live collection, complete sandbox end-to-end tests for success, cancellation, malformed callbacks, wrong amount/phone/shortcode, duplicate callbacks, concurrent callbacks, and ambiguous timeout reconciliation.
- Confirm the final pricing offer, legal/tax treatment, customer terms, refund policy, and support contact before public sales.
