# PropertyOS AI — launch readiness

**Parent enterprise:** Stariuxe Enterprises  
**Public site:** https://propertyosai.cc.cd/  
**Product:** Kenya-first rental property operations SaaS  
**Current stage:** controlled pilot preparation — not a general paid launch

This document separates verified infrastructure from work that still requires configuration, user testing, legal review, or a business decision. Secret values are never read or recorded in this document.

## Verified

- Vercel currently reports the latest production-target deployment as READY on commit `b5936a736e037f92531965adfebb51d3c8d39da1`.
- Supabase project is ACTIVE_HEALTHY.
- Core tables exist for profiles, organizations, memberships, properties, units, tenants, leases, rent charges, payments, reminders and maintenance requests. RLS is enabled on these tables.
- The live `public.pilot_leads` table exists with email, normalized email, consent timestamp/version, source and creation timestamp fields. RLS is enabled; direct client access is revoked and there are no client-facing policies.
- PR #4's current head commit `fb2e8f4e24e687f835ae1ec18fa42d9cab7f8937` passed GitHub Actions type-check and Next.js build.
- Vercel environment-name inventory confirms `SUPABASE_SERVICE_ROLE_KEY` exists for Production and Preview. Its value was not read; validity and successful API use remain unverified.
- Vercel environment-name inventory confirms `MPESA_CONSUMER_KEY`, `MPESA_CONSUMER_SECRET`, and `MPESA_PASSKEY` exist for Production and Preview. Their values and sandbox eligibility were not read or verified.
- Turnstile variable names `NEXT_2_TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY_12_` exist for Production and Preview. The repository code supports these names. Values and live Siteverify are not verified. Several older/alternate Turnstile variable-name variants also remain; do not delete them without checking every deployment consumer.
- A Vercel preview for this branch exists on older commit `c55e09ab38783f082c81866828e4a25837d2de25`; it is not the current PR #4 head. A preview built from the exact current PR head has not been verified.
- M-Pesa sandbox initiation and callback code exist in the landlord operations workflow; successful end-to-end payment has not been verified.

## Blocking items before accepting pilot customer data

1. **Complete the pilot lead-capture PR.** PR #4 remains open. Do not merge until a preview built from the exact current head is available and reviewed.
2. **Verify pilot enquiry environment configuration without exposing values:**
   - Confirm the existing Turnstile site and secret values belong to the correct Cloudflare site and apply to the intended Vercel environments.
   - Confirm the existing `SUPABASE_SERVICE_ROLE_KEY` is the matching server-side key for the connected Supabase project. Keep it server-only; never use a `NEXT_PUBLIC_` prefix.
3. **Test the form after an exact-head preview is ready:** complete a real Turnstile challenge, submit a consented test enquiry, and verify the row is stored in `public.pilot_leads`. Confirm duplicate handling and failure states. Delete the test lead according to the approved retention process.
4. **Verify M-Pesa mode and sandbox credentials:** confirm `MPESA_ENVIRONMENT=sandbox` and verify the configured credentials belong to Daraja sandbox before testing. The variable names exist in Production and Preview, but values were not inspected. Keep live payments disabled.
5. **Test with synthetic accounts:** registration, sign-in, workspace creation, adding a property, unit, tenant, lease and rent charge, and access to the landlord dashboard. Do not use real tenant data for this test.
6. **Test Daraja sandbox end-to-end:** STK request, callback authentication, successful/failed/cancelled results, amount mismatch, duplicate callbacks, duplicate pending request, and rent-charge reconciliation. Sandbox success is not proof of production readiness.
7. **Verify the AI assistant:** ensure the Vercel AI Gateway credential is configured, test rate limiting and error handling, and verify the assistant never requests secrets or claims to execute actions it cannot perform.
8. **Enable Supabase leaked-password protection** in Auth security settings and rerun security advisors. Do not weaken tenant/landlord RLS to resolve access errors.
9. **Review database authorization:** the live `private.is_org_staff` helper includes caretaker in broad staff permissions across financial and property records. Narrow the role matrix and add database-level tests before accepting customer data.
10. **Reconcile migration history:** the live database reports 33 applied migrations, while the default Git branch has six migration files; three wellbeing migration names also have version-number drift. Recover exact historical SQL and verify a clean replay in a disposable database before any production migration.
11. **Review privacy and legal documents** before collecting real tenant information. Complete data-controller / processor role analysis, ODPC applicability and registration/exemption assessment, retention/deletion process, data-subject request handling, breach response and vendor/data-transfer review.
12. **Complete company administration:** obtain the approved BRS registration certificate and confirm legal name, KRA/iTax details, business bank account, invoicing/tax obligations and customer support contact. PropertyOS AI Limited remains a proposed name until BRS approval is confirmed.

## Current security and performance findings

- Supabase Auth leaked-password protection is disabled (WARN); enable it in Auth security settings.
- The database advisor reports 13 multiple-permissive-policy findings. These are not automatically vulnerabilities, but the current broad caretaker helper is an authorization concern that requires role-based regression tests.
- The advisor also reports unused indexes. Do not remove them during the pilot without query-plan and workload evidence.
- The `pilot_leads` table has RLS enabled and no policies, which means direct client access is denied by default; server-side service-role insertion is the intended path.
- Production health monitoring from GitHub Actions currently receives HTTP 429 with `server: Vercel` from both public hostnames. Vercel Firewall is enabled, managed bot protection is active in challenge mode, the API burst rule denies above 120 requests per source IP per 60 seconds, and no active attack anomalies were reported. The low-volume probes do not explain the 429 through the burst threshold; bot-challenge handling is a likely but unconfirmed cause. This does not prove the application is down; automated availability remains unverified. Track remediation in GitHub issue #51. Do not disable bot protection or loosen the API limit as a quick fix.

## Revenue and go-to-market

- Start with a small, invitation-only landlord pilot after the blocking items above pass.
- Offer onboarding and collect structured feedback before paid conversion.
- Agree plan limits, customer support scope, cancellation/refund terms and pricing before publishing a price list.
- Illustrative price hypotheses only: Starter KES 500/month, Growth KES 1,000/month, Professional KES 2,500/month. These are not approved prices and are not configured in billing.
- No Ads Manager account is currently accessible, so no campaign has been created or activated. Do not spend on ads until account access, creative, landing page, targeting, budget and spend authorization are confirmed.
- Stripe's country availability must be checked against the actual legal entity and bank account. Do not route a Kenyan business through a foreign entity or account without eligibility and compliance review. Prioritize a verified local M-Pesa collection path for Kenya.

## Explicit no-go conditions

Do not describe the service as fully launched, accept real tenant identity documents or live rent payments, or run paid advertising while any critical item above remains unverified. Do not invent customer counts, rent collected, testimonials, certifications, security guarantees or product capabilities.
