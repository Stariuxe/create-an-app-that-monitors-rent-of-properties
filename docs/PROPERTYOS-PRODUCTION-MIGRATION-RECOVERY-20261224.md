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
