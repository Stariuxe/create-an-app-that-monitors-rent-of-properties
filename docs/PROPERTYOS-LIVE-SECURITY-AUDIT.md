# PropertyOS AI — live security audit (read-only)

**Observed:** 2026-12-13  
**Supabase project:** `yxqhujnhsxbxjfvzoskv`  
**Mode:** read-only catalog, RLS, privilege, and advisor queries. No production DDL,
Auth settings, secrets, or customer rows were changed.

## Confirmed live database findings

### Workspace self-provisioning is currently possible for authenticated users

The live database reports these privileges for `authenticated`:

| Capability | Live result |
|---|---|
| Insert into `public.organizations` | Allowed |
| Insert into `public.organization_members` | Allowed |
| Update/delete `public.organization_members` | Allowed |
| Execute `public.create_workspace_for_current_user(text)` | Allowed |
| Insert/update `public.payments` | Allowed |

The live RLS policies include:
- `Authenticated users can create their own organization`, allowing an
  authenticated user to insert an organization with their own user ID as
  `created_by`.
- `Organization creators can add themselves as landlord`, allowing that
  creator to insert their own landlord membership.
- `Staff manage payments` with `FOR ALL`, which grants broad payment writes
  to users accepted by the staff helper.
- `Tenants create pending payments`, which permits tenant pending claims.

This means that hiding the signup page and removing automatic workspace
creation from the callback are not sufficient by themselves. The database
must also remove direct self-provisioning policies/privileges and restrict
payment writes.

### Staff helper

The live `private.is_org_staff(uuid)` function includes
`landlord`, `property_manager`, `accountant`, `caretaker`, and
`platform_admin`. The live membership table currently returned one landlord
membership and no caretaker membership, so caretaker access is a potential
role-escalation path if a caretaker membership is added—not evidence of an
existing caretaker account.

### Supabase security advisor

- `auth_leaked_password_protection`: WARN — leaked-password protection is
  disabled. This requires a Supabase Auth configuration change.
- `rls_enabled_no_policy`: INFO — `public.pilot_leads` has RLS enabled but no
  policies. This is currently fail-closed for client roles and should remain
  private unless a specific access policy is designed.

## Code changes prepared in the release branch

The proposed migration and application changes:
- Remove authenticated direct organization creation and self-membership
  insertion.
- Revoke client execution of the workspace-creation RPC and its private
  implementation.
- Provide a separate service-role-only, idempotent landlord provisioning RPC
  that requires an Auth invitation carrying the landlord-specific metadata.
- Require an existing organization membership or an exact tenant record link
  before workspace access.
- Remove caretaker from broad staff authorization.
- Make payment reads tenant/lease/charge scoped and staff scoped.
- Revoke direct client payment insert/update/delete privileges.
- Move M-Pesa pending payment creation to a server-only service-role path.
- Restrict manual payment writes to staff-checked database RPCs.
- Reserve pending M-Pesa claims before allowing manual cash/bank payments.
- Recheck the unreserved balance when an M-Pesa callback confirms.

These changes are in a draft pull request only. They have **not** been applied
to production.

## Required before customer data

1. Reconcile and replay the complete 33-version production migration history
   in a disposable database; see
   [PROPERTYOS-MIGRATION-RECONCILIATION.md](PROPERTYOS-MIGRATION-RECONCILIATION.md).
2. Apply the reviewed migration to a dedicated test Supabase project and run
   authenticated tests for landlord, property manager, accountant, caretaker,
   tenant, and cross-organization access.
3. Disable public Auth signups and enable leaked-password protection in the
   Supabase Auth settings.
4. Test the allowlisted landlord invitation page and tenant invitation flow
   using a verified test SMTP sender and test mailboxes.
5. Verify payment write paths, callback idempotency, balance reservation, and
   failed/reconciliation-required callback handling in sandbox.
6. Complete backup/restore, monitoring, incident response, retention, and
   privacy/legal review.

## Live payment and date anomaly requiring owner reconciliation

A read-only query found one pending M-Pesa payment of KES 26,000, created
2026-11-19, against a KES 26,000 unpaid rent charge. The linked charge has a
billing period of `2537-02-01` and due date `4363-05-31`, despite being
created in November 2026. No customer names, email addresses, or payment
identifiers are recorded here.

This appears to be malformed test or operator-entered date data, but its
meaning cannot be assumed. Do not alter the payment, mark it failed, or change
the charge dates until the owner checks the Daraja sandbox/provider record and
confirms the intended billing period and due date.

The release migration adds a date-validation trigger that runs only when
a rent charge is inserted or its `billing_period`/`due_date` fields change.
It does not block unrelated payment/status updates to the existing malformed
row, so a legitimate pending payment can still be reconciled and settled.
New rent charges and date-field edits must use a plausible billing period and
a due date within the billing month or following month.

## Performance and health advisor

The read-only advisor query returned:
- 36 `unused_index` INFO findings. With little production traffic, this is not
  evidence that the indexes should be dropped; retain them until workload data
  and query plans justify a reviewed change.
- 13 `multiple_permissive_policies` WARN findings across tenant/staff
  operations. These are separate role scopes that should be reviewed and
  consolidated where practical after the access matrix is tested. The proposed
  payment migration removes the broad payment write policy and tenant pending
  insert policy.
- The health advisor returned no lints.

Do not remove indexes or rewrite unrelated RLS policies solely to clear these
advisories without measured query plans and regression tests.

## Release decision

The live database remains exposed to the policies and grants above until a
reviewed migration is applied. Do not accept real customer data or describe
production as customer-ready before the full migration chain and all access
tests pass.


## Read-only recheck — 2026-12-16

The current live Supabase project status is `ACTIVE_HEALTHY` on PostgreSQL
17.11. The production migration ledger now contains **35 applied versions**;
the two later subscription migrations are `20261213123305
add_subscription_billing_foundation` and `20261213123404
add_subscription_customer_checkout`. The older 33-version references in this
audit describe the 2026-12-13 snapshot only. See the migration reconciliation
document for the refreshed ledger and the still-open clean-replay blocker.

The current Supabase issue check reports no critical-severity findings. It
continues to report one leaked-password-protection warning and 13
multiple-permissive-policy warnings. No production policy, Auth setting,
secret, migration, or customer row was changed during this recheck.

**Plan constraint:** Supabase's current Password Security documentation says
leaked-password protection is available on the Pro plan and above. If this
project is on the Free plan, enabling that control requires a plan upgrade;
do not initiate a paid upgrade without the owner's explicit approval. The
setting is not exposed through the connected read-only Supabase tools, so it
remains an owner-side configuration gate. See
https://supabase.com/docs/guides/auth/password-security.

The hardening branch now has successful CI run **#378** for the latest
migration-ledger documentation commit. This is still isolated CI evidence,
not a production migration or a tenant-isolation test against a disposable
Supabase instance.
