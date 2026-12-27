# PropertyOS AI — Supabase migration reconciliation

**Status: blocked; read-only audit only. Do not push or repair the production migration ledger.**

## Verified live ledger

The production Supabase project `yxqhujnhsxbxjfvzoskv` returned 33 rows from
`supabase_migrations.schema_migrations`. The latest applied version is
`20261123074755`.

The exact live versions and names observed during the read-only audit:

| Version | Name |
|---|---|
| 20261116060924 | add_auth_profiles_and_org_memberships |
| 20261116060938 | index_organization_creator |
| 20261116061608 | harden_org_rls_and_profile_signup_trigger |
| 20261116073634 | create_profile_for_new_auth_users |
| 20261116074824 | propertyos_core_property_management_schema |
| 20261116074902 | tighten_tenant_access_and_portal_policies |
| 20261116074918 | index_propertyos_relationships |
| 20261116100731 | make_workspace_creation_atomic_and_retry_safe |
| 20261116100741 | secure_atomic_workspace_rpc_execution |
| 20261116100832 | use_invoker_security_for_atomic_workspace_creation |
| 20261116100859 | restore_privileged_atomic_workspace_transaction |
| 20261116100922 | isolate_workspace_creation_privileged_logic |
| 20261117103815 | revoke_anon_access_to_private_app_data |
| 20261117103822 | remove_nonessential_authenticated_table_privileges |
| 20261118062144 | sync_occupied_units_with_active_leases |
| 20261118062209 | atomic_lease_creation_and_mpesa_pending_guard |
| 20261118062608 | use_invoker_security_for_lease_creation_rpc |
| 20261118071528 | create_secure_pilot_leads |
| 20261121174813 | add_property_portfolio_records |
| 20261121174846 | add_payment_methods_and_cash_receipts |
| 20261121180855 | add_portfolio_fk_indexes |
| 20261123065118 | property_wellbeing_and_maintenance_costs |
| 20261123065345 | index_property_wellbeing_report_foreign_keys |
| 20261123065359 | index_wellbeing_report_property_org_fk |
| 20261123070653 | add_private_identity_verification_requests |
| 20261123072635 | workspace_activity_payment_instructions_and_concerns |
| 20261123072650 | fix_property_concern_composite_foreign_keys |
| 20261123072755 | enable_check_payment_method_and_tenant_instructions |
| 20261123072957 | index_workspace_concerns_payment_foreign_keys |
| 20261123073022 | enrich_workspace_activity_summaries_and_unique_payment_refs |
| 20261123073053 | tenant_read_access_for_own_property_and_unit |
| 20261123073820 | remove_identity_verification_requests |
| 20261123074755 | allow_cheque_manual_rent_payments |

## Repository state observed

- The default `main` branch has six migration files.
- Three lease/unit migrations match live version identifiers.
- Three wellbeing migrations exist in the repository under different timestamps
  (`20261123090000`, `20261123091000`, `20261123092000`) than the three live
  applied versions (`20261123065118`, `20261123065345`, `20261123065359`).
- A recovery branch contains 20 files, including 14 early migrations and the
  three lease migrations, but it still does not contain the full 33-version
  live ledger and retains the wellbeing timestamp mismatch.
- The new payment-guard migration in this branch is a proposed change only; it
  is not recorded as applied in production.

## Why this is a launch blocker

A clean clone cannot currently replay the production schema from the repository.
A future `supabase db push` may attempt to apply migrations that are already
represented in production under other version identifiers, or may be missing
schema changes needed by a clean database. Guessing, adding empty placeholder
files, or marking versions applied without proving their SQL effects would make
the history appear consistent while leaving fresh environments incomplete.

## Safe reconciliation procedure

1. Keep production unchanged. Obtain a schema-only snapshot and a verified
   backup through the approved Supabase administrative workflow. Do not export
   production row data into Git.
2. Recover the original SQL for every applied migration from authoritative
   backups, deployment artifacts, or the original authoring history. Do not
   invent replacement SQL from migration names.
3. Build a disposable PostgreSQL/Supabase environment and replay the exact
   ordered migration chain from an empty database.
4. Compare the resulting schema against the production schema: tables,
   columns, constraints, indexes, views, triggers, functions, grants, RLS
   policies, and Storage policies.
5. Test the complete application RLS matrix and migration replay from scratch.
6. Run `supabase migration list` and `supabase db push --dry-run` only after
   the local chain is complete and reviewed.
7. Use `supabase migration repair` only for a specific version whose SQL effect
   has already been verified in the target database. It changes migration
   tracking metadata; it does not run or reverse SQL.
8. Any production migration requires a fresh backup, a reviewed dry run,
   explicit owner approval, and a post-change verification plan.

Supabase's current workflow guidance:
- https://supabase.com/docs/guides/local-development/cli-workflows
- https://supabase.com/docs/guides/deployment/database-migrations

## Release decision

Do not accept real tenant/property records or call the system customer-ready
until the full migration chain can be replayed in a disposable environment and
the remaining auth, RLS, privacy, backup, monitoring, and support gates pass.


## Read-only recheck — 2026-12-16

The earlier 33-row ledger snapshot above is superseded by a fresh read-only
Supabase connector result on 2026-12-16. The live ledger now contains **35
versions**, with two additional applied subscription migrations:

| Version | Name |
|---|---|
| 20261213123305 | add_subscription_billing_foundation |
| 20261213123404 | add_subscription_customer_checkout |

The latest applied version is now `20261213123404`. This updates the live
ledger count only; it does not establish that all 35 original SQL files are
present in Git or that a clean database can replay them. The migration-chain
reconciliation blocker remains open. No production schema or ledger changes
were made during this recheck.


## Branch inventory recheck — 2026-12-16

A direct GitHub Contents API inventory confirms the following repository state:

| Ref | SQL files under `supabase/migrations` |
|---|---:|
| `main` | 6 |
| `codex/nodejs-middleware-runtime` (PR #44 base) | 6 |
| `release/propertyos-pilot-hardening-20261213` (PR #56 head) | 7 |
| `recovery/restore-supabase-migration-history` | 20 |

The recovery branch contains the 14 early migration files and three lease/unit migrations, plus three wellbeing migrations whose filenames use timestamps different from the live ledger. It still omits the live migration `20261118071528_create_secure_pilot_leads`, the portfolio/payment-method and workspace-activity migration series, the identity-verification lifecycle entries, and the two applied subscription migrations. The current hardening branch contains only the six files from the base plus the proposed payment-guard migration; it does not include the recovery branch's 14 early SQL files.

This inventory supersedes any implication that the current hardening branch itself contains the 20-file recovery set. The recovery branch is a separate ref and is not merged into PR #56.

### Required recovery work

1. Preserve the current hardening branch and production unchanged.
2. Recover each missing SQL file from the original commits, release artifacts, or a verified schema-only backup.
3. Reconcile the wellbeing migration timestamp mismatch using verified SQL effects, not filename renaming alone.
4. Add the recovered, ordered chain to a dedicated recovery pull request.
5. Run the complete migration chain against a disposable PostgreSQL/Supabase database and compare schema objects before any release decision.

A GitHub code search for the four representative missing migration versions returned no matches on the default branch. This is not proof that the SQL never existed; it means further recovery must use commit/tree history or approved backups rather than reconstructing SQL from migration names.
