# PropertyOS AI — migration source recovery inventory

**Date:** 2026-12-16  
**Purpose:** Record candidate original SQL sources discovered during a repository-wide branch-tree review.  
**Safety:** Documentation only. No production database, migration ledger, secrets, or customer rows were changed.

## Scope

The repository currently exposes 51 branches. The 48 branches other than `main`, `release/propertyos-pilot-hardening-20261213`, and `recovery/restore-supabase-migration-history` were inspected for SQL files under `supabase/migrations/`; the three excluded refs were separately inventoried. This expands the earlier review, which had inspected only a small selection of refs.

A source file on a branch is a **candidate recovery source**, not proof that it is byte-for-byte the SQL originally applied to production. The filenames often carry timestamps different from the production migration ledger. Do not rename, mark applied, or push these files until their SQL effects have been compared against an approved schema-only production snapshot and replayed from an empty database.

## Candidate source files for production-ledger entries

| Production ledger version and name | Candidate SQL source | Source branch | Assessment |
|---|---|---|---|
| `20261118071528 create_secure_pilot_leads` | `20261118093000_create_secure_pilot_leads.sql` | `feat/secure-pilot-lead-capture` | Candidate recovered; timestamp differs. |
| `20261121174813 add_property_portfolio_records` | `20261121195000_add_property_portfolio_records.sql` | `feature/portfolio-intelligence` | Candidate recovered; timestamp differs. |
| `20261121174846 add_payment_methods_and_cash_receipts` | `20261122103000_add_payment_methods_and_cash_receipts.sql` | `feature/portfolio-intelligence` | Candidate recovered; timestamp differs. |
| `20261121180855 add_portfolio_fk_indexes` | `20261122110000_add_portfolio_fk_indexes.sql` | `feature/portfolio-intelligence` | Candidate recovered; timestamp differs. |
| `20261123065118 property_wellbeing_and_maintenance_costs` | `20261123090000_property_wellbeing_and_maintenance_costs.sql` | `feature/category-logs-payments-concerns` and several descendants | Candidate recovered; timestamp differs. |
| `20261123065345 index_property_wellbeing_report_foreign_keys` | `20261123091000_index_property_wellbeing_report_foreign_keys.sql` | `feature/category-logs-payments-concerns` and several descendants | Candidate recovered; timestamp differs. |
| `20261123065359 index_wellbeing_report_property_org_fk` | `20261123092000_index_wellbeing_report_property_org_fk.sql` | `feature/category-logs-payments-concerns` and several descendants | Candidate recovered; timestamp differs. |
| `20261123072635 workspace_activity_payment_instructions_and_concerns` | `20261123100000_workspace_activity_payment_instructions_and_concerns.sql` | `feature/category-logs-payments-concerns` | Candidate recovered; timestamp differs. |
| `20261123072755 enable_check_payment_method_and_tenant_instructions` | `20261123101500_enable_check_payment_method_and_tenant_instructions.sql` | `feature/category-logs-payments-concerns` | Candidate recovered; timestamp differs. |
| `20261123072957 index_workspace_concerns_payment_foreign_keys` | `20261123102000_index_workspace_concerns_payment_foreign_keys.sql` | `feature/category-logs-payments-concerns` | Candidate recovered; timestamp differs. |
| `20261123073022 enrich_workspace_activity_summaries_and_unique_payment_refs` | `20261123102500_enrich_workspace_activity_summaries_and_unique_payment_refs.sql` | `feature/category-logs-payments-concerns` | Candidate recovered; timestamp differs. |
| `20261123073053 tenant_read_access_for_own_property_and_unit` | `20261123103000_tenant_read_access_for_own_property_and_unit.sql` | `feature/category-logs-payments-concerns` | Candidate recovered; timestamp differs. |
| `20261123074755 allow_cheque_manual_rent_payments` | `20261123110000_allow_cheque_manual_rent_payments.sql` | `feature/category-logs-payments-concerns` | Candidate path found; SQL still needs effect comparison. |
| `20261213123305 add_subscription_billing_foundation` | `20261213120000_add_subscription_billing_foundation.sql` | `feat/propertyos-subscription-mpesa-foundation` | Candidate recovered; timestamp differs. |
| `20261213123404 add_subscription_customer_checkout` | `20261213130000_add_subscription_customer_checkout.sql` | `feat/propertyos-subscription-mpesa-foundation` | Candidate recovered; timestamp differs. |

## Additional file found that is not in the observed production ledger

The `feature/category-logs-payments-concerns` branch also contains:

- `20261123130000_reconcile_mpesa_overpayments.sql`

This file creates tenant payment-credit handling and changes the M-Pesa confirmation routine. It is **not one of the 35 versions in the observed production ledger**. Treat it as an unapplied proposal, not as recovered production history. Review its payment and credit-accounting behavior separately before any use.

## Still unresolved

The following production ledger entries do not yet have their original SQL identified in the inspected branch trees:

- `20261123070653 add_private_identity_verification_requests`
- `20261123072650 fix_property_concern_composite_foreign_keys`
- `20261123073820 remove_identity_verification_requests`

The candidate workspace-activity migration contains composite foreign-key declarations in its table definition, but that does not recover the separate corrective migration recorded at `20261123072650`. Likewise, a branch name mentioning identity verification is not evidence that the two identity lifecycle SQL files are present.

## Required next steps

1. Obtain an approved schema-only snapshot and verified backup using the Supabase administrative workflow. Do not export production customer rows into Git.
2. Compare every candidate file's actual DDL, constraints, indexes, triggers, functions, grants, RLS policies, and Storage effects against the production schema.
3. Recover the three unresolved SQL files from deployment artifacts, backup, or original authoring history. Do not reconstruct them from names.
4. Assemble a dedicated ordered migration chain without altering the production migration ledger.
5. Replay the chain from an empty disposable PostgreSQL/Supabase database; run the complete role and cross-organisation RLS matrix.
6. Compare the resulting schema with the production schema and document every intentional difference.
7. Only after review, prepare a dry-run and a separately approved production migration plan.

## Release status

**Migration recovery is improved but not complete.** The candidate sources above substantially reduce the missing-file set, but timestamp differences and the three unresolved entries prevent a clean-replay claim. Production remains unchanged and PropertyOS must not accept real tenant data or live payments until the full replay, authorization, payment, backup/restore, and operational tests pass.


## Independent candidate-copy verification — 2026-12-28

The 15 files stored under `supabase/recovery_candidates/` were fetched from the archive branch and compared byte-for-byte with the corresponding original migration files on their identified source branches. All 15 comparisons returned exact content equality:

| Candidate group | Source branch | Files checked | Result |
|---|---|---:|---|
| Secure pilot leads | `feat/secure-pilot-lead-capture` | 1 | Exact match |
| Portfolio records, payment methods, FK indexes | `feature/portfolio-intelligence` | 3 | Exact matches |
| Wellbeing, concerns, workspace activity, payment instructions and cheque support | `feature/category-logs-payments-concerns` | 8 | Exact matches |
| Subscription billing foundation and checkout | `feat/propertyos-subscription-mpesa-foundation` | 2 | Exact matches |

**Interpretation:** this proves the archive copies match the identified GitHub source-branch files. It does **not** prove those candidate files are byte-for-byte identical to the SQL originally applied to production, because the candidate timestamps differ from the production ledger timestamps and the original deployment artifacts are unavailable. The three missing applied sources remain unresolved:
- `20261123070653_add_private_identity_verification_requests.sql`
- `20261123072650_fix_property_concern_composite_foreign_keys.sql`
- `20261123073820_remove_identity_verification_requests.sql`

No candidate was moved into `supabase/migrations/`; no timestamps were rewritten; no production migration ledger or database object was changed. A full empty-database replay and production schema comparison remain mandatory.
