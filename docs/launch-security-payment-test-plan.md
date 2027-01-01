# PropertyOS AI — Security and payment-integrity test plan

Status: preparation only. This document does not authorize or perform production database changes.

## Why this gate exists

The open launch issues identify two database-level risks that must be resolved before an invitation-only pilot:

- [Issue #36](https://github.com/Stariuxe/create-an-app-that-monitors-rent-of-properties/issues/36): financial portfolio and wellbeing records use a broad staff helper that includes caretakers, although the corresponding application actions admit a narrower set of roles.
- [Issue #41](https://github.com/Stariuxe/create-an-app-that-monitors-rent-of-properties/issues/41): tenant and organization isolation has not yet been proven with direct Supabase requests; payment claim amounts must also be bounded at the database/RPC layer, including concurrent submissions.

## Repository evidence and implementation constraint

The current repository migration directory contains six migrations, but no baseline schema migration defining all relevant tables, membership relations, role columns, constraints, or existing RLS policies. A safe migration cannot be authored from the application UI or issue descriptions alone.

Before changing SQL, obtain and review the canonical schema from the intended isolated Supabase branch/project. Do not apply experimental SQL to production.

## Workstream A — financial-record authorization

### Required behavior

- landlord, property_manager, accountant, and platform_admin may access financial portfolio records only within their own organization, subject to the intended product permissions.
- caretaker must be denied access to financial portfolio records and wellbeing reports.
- Caretaker operational maintenance permissions must remain intact.
- A user from another organization must be denied regardless of whether they know a record UUID.

### Implementation checks

1. Inspect the actual organization-membership relation and the existing private.is_org_staff definition.
2. Add a narrowly scoped helper only after confirming the exact membership and role schema. Keep a fixed, safe search_path and appropriate function privileges.
3. Review every SELECT, INSERT, UPDATE, and DELETE policy on property_portfolio_records.
4. Review the property_wellbeing_reports policy, including both USING and WITH CHECK.
5. Preserve property-to-organization consistency checks and creator restrictions.
6. Confirm no other financial table relies on the broad helper unintentionally.

### Role matrix

| Test identity | Same-organization financial records | Other-organization records |
|---|---:|---:|
| Landlord | Allow | Deny |
| Property manager | Allow | Deny |
| Accountant | Allow | Deny |
| Platform admin | Verify explicit intended global/org scope | Verify explicit intended global/org scope |
| Caretaker | Deny | Deny |
| Unauthenticated | Deny | Deny |

Platform-admin scope must be confirmed against the actual product policy before asserting global access.

## Workstream B — tenant isolation

Use synthetic tenants, landlords, properties, leases, rent charges, payment instructions, payment reports, and maintenance requests in an isolated Supabase environment.

- Tenant A can read only Tenant A's own tenant row, active leases, rent charges, payment instructions, payment reports, and maintenance requests.
- Tenant A cannot read, insert, update, or delete Tenant B's records by supplying known UUIDs.
- Landlord/Property Manager A can access only their own organization and properties.
- Accountant and caretaker access must match the approved role matrix.
- Maintenance requests must be tied to an active lease and the matching unit/property.
- Exercise direct Supabase REST requests as well as application server actions; UI hiding is not an authorization control.

## Workstream C — payment-claim integrity

Tenant-submitted payment reports must remain claims, not confirmed payments.

- Tenant-created claims must be pending and linked to that tenant's own active lease and rent charge.
- Tenants must not set recorded_by, paid_at, or a confirmed/reversed status.
- The database/RPC must reject a claim whose amount exceeds the remaining balance after paid amounts and existing pending claims.
- Concurrent submissions must serialize against the same rent-charge row (or use an equivalently safe atomic design) so two individually valid requests cannot jointly over-claim.
- Landlord-recorded payments must follow a separate, authorized path and must not be blocked by tenant-claim rules.
- M-Pesa remains sandbox-only; no live payment credentials, prompts, or charges are part of this test.

### Payment test cases

1. Claim equal to remaining balance: accepted as pending.
2. Claim greater than remaining balance: rejected.
3. Two concurrent claims whose sum exceeds remaining balance: at most the valid total is accepted.
4. Tenant A submits against Tenant B's rent charge: rejected.
5. Tenant attempts to set a confirmed status or paid timestamp: rejected.
6. Duplicate request/retry: does not create duplicate claims or exceed the remaining balance.
7. Authorized landlord payment recording: works through its separate path.
8. Cross-organization direct REST insert/update: rejected.

## Required evidence before closing the launch gates

- Reviewed SQL migration against the actual isolated schema.
- Automated SQL/RLS role-matrix tests with synthetic identities.
- Direct REST authorization tests for cross-tenant and cross-organization access.
- Concurrent payment-claim test proving the balance ceiling.
- Build/test logs and migration diff reviewed.
- No production data or policies changed during preparation.

## Release safeguards

- Do not create a billable Supabase branch or upgrade a plan without explicit cost approval.
- Do not run tests using real tenants or production records.
- Do not enable live payments.
- Do not merge or deploy without the user's separate approval.
