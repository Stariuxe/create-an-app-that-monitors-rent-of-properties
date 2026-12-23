# PropertyOS production migration recovery — candidate archive

**Prepared:** 2026-12-24  
**Target Supabase project:** `yxqhujnhsxbxjfvzoskv`  
**Safety:** This branch is a source-recovery archive only. It does not contain executable migrations in `supabase/migrations/`, and no production database, migration ledger, customer rows, secrets, or payment settings were changed.

## Read-only production ledger snapshot

The connected production ledger reports 35 applied migration versions. The recovery baseline branch contains 20 migration files. Seventeen match production ledger versions exactly by timestamp and name. Three recovery files use different timestamps from their corresponding production ledger entries:

- `20261123090000_property_wellbeing_and_maintenance_costs.sql` → production `20261123065118`
- `20261123091000_index_property_wellbeing_report_foreign_keys.sql` → production `20261123065345`
- `20261123092000_index_wellbeing_report_property_org_fk.sql` → production `20261123065359`

The additional 15 candidate source files identified by the branch-tree inventory have been copied byte-for-byte into `supabase/recovery_candidates/`. Their filenames are prefixed with the production ledger version they may correspond to, followed by the original candidate filename. The original source branch is recorded in the recovery inventory document.

## Still unresolved

Three production ledger entries do not yet have an identified original SQL source:

- `20261123070653 add_private_identity_verification_requests`
- `20261123072650 fix_property_concern_composite_foreign_keys`
- `20261123073820 remove_identity_verification_requests`

The 15 candidate files are not yet proven byte-identical to the SQL originally applied in production. Timestamp/name similarity is not enough to safely mark them as applied or rename them into the executable migration directory.

## Required verification before executable migration chain

1. Obtain an approved schema-only snapshot and verified backup through the Supabase administrative workflow.
2. Compare every candidate's DDL, indexes, constraints, triggers, functions, grants, RLS policies and storage changes with production schema metadata.
3. Recover the three unresolved SQL sources from deployment artifacts, backup, or original authoring history; do not infer SQL from migration names.
4. Build a clean ordered chain in a disposable environment and replay from an empty database.
5. Run the two-organization RLS matrix and application authentication/payment tests against that replay.
6. Compare the replayed schema with production and document intentional differences.
7. Prepare a separate dry-run and production plan for explicit approval.

## Prohibited until separately approved

- No `supabase db push`, `migration repair`, direct DDL, or migration-ledger edits against production.
- No production data export into Git.
- No production deployment, secrets changes, or live payment test.

**Status: recovery source archive expanded; executable migration chain is not yet verified.**


## Read-only live schema comparison — 2026-12-24

A catalog-only inspection was run against the connected production database. No application rows were selected and no database objects were changed.

- The inspected catalog contains 18 tables in `public` and 3 subscription tables in `private`. RLS is enabled on the inspected public tables. The three private subscription tables have RLS disabled, but the `private` schema is not usable by `anon`; `authenticated` has schema usage but has no direct SELECT/INSERT/UPDATE/DELETE privileges on those three tables. This is a meaningful distinction: the tables are not directly granted to authenticated clients, while selected private functions are executable by authenticated users.
- Fifteen `SECURITY DEFINER` functions were identified across `public` and `private`. The inspected ACLs deny `anon` execution on all fifteen. The five public subscription/M-Pesa helper functions inspected are restricted to `service_role` (and postgres); `complete_subscription_payment` additionally checks the JWT role inside the function. The private workspace/subscription helpers granted to `authenticated` must still be tested for authorization and intended exposure.
- The live `private.is_org_staff(uuid)` function currently includes the `caretaker` role in its allowed-role list. This differs from the proposed pilot-hardening change described in the repository's newer work, which intended to exclude caretaker and tenant from staff-only access. Treat this as a production-versus-branch drift finding requiring an explicit role-policy decision and isolated regression tests; no live function was changed.
- The live catalog includes composite organization-scoped foreign keys on several core records, including the property-concern and property-wellbeing relationships. This is evidence of the current schema state, not proof of which historical migration created them. It does not resolve the missing original migration source for `20261123072650 fix_property_concern_composite_foreign_keys`.
- This catalog query was a targeted inspection, not a complete schema dump. It does not establish full equivalence between the 15 archived candidates and production, nor does it replace a schema-only backup, disposable full replay, or complete RLS/function/storage audit.

### Follow-up verification required

1. Confirm the configured PostgREST exposed-schema list and verify that `private` is not unintentionally exposed as a client API schema.
2. Review every authenticated-executable `SECURITY DEFINER` function, including function body, ownership, search path, grants, and role/organization authorization.
3. Resolve the `is_org_staff` caretaker-role drift against the intended product role matrix; test landlord, property manager, accountant, caretaker, tenant, and cross-organization access using disposable fixtures.
4. Compare candidate migration DDL with complete production catalog metadata and replay all migrations in a disposable database before promoting any candidate into the executable chain.


## Candidate SQL effect spot-check — 2026-12-24

Four archived candidates were read and compared against targeted production catalog evidence. This is a **partial effect comparison**, not a full migration validation:

- `20261123065118__...property_wellbeing_and_maintenance_costs.sql`: production has `property_wellbeing_reports`, the expected period/title constraints, the composite property/organization FK, and the staff-manage policy. The maintenance-cost columns/check constraints still need a complete column-level comparison.
- `20261123072635__...workspace_activity_payment_instructions_and_concerns.sql`: production has the payment-instructions, property-concerns, and workspace-activity tables, plus organization-scoped concern foreign keys. The trigger/function/index definitions and every policy still need a complete comparison.
- `20261213123305__...add_subscription_billing_foundation.sql` and `20261213123404__...add_subscription_customer_checkout.sql`: production has the three private subscription tables, the public invoker wrappers for checkout/plan catalog/subscription status, and the private checkout helper. The observed public wrappers are `SECURITY INVOKER`; the private helper performs authentication and organization-staff checks. These are strong structural matches, but they do not establish byte-identical source or prove callback behavior under live credentials.
- The current private staff helper still includes `caretaker`, which affects the authorization behavior of candidate policies that call it. Do not treat structural matches as security approval.

The live PostgREST exposed-schema setting was not available from the SQL catalog query. Therefore the report does **not** claim that the private schema's API exposure configuration has been verified.

**Result:** selected candidate effects are corroborated by live catalog objects; complete candidate-to-production equivalence remains unproven. No migration was executed or promoted.


## Authorization impact assessment — staff helper drift

A second targeted catalog query enumerated the live policies that call `private.is_org_staff(organization_id)`. The helper is used by staff policies on leases, maintenance requests, payment collection methods, payments, properties, property concerns, payment instructions, portfolio records, wellbeing reports, reminders, rent charges, tenants, units, and workspace activity logs.

Because the live helper includes `caretaker`, a caretaker who is a member of an organization currently satisfies these staff-policy predicates. This is not merely a naming inconsistency: it can grant caretaker access through the affected RLS policies, including sensitive rent/payment and tenant/property records and staff write operations where the policy command is `ALL`.

**Release impact: critical authorization blocker until resolved.** The intended role matrix in the pilot regression suite says caretakers must not pass broad staff authorization. The production function does not currently meet that expectation. This is a live production finding only; no production code was changed.

Before changing the helper, validate the actual caretaker product permissions. If caretakers need limited maintenance access, implement a separate narrow helper/policy for that capability rather than treating caretakers as general staff. Then run the full role matrix (landlord, property manager, accountant, caretaker, tenant, platform admin) across every affected table, including read, insert, update, delete and cross-organization attempts. Only after the tests pass in a disposable replay should a reviewed production migration be proposed.


## Invitation-only provisioning verification — critical production gap

A read-only privilege/body inspection found that production currently grants `authenticated` EXECUTE on both:

- `public.create_workspace_for_current_user(text)` — a public invoker wrapper; and
- `private.create_workspace_for_current_user_impl(text)` — a `SECURITY DEFINER` helper.

The private helper only requires a non-null authenticated user and a valid workspace name. If the user has no existing landlord membership, it inserts a new organization and landlord membership. It does not check a trusted invitation marker or administrator authorization. The public wrapper delegates directly to this helper. Therefore the current database still exposes an authenticated self-provisioning path that bypasses the invitation-only design.

The newer pilot invitation route in the hardening branch instead calls `provision_invited_landlord_workspace` using the service-role client. A read-only production catalog lookup found **no such function** in either `public` or `private`. The route's required database RPC is therefore not present in the currently inspected production database. Do not deploy that route until its matching, security-reviewed database function is supplied and tested.

**Release impact: critical.** The pilot test suite's intended assertions (authenticated users cannot execute either legacy function) are not currently true in production. The safe remediation is to revoke authenticated execution of both legacy functions, implement the service-role-only invited-landlord provisioning RPC with server-side checks of trusted invitation metadata and idempotency, then run disposable integration tests proving invited users can be provisioned and ordinary authenticated users cannot self-provision. Verify no legitimate application flow still depends on the legacy RPC before revoking it.

No production grants, functions, user accounts, or workspace records were changed during this inspection.


## Remediation already prepared in the pilot-hardening branch

The production gaps above are not unaddressed in the repository: the open draft PR #56 contains a proposed migration at `supabase/migrations/20261212103000_enforce_atomic_pending_payment_balance.sql`. That migration:

- Removes `caretaker` from `private.is_org_staff`, leaving landlord, property manager, accountant, and platform admin.
- Revokes authenticated execution of both legacy self-provisioning functions and removes direct authenticated organization/membership creation.
- Adds `public.provision_invited_landlord_workspace(uuid,text)`, validates the invited user's trusted `app_metadata` marker and invitation timestamp, is idempotent for an existing landlord workspace, and grants execution only to `service_role`.
- Retains staff-only manual payment recording and adds payment balance/concurrency protections.

PR #65 adds disposable PostgreSQL fixture tests on top of PR #56. The latest observed workflow run for PR #65 head `03242cdc50442ed5be1cbbc0d747b7f70ad93f95` (run 411) completed successfully, including the disposable payment-guard migration/concurrency test, pilot-auth safety tests, dependency audit, TypeScript validation, and production build.

This is useful validation of the proposed branch migration, not proof that production has received it. Both PR #56 and PR #65 remain open drafts. The live database findings remain true until the reviewed migration is deliberately released and post-deployment checks confirm the new function grants, helper role matrix, and RLS behavior.
