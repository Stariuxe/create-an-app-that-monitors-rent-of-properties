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


## Netlify and Cloudflare hosting

### Netlify
- This repository includes `netlify.toml` with the Next.js adapter plugin, Node.js 20, and `npm run build`.
- In Netlify, import the existing GitHub repository `Stariuxe/create-an-app-that-monitors-rent-of-properties`.
- For the first verification deployment, select branch `feat/propertyos-subscription-mpesa-foundation`; keep it as a Deploy Preview, not the production domain.
- Keep the build command as `npm run build`. Do not override the Next.js publish directory or disable the Next.js adapter.
- Add the existing Supabase public URL and anon/publishable key as Netlify environment variables for the preview context. Add server-only Supabase service credentials and M-Pesa sandbox credentials only as encrypted/server-side variables; never use `NEXT_PUBLIC_*` for secrets.
- Do not copy Vercel secrets into Netlify until their exact names and environment scopes are checked. Keep live payments disabled.

### Cloudflare
- Use Cloudflare for DNS and edge protection only after confirming the current domain zone and existing records.
- Preserve all existing MX, TXT, DKIM, SPF, DMARC, and verification records. Do not change nameservers or delete records blindly.
- Once Netlify provides the site's assigned hostname, create a DNS CNAME for the intended web host (for example, `www`) to that exact Netlify hostname and enable proxying only after SSL and host routing are verified.
- For an apex/root domain, use Netlify's documented apex-domain instructions rather than inventing a CNAME target.
- Add the custom domain to Netlify and wait for its TLS certificate before routing customer traffic.
- Keep the existing Vercel domain/alias available as rollback until Netlify routes, authentication, server functions, callbacks, and Supabase connectivity have been tested.

### Migration status
Netlify and Cloudflare account inspection and configuration have not yet been performed. The Git repository is prepared, but the account connection, DNS changes, production cutover, and end-to-end smoke tests remain outstanding.
