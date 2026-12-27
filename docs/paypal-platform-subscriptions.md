# PropertyOS AI PayPal subscription billing

## Scope

PayPal is the provider for PropertyOS platform subscription billing. It does not replace tenant rent collection, existing rent payment records, or the M-Pesa tenant-payment foundation.

The implementation uses PayPal recurring subscription plans and server-side webhook verification. PropertyOS grants paid access only after a verified PayPal payment event is reconciled against the subscription ID, plan, currency, amount, and billing period.

## Required PayPal configuration

Create a dedicated PayPal Business REST app for PropertyOS AI. Do not reuse RenewalGuard's PayPal app or credentials.

Configure these server-only Vercel environment variables:

- PAYPAL_ENVIRONMENT=sandbox initially; use live only after sandbox acceptance and explicit launch approval.
- PAYPAL_CLIENT_ID
- PAYPAL_CLIENT_SECRET
- PAYPAL_WEBHOOK_ID
- PAYPAL_PLAN_ID_FOUNDER

The PayPal plan must be active and bill every one month. The code reads the amount and currency from PayPal's active plan; it does not assume that the existing KES 1,500 M-Pesa offer can be charged through PayPal.

PayPal's published REST currency list does not include KES. Configure a supported currency such as USD in the PayPal plan and confirm the exact customer-facing price and conversion/settlement fees before enabling checkout. Never silently convert the KES amount.

Register this HTTPS webhook URL on the same PayPal app:

https://propertyosai.cc.cd/api/subscriptions/paypal/webhook

Subscribe to at least:
- PAYMENT.SALE.COMPLETED
- PAYMENT.SALE.REFUNDED
- PAYMENT.SALE.REVERSED
- BILLING.SUBSCRIPTION.CANCELLED
- BILLING.SUBSCRIPTION.SUSPENDED
- BILLING.SUBSCRIPTION.EXPIRED
- BILLING.SUBSCRIPTION.PAYMENT.FAILED

Copy the webhook ID into PAYPAL_WEBHOOK_ID. The endpoint verifies each event with PayPal before processing it.

## Important availability note

PayPal's developer subscription REST integration documentation currently describes API access as available to select partners. If the PropertyOS app receives an authorization/entitlement error from the subscription endpoints, enable Subscriptions in the PayPal Business dashboard and confirm REST API subscription access with PayPal. Do not switch to one-time payment links as a substitute for recurring billing.

## Safety and release gates

- Use a dedicated PropertyOS PayPal app and sandbox credentials first.
- Preview checkout and webhook writes are disabled until Preview uses an isolated non-production Supabase backend.
- No live database migration is applied by this branch.
- The migration is additive and must be replayed in a disposable database after the complete original migration chain is recovered.
- The existing M-Pesa tenant rent payment flow remains separate and unchanged.
- Test approval, cancellation, webhook signature rejection, duplicate webhook delivery, failed renewals, refunds, reversals, mismatched amount/currency, and retry after transient database errors.
- Confirm plan price, currency, tax treatment, refund policy, customer terms and support contact before live billing.
