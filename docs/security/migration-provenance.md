# PropertyOS production migration provenance

**Status: NOT VERIFIED FOR PRODUCTION REPLAY — do not apply migrations or repair the Supabase migration ledger.**

## Evidence reviewed

- Connected Supabase project migration ledger: 35 entries, read-only inspection on 2026-12-25.
- Application source branch reviewed: `test/propertyos-first-day-browser-journey` at `266d7d38b87c4ba2d80e94b760501ec917c2bc52`.
- That branch contains only 8 files under `supabase/migrations/`; it is not a complete representation of the live migration history.
- Recovery branch `recovery/restore-supabase-migration-history` at `14f4955243480d685d7151d716c18e00b2c4c450` contains a 20-file baseline migration set.
- Candidate archive branch `recovery/archive-production-migration-candidates-20261224` at `70ca9e2ba45e8545c96dae7a9366698c68abb9c1` contains 15 candidate SQL files under `supabase/recovery_candidates/`. These are candidates, not authenticated originals, because their filenames include proposed replacement timestamps.
- Earlier inventory review found 17 baseline files matching production version/name and 3 baseline files with changed timestamps/names. The 15 candidate files include proposed timestamp replacements and other production migration candidates. The counts do not prove byte-for-byte identity with the SQL originally applied.

## Known unrecovered production source migrations

The following production ledger entries have no authenticated original source file in the reviewed recovery sets:

| Production version | Production migration name | Status |
| --- | --- | --- |
| `20261123070653` | `add_private_identity_verification_requests` | Original SQL not recovered |
| `20261123072650` | `fix_property_concern_composite_foreign_keys` | Original SQL not recovered |
| `20261123073820` | `remove_identity_verification_requests` | Original SQL not recovered |

Do not recreate these from the current schema or from migration names. Recover them from a trusted Git object, a known-good backup, or an authoritative deployment artifact, then verify their blob hashes and order.

## Byte-comparison results

Three timestamp-renamed recovery candidates were compared directly with their corresponding baseline migration files. Each pair had identical Git blob SHA and identical content in the reviewed branches:

- Production `20261123065118` wellbeing migration ↔ baseline `20261123090000`: blob `7ac19e5125b9ed3c020f818373522fc90ab381a6`.
- Production `20261123065345` FK-index migration ↔ baseline `20261123091000`: blob `7f0019511b28b7276c17796bb4ec947b421347c3`.
- Production `20261123065359` property/org FK-index migration ↔ baseline `20261123092000`: blob `3103ce56d8d3f02b5bf486ec5b5409cd14b13cce`.

This proves the SQL content matches for these three pairs, but does not authorize changing the production migration ledger or renaming files in the release chain. The remaining candidate files and the three unrecovered originals still require verification.

## Required recovery and verification steps

1. Obtain the full ordered production migration ledger and save its version/name list as an auditable artifact.
2. For every ledger entry, locate the exact source SQL from a trusted Git commit or deployment backup. Record the source commit and blob SHA.
3. Treat the 15 archived SQL files as untrusted candidates until the original SQL is found and byte-compared. A renamed file is not proof of equivalence.
4. Resolve the three missing migrations listed above from trusted history. If any cannot be recovered, stop and obtain an approved schema-baseline/reconciliation strategy; do not silently omit or fabricate it.
5. Build a disposable PostgreSQL database at the supported PostgreSQL major version and replay the exact ordered migration chain from an empty database.
6. Compare the resulting schema, indexes, constraints, RLS policies, grants, functions, triggers, and extensions with a read-only production inventory.
7. Run the complete role matrix and payment concurrency tests against the disposable database.
8. Only after all checks pass, prepare a separate reviewed migration release. Production application and migration execution require explicit owner approval.

## Payment visibility finding and existing proposed fix

A read-only query of the live `pg_policies` definitions showed that the current tenant payment SELECT policy checks that `payments.tenant_id` belongs to the signed-in user and the same organization, but it does not verify that `payments.rent_charge_id` belongs to that tenant's lease. A malformed or staff-created mismatched row could therefore be visible in the tenant's payment history.

The existing stacked hardening migration `20261212103000_enforce_atomic_pending_payment_balance.sql` replaces that policy with a tenant → lease → rent charge join and checks the exact `payments.rent_charge_id`. Its disposable SQL fixture contains a deliberately mismatched historical payment and asserts that the tenant cannot see it. The associated payment/auth/database CI suite previously passed on the base test branch (workflow run 51816881899).

This is a strong existing proposed fix, not a production fix: the migration has not been applied to the live project. The production migration provenance gate above still applies before any release. Also confirm the product's intended tenant payment journey before release: this migration revokes direct authenticated payment writes and routes recording through authorized server-side/RPC paths.

## Supabase advisor snapshot (2026-12-25, read-only)

The project security/performance advisor returned these findings:

- **Warning — leaked-password protection disabled.** Enable Supabase Auth's compromised-password protection in the Auth password security settings, then verify it with an isolated signup test. The connected Supabase tools available in this session do not expose this Auth setting, so it has not been changed.
  - Documentation: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection
- **Warning — 13 overlapping permissive RLS policy combinations.** Review the effective OR-combined policy predicates and test each role/table pair. Do not remove or combine policies based on the warning count alone; tenant and staff policies may intentionally provide separate access paths.
  - Documentation: https://supabase.com/docs/guides/database/database-linter?lint=0006_multiple_permissive_policies
- **Info — `public.pilot_leads` has RLS enabled with no policies.** This normally denies client-role access rather than exposing rows. Confirm table grants remain absent for `anon` and `authenticated`; use only a narrowly authorized server-side path if lead capture requires writes.
  - Documentation: https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy
- **Info — 3 unindexed foreign keys** in private subscription tables. Review query plans and workload before adding indexes.
  - Documentation: https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys
- **Info — 38 unused indexes.** Do not drop them during pilot hardening; low observed usage is not enough evidence that an index is safe to remove.

These findings are not proof of a customer-data breach. The leaked-password setting and RLS policy behavior need follow-up validation. No advisor remediation was applied to production during this review.

## Current release decision

**Blocked for production database changes.** The source migration chain is incomplete and exact replay/schema equivalence has not been demonstrated. This is a safety gate, not a reason to stop frontend and isolated test work. No production SQL was changed during this review.


## Read-only production recheck — 2026-12-26

The connected production project was rechecked without changing database objects, Auth settings, customer rows, secrets, payment settings, or the migration ledger.

- The live migration ledger still contains **35 applied versions**. The three original source files listed above remain unrecovered; the current schema's composite foreign keys do not authenticate the missing corrective migration's original SQL.
- The live policy catalog still contains the self-service organization INSERT policy, creator self-membership INSERT policy, broad `Staff manage payments` policy, tenant pending-payment INSERT policy, and tenant payment SELECT policy that does not bind the payment row to the exact rent charge on the tenant's lease. The proposed hardening migration removes/replaces these named policies and revokes the corresponding direct writes.
- `public.pilot_leads` has no SELECT or INSERT table privilege for either `anon` or `authenticated`. This is consistent with keeping the table inaccessible to client roles while RLS has no policies.
- The `anon` role has no USAGE on the `private` schema. `authenticated` has schema USAGE, but no direct SELECT privilege on `private.organization_subscriptions` or `private.subscription_payments`. This does not verify the PostgREST exposed-schema configuration or the authorization of every callable private function.
- Supabase reports **zero critical-severity findings** and no health lints. The warning-level findings remain: leaked-password protection disabled and 13 multiple-permissive-policy combinations. The latter include separate staff and tenant policy paths and must be validated as effective OR-combined access, not blindly deleted.
- GitHub Actions rechecks passed for PR #56's validation/build and PR #70's authenticated payment-concurrency guard plus validation/build. Vercel preview checks for both commits report success. These are branch/preview results, not proof that hosted Supabase Auth, RLS, email delivery, or live payment callbacks have passed.

No production changes were made. The migration provenance and hosted authorization gates remain open; do not merge or apply the hardening migration until the complete ordered source chain is recovered or an approved, verified schema-baseline strategy is adopted and replayed in an isolated environment.


### Property-concern composite-key spot check — 2026-12-26

A read-only catalog query confirmed the live `public.property_concerns` table currently has these organization-scoped foreign keys:

- `property_concerns_property_org_fk`: `(property_id, organization_id)` → `properties(id, organization_id)`.
- `property_concerns_unit_org_fk`: `(unit_id, organization_id)` → `units(id, organization_id)`.
- `property_concerns_tenant_org_fk`: `(tenant_id, organization_id)` → `tenants(id, organization_id)`.

The archived `20261123072635__20261123100000_workspace_activity_payment_instructions_and_concerns.sql` candidate also declares these three constraints. This corroborates the current schema effect for the property-concern table, but does not recover or authenticate the separate missing `20261123072650_fix_property_concern_composite_foreign_keys.sql` source. The other objects and effects of that missing migration remain unknown; do not omit or fabricate its original source on the basis of this spot check.
