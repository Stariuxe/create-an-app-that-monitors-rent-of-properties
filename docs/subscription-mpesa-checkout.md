# PropertyOS AI M-Pesa subscription checkout

## Current status

The branch `feat/propertyos-subscription-mpesa-foundation` adds a server-only Daraja STK Push adapter at `lib/payments/daraja.ts`. It is a provider integration foundation, not a complete subscription checkout. It must not be described to customers as live or ready to collect subscription payments.

The existing callback route under `app/api/payments/mpesa/callback/[token]/route.ts` reconciles the existing `payments` flow through `confirm_mpesa_sandbox_payment`. It is sandbox-oriented and must not be reused as proof of a subscription payment or silently changed to production behavior.

## Required next implementation

1. Inspect the deployed Supabase schema and RLS policies before writing migrations. The repository migration history is not a complete representation of the deployed database; do not run a blanket `db push`.
2. Add a separate subscription payment ledger. Do not mix subscription charges with tenant rent payments.
3. Add server-side checkout that authenticates the customer, looks up a server-owned plan and price, creates a pending immutable payment row, and then calls `initiateStkPush`.
4. Persist the Daraja `MerchantRequestID` and `CheckoutRequestID` against that pending row. Do not create another prompt automatically after a timeout; reconcile the existing request first.
5. Add a dedicated, high-entropy callback URL token and callback handler for subscription payments. Validate the provider request ID, result code, amount, shortcode, account reference, receipt, and phone against the stored pending transaction.
6. Make callback processing transactional and idempotent. A duplicate callback must not double-extend a subscription. A callback must never select a plan, user, or amount from untrusted client input.
7. Add status polling/reconciliation for ambiguous provider outcomes, an audit trail, and customer receipts.
8. Add automated tests for success, cancellation, timeout, malformed callbacks, wrong amount/reference/phone/shortcode, duplicate/replayed callbacks, and concurrent callbacks.

## Daraja configuration

The adapter reads these server-only environment variables:

- `MPESA_ENVIRONMENT=sandbox` (default; keep this for development and Preview)
- `MPESA_CONSUMER_KEY`
- `MPESA_CONSUMER_SECRET`
- `MPESA_SHORTCODE`
- `MPESA_PASSKEY`
- `MPESA_CALLBACK_URL` (HTTPS only)
- `MPESA_TRANSACTION_TYPE=CustomerPayBillOnline` (or the supported Buy Goods type when the merchant account requires it)

Production is additionally blocked unless `MPESA_LIVE_PAYMENTS_ENABLED=true`. Do not set this flag until Safaricom has issued and verified the production merchant shortcode, passkey, production app credentials, callback reachability, and settlement details, and the owner has explicitly approved live billing. Keep Production and Preview credentials separate. Never expose these values through `NEXT_PUBLIC_*` variables.

## QR code

The QR should encode the verified PropertyOS hosted checkout URL, not a personal mobile number or raw merchant number. Customers should sign in, select a plan, and initiate an authenticated checkout. A scan alone must never grant an upgrade. Do not publish a QR until the checkout URL and production merchant account are verified.

## Important limitations

- An STK Push API acceptance is not proof that money was paid.
- A browser redirect or customer screenshot is not proof of payment.
- Do not retry a timed-out STK Push blindly; first reconcile the provider request.
- Do not deploy live payment processing until the dedicated subscription ledger and callback are implemented and tested against the verified merchant sandbox/production credentials.
