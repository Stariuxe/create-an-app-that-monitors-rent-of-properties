# PropertyOS AI — Landlord Pilot Operator Checklist

This checklist records the operator actions required before inviting real landlords. It does not authorize production deployment, payment activation, account creation, or collection of customer data.

## Current runtime evidence

- The production liveness endpoint `https://propertyosai.cc.cd/api/health` returned HTTP 200 with `{"status":"ok","service":"propertyos-ai-web"}` during the 14 December 2026 read-only check.
- This is an application-process liveness check only. It does not test Supabase, Auth, database permissions, customer workflows, or payment providers.
- The primary homepage and the Gamma Vercel homepage returned HTTP 429 during that check. Treat this as an availability/rate-limit blocker for public browser verification; do not interpret a healthy liveness endpoint as proof that customer pages are usable.
- Do not repeatedly hammer the homepage to work around 429 responses. Check Vercel/CDN rate-limiting and deployment protection settings through an authorized owner, without weakening security controls.

## Current known blockers

- The public pilot-interest form is a client-side demo and is not connected to a backend. Do not advertise it as a working enquiry channel.
- The Supabase organization is on the Free plan. Supabase documents built-in leaked-password protection as Pro plan and above; do not upgrade or incur charges without explicit approval.
- The current Supabase Security Advisor reports `auth_leaked_password_protection`.
- The website's own README says privacy notice, terms, company contact details, backend connection, consent handling, and production browser checks remain required.
- A successful CI run or deployment build does not prove landlord workflows or tenant isolation.

## Dashboard actions an authorized owner can perform

### Supabase Auth
1. Open the Supabase project dashboard for `yxqhujnhsxbxjfvzoskv`.
2. Under Authentication → Sign In / Providers → Email, review the minimum password length and password requirements. Use at least 8 characters and a strong character policy; do not loosen existing settings.
3. Keep leaked-password protection recorded as blocked by the Free plan unless the owner independently approves a plan upgrade. The feature is available on Pro and above.
4. Review email confirmation, OTP expiry, redirect URL allowlist, and recovery-link behavior. Test only with a dedicated test account and approved test mailbox.
5. Do not disable email confirmation or broaden redirect URLs merely to make signup appear to work.

### Vercel and secrets
1. Review environment-variable names and scopes only; never paste secret values into tickets, logs, chat, or source code.
2. Confirm production-only credentials are scoped to Production and test credentials to Preview/Development.
3. Keep Supabase service-role credentials server-side only. Never prefix them with `NEXT_PUBLIC_` or expose them in browser bundles.
4. Do not enable live Daraja payments or change payment credentials during pilot preparation.

### Website and privacy
1. Publish accurate privacy and terms pages with the verified legal entity/controller identity and working contact details.
2. Define the purpose, lawful basis, retention period, deletion process, access controls, and processor/subprocessor disclosures before collecting enquiries or tenant information.
3. Connect the enquiry form to a secure server-side endpoint with validation, spam protection, consent capture, access controls, and a documented retention/deletion process.
4. Verify the form end-to-end using synthetic test data before publishing it.

## Required technical release checks

- Merge security changes only after review and passing CI; do not bypass branch protection.
- Verify organization creation and membership are server-authorized and cannot be self-assigned by an arbitrary authenticated user.
- Verify payment records are not writable by users outside the intended server-controlled workflow.
- Test landlord/property/tenant isolation with separate synthetic accounts.
- Test signup, login, password recovery, invitation acceptance, landlord workspace, property creation, rent recording, and logout in a real browser.
- Verify privacy, terms, enquiry submission, and production deployment against the actual production domain.
- Keep live payment collection disabled until Daraja sandbox STK Push, signed/validated callbacks, idempotency, reconciliation, receipts, and explicit owner approval are complete.

## Go/no-go rule

Do not call the controlled landlord pilot ready until the secure enquiry flow is live and verified, signup/login and landlord core workflows pass real tests, critical authorization findings are resolved, and data-protection requirements are addressed.

Do not call live rent collection ready until the separate Daraja sandbox and compliance gate is passed and the owner explicitly approves live payments.
