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
