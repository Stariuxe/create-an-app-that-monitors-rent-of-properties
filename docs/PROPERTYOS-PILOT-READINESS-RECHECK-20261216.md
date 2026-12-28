# PropertyOS AI — pilot readiness recheck

**Checked:** 2026-12-16  
**Decision:** NOT READY for real customer onboarding, tenant/property records, or live rent payments.  
**Scope:** Read-only production inspection plus documentation-only repository work. No production database writes, auth changes, secret reads, migrations, merges, or deployments were performed.

## Verified current production state

- Supabase project is `ACTIVE_HEALTHY`, PostgreSQL 17.11, region `eu-west-1`.
- Production migration ledger contains 35 versions; latest is `20261213123404`.
- Vercel production deployment is marked READY on `main`, commit `b23b65fd780d0d25229d69c25c2bb46adff16c6c`.
- The hardening changes in PR #56 remain unmerged; CI previously passed for commit `bb6371a90242c5ffedee438a9e12d17fde05e3e4`.
- PR #61 is a documentation-only migration-source inventory; its Vercel preview deployment is READY. That preview does not prove application security or customer workflows.
- Supabase currently has no development branches. Creating one requires a cost-confirmation flow; no charge was initiated.

## Security and authorization findings

### Database grants and RLS

RLS is enabled on the inspected public business tables, and anon has no direct table privileges on the sampled tables. However, `authenticated` currently has SELECT, INSERT, UPDATE, and DELETE table privileges on each of the following sampled tables:

- `organizations`
- `organization_members`
- `properties`
- `units`
- `tenants`
- `leases`
- `rent_charges`
- `payments`

RLS policies still constrain access, but broad table grants mean the correctness of every policy and helper function is security-critical. Production policy inspection also found:
- organization creation and self-membership paths that need a complete role-abuse test;
- a broad staff payment policy;
- caretaker included in the live staff helper;
- tenant pending-payment insert policy;
- overlapping permissive policies for staff and tenant paths.

The proposed hardening migration in PR #56 revokes direct client writes on critical organization/payment tables and replaces payment paths with constrained RPCs. It has not been applied to production. Do not apply it until the migration chain, backup, dry run, and role matrix are verified.

### Supabase Advisor

- Leaked-password protection is disabled (security warning).
- 13 multiple-permissive-policy performance warnings remain across leases, maintenance requests, payments, properties, concerns, payment instructions, reminders, rent charges, tenants, and units.
- No critical advisor issue was returned in the prior critical-severity check. This is not a security certification.

### Subscription pricing

The live `private.subscription_plans` catalog currently contains an active `founder` plan:
- Display name: Founding Landlord
- Price: KES 1,500
- Duration: 30 days
- Active: true

The previously recorded product decision was that pricing remained undecided. This active database value therefore needs explicit business-owner confirmation before subscription checkout is offered to customers. No plan value was changed.

### Invitation configuration

The inspected Vercel environment-variable metadata did not include `PROPERTYOS_PILOT_ADMIN_EMAILS`. The pilot invitation workflow must not be considered operational until the approved pilot-admin allowlist is configured and tested. Secret values were not read.

## Monitoring and deployment limits

- The last 30-minute production error/fatal log query returned no matching entries.
- The 24-hour runtime log query was unavailable under the current Vercel Hobby retention limits. Do not interpret the 30-minute query as a full-day clean bill of health.
- Bot protection/challenge behavior has previously blocked automated external fetches. Do not disable bot protection merely to make a synthetic browser test pass.

## Required release gates

1. Recover the three original migration SQL files still missing from the inspected branch history:
   - `20261123070653 add_private_identity_verification_requests`
   - `20261123072650 fix_property_concern_composite_foreign_keys`
   - `20261123073820 remove_identity_verification_requests`
2. Compare all candidate migration SQL with a verified schema-only production snapshot. Candidate files with different timestamps are not proof of original migration identity.
3. Obtain a verified backup and replay the complete ordered migration chain from an empty disposable PostgreSQL/Supabase database.
4. Run a multi-organisation role matrix covering landlord, property manager, accountant, caretaker, tenant, uninvited user, and service role. Prove cross-organisation reads/writes are denied.
5. Verify the payment state machine, concurrent claims, duplicate callbacks/receipts, overpayment handling, cash/manual receipts, and reconciliation behavior using sandbox fixtures.
6. Enable leaked-password protection using the Supabase Auth configuration workflow and test signup/password-reset behavior.
7. Confirm the subscription price, duration, and whether checkout should be active before exposing upgrade/payment UI.
8. Configure and test the pilot-admin allowlist and invitation lifecycle.
9. Complete backup/restore, monitoring, incident-response, and concurrent-user load tests.
10. Only after all gates pass, prepare a reviewed production deployment and migration plan with explicit owner approval.

## What was not changed

- No production schema, RLS policy, database grant, auth setting, migration ledger, plan price, or customer data.
- No Vercel environment variable or secret.
- No production deployment, GitHub merge, or live payment setting.
- No database branch was created and no billable action was taken.

**Release rule:** Keep PropertyOS in preview/invitation-preparation status. Do not accept real tenant data or real rent payments until every gate above has evidence of passing.
