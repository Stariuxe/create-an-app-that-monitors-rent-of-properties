# PropertyOS AI — invitation-only landlord pilot operations

This workflow is for Stariuxe administrators provisioning a small, invitation-only
landlord pilot. It does not create public self-service workspaces.

## Disabled by default

The admin page and API remain unavailable until
`PROPERTYOS_PILOT_ADMIN_EMAILS` contains at least one verified administrator
email. Do not populate this allowlist until the email sender, redirect URL,
preview deployment, and isolated Supabase tests have been verified.

## Required server environment

Configure these only in the appropriate Vercel server environment. Never use a
`NEXT_PUBLIC_` prefix for a service-role key.

| Variable | Purpose |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Supabase project URL |
| `SUPABASE_SERVICE_ROLE_KEY` or `SUPABASE_SECRET_KEY` | Server-only Supabase Admin API and provisioning RPC access |
| `PROPERTYOS_PILOT_ADMIN_EMAILS` | Comma-separated exact email allowlist for the internal pilot administrator page |
| `PROPERTYOS_AUTH_REDIRECT_URL` | Optional HTTPS callback URL; defaults to `https://propertyosai.cc.cd/auth/callback?next=%2Fauth%2Fcomplete` |

The redirect must use HTTPS and the `/auth/callback` path. The corresponding
host must be present in Supabase Auth's allowed redirect URLs.

## Supabase Auth configuration still required

1. Configure a verified SMTP sender/domain for Supabase Auth invitation emails.
2. Set the correct Site URL and allowed redirect URLs for the preview and
   production domains.
3. Disable public signups in Supabase Auth before accepting pilot users.
4. Verify leaked-password protection and the applicable password policy.
5. Test invitation delivery, link expiry, callback, session creation, sign-out,
   password reset, and repeated invitation recovery with test accounts.
6. Confirm the live project migration history is reconciled before applying the
   service-role-only provisioning RPC.

## Provisioning flow

1. A verified administrator on the allowlist opens `/admin/pilot`.
2. The form sends a same-origin POST to
   `/api/admin/pilot/invite-landlord`.
3. The server verifies the administrator session and exact email allowlist.
4. It finds or creates an Auth invitation. Existing non-invited accounts are
   rejected for manual review; tenant-record emails must be invited from the
   tenant's property workspace instead.
5. A service-role-only database function checks `auth.users.invited_at`,
   creates the organization and landlord membership in one transaction, and
   returns the existing organization on a safe retry.
6. The invited landlord follows the email link. Auth completion requires the
   already-provisioned membership before workspace access.

The route does not send invitations until an administrator deliberately submits
the form. Repeated requests are designed to recover an existing invitation and
reuse the same landlord workspace rather than create duplicates.

## Operational safety

- Do not paste service-role keys into browser code, client-side environment
  variables, GitHub files, issue comments, or support messages.
- Do not invite real customers from an unverified preview.
- Do not use real tenant/property records for QA.
- Do not enable live payments. M-Pesa remains sandbox-only.
- Record the administrator, invitee, workspace, and outcome in the approved
  operational audit process.
- If invitation provisioning returns a retryable error, retry the same exact
  email and workspace name. Do not create a second Auth user manually.
