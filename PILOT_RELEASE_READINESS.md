# PropertyOS AI pilot release readiness

This checklist is a release gate for the invitation-only pilot. It is intentionally conservative: a green TypeScript check or production build does not prove authorization, payment correctness, email delivery, or production readiness.

## Release boundaries

- Operating entity: Stariuxe Enterprises (legal registration details must be verified by the owner).
- Pilot access: invitation-only.
- Pricing: undecided; do not enable billing or subscriptions.
- Payments: no live payment execution. M-Pesa remains sandbox-only.
- Production: do not merge, deploy, change production Auth/RLS/schema, or invite customers until the owner explicitly approves the exact release candidate.

## Verified candidate checks

- [x] Node.js source-contract smoke tests: 14/14 passed on candidate commit e4880a0ed74a8a64f18e87443cbabc422616b234.
- [x] TypeScript validation passed.
- [x] Next.js production build passed; 24 static pages generated.
- [ ] Authenticated browser tests for signup, login, logout, email-link sign-in, forgot password, and password update.
- [ ] Landlord and tenant end-to-end workflows with synthetic accounts.
- [ ] Direct PostgREST/RLS authorization tests using distinct synthetic organizations.
- [ ] Concurrent payment-claim tests against a disposable database.
- [ ] M-Pesa sandbox STK and callback round-trip test.
- [ ] Mobile/responsive and accessibility checks.
- [ ] Real email delivery and redirect allow-list verification.
- [ ] Production-domain smoke tests that distinguish Vercel security checkpoints from application responses.

## Hard blockers

### 1. Migration source reconciliation

The live Supabase migration ledger reports 33 applied migrations, while the default Git branch contains only six files under `supabase/migrations/`. Recover the exact historical SQL from authoritative Git history/branches or approved backups. Do not invent migration contents, rewrite applied migration timestamps, or apply a partial chain. Verify a clean replay against a disposable database before any production schema change.

### 2. Least-privilege RLS

The broad organization-staff helper includes caretaker. Review financial/portfolio and wellbeing policies so caretaker cannot access records outside the intended operational scope. Keep caretaker access to maintenance workflows only where explicitly intended. Test landlord, property_manager, accountant, caretaker, tenant, cross-organization, and unauthenticated sessions directly through Supabase.

### 3. Atomic rent-payment claim ceiling

Tenant payment reports must be pending-only, tied to the authenticated tenant's active lease and own rent charge, and limited to the remaining balance. Enforce this in a database transaction/locking or equivalent atomic RPC, not only a client-side pre-check. Concurrent requests must not overclaim. Ensure service-role M-Pesa sandbox pending rows and callback confirmation remain correctly distinguished from tenant-submitted payment claims.

### 4. Authentication security

Enable leaked-password protection only after checking the current Supabase plan/setting availability and compatibility. Do not upgrade or incur a charge without owner approval. Verify password reset, email-link callbacks, redirect allow-lists, session persistence, and role routing with synthetic accounts.

### 5. Deployment and operational checks

Investigate failed auxiliary Vercel project checks separately from the green PropertyOS preview. Review build logs, environment-variable presence (never values), runtime logs, domain routing, backup/restore process, and rollback procedure. Do not expose secrets in logs or issue comments.

## Owner assistance required

- Provide access to the canonical source/backup containing the missing migration SQL if it is not present in repository history.
- Fund the browser automation wallet only if browser automation is required and after reviewing the exact amount; it was last observed below zero. No automatic top-up is permitted.
- Confirm the exact legal company name, registration number, registered address, and support contact before publishing ownership/legal pages.
- Review and approve the privacy notice, terms, pilot invitation wording, and support/escalation process.
- Approve any paid plan, paid test service, or production configuration change before it is made.
- Approve the exact production commit and deployment explicitly after all gates pass.

## Exit criteria

A release candidate is eligible for owner review only when the migration chain is reconciled and replayable, RLS role tests pass, concurrent payment tests pass, authentication and email flows pass, the app passes browser/mobile checks, and the deployment has a verified rollback path. Owner approval is still required before merge/deploy.
