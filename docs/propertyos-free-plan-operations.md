# PropertyOS AI — Supabase Free Plan Operations and Onboarding Gates

**Status:** proposal / operational runbook only  
**Reviewed:** 2026-12-28  
**Project:** PropertyOS AI Supabase project `yxqhujnhsxbxjfvzoskv`  
**Policy:** remain on Supabase Free while validating a small, invitation-only pilot. This is not a declaration that the service is ready for production customer data.

## 1. Free-plan constraints to design around

Verify current quotas in the Supabase dashboard before each launch decision. The current public plan information lists:

- 500 MB database size per project.
- 2 GB fixed database disk; Free does not autoscale it.
- 1 GB file storage.
- 5 GB egress (and 5 GB cached egress).
- 50,000 monthly active users.
- No automatic daily database backups.
- Free projects can pause after seven days of insufficient activity.
- Up to two active Free projects per organisation.

The 500 MB database quota and 2 GB disk are different limits. Disk includes PostgreSQL files and write-ahead logs. Supabase documents that a Free database may enter read-only mode at 95% disk use; a full disk can stop PostgreSQL.

## 2. Resource policy

### Database
- Keep relational business records in PostgreSQL; do not store document/image bytes in table columns.
- Select only required columns; paginate tenant, property, lease, rent-charge and payment history.
- Avoid polling and repeated full-dashboard queries. Prefer bounded date windows and server-side aggregation.
- Review indexes against real query plans before adding or removing them. Never remove indexes solely because an advisor labels them unused.
- Do not delete financial/payment/audit history to save space. Any retention or archival policy needs a separately approved legal and product decision.
- Alert at 70% of the 500 MB database quota and 70% of the 2 GB disk; stop onboarding and investigate at 80%. Treat these as internal conservative thresholds, not Supabase platform limits.

### Storage and bandwidth
- Store uploaded documents in private Storage buckets with organisation-scoped access.
- Restrict accepted file types and sizes; avoid duplicate uploads and unnecessary image originals.
- Use signed URLs with short expiry where appropriate; never make tenant documents public.
- Track storage and egress monthly. At 70% of allowance, pause nonessential uploads and investigate traffic before accepting more users.

### Compute and inactivity
- Do not create artificial traffic just to defeat inactivity pausing.
- Check Supabase owner notifications and project status. A Free project may pause after a week of insufficient real activity; plan for manual resume and communicate that this is not a guaranteed always-on service.
- Do not promise production-grade uptime while relying on the Free plan.

## 3. Backup and recovery on Free

Free does not include automatic daily backups. Establish a manual, repeatable backup routine before any real customer data is accepted:

1. Use the Supabase CLI `supabase db dump` from a trusted, access-controlled workstation.
2. Store encrypted backup copies outside the Supabase project (separate storage/account).
3. Back up Storage objects separately; a database dump contains Storage metadata, not the file contents.
4. Record the backup timestamp, project ref, CLI version, dump size and completion status. Never put credentials or dump contents in Git.
5. Periodically restore into an isolated, disposable PostgreSQL/Supabase environment and verify key tables, relationships and application reads.
6. Keep at least two independent encrypted copies and document who can access them.
7. Do not restore over the live PropertyOS project during a test.

Until a successful restore drill is recorded, backups are not considered verified.

## 4. Query and application design

- Use server-side pagination for lists and history.
- Bound date-range reports and aggregate totals in SQL rather than downloading all rows.
- Avoid continuous Realtime subscriptions where a normal refresh is sufficient.
- Avoid high-frequency client polling; refresh on navigation or at a sensible interval.
- Keep Edge Function execution and outbound requests bounded; do not retry indefinitely.
- Do not log passwords, access tokens, service-role credentials, payment secrets, full tenant documents or unnecessary personal data.
- Keep payment state changes server-authoritative and idempotent; never trade payment integrity for lower database usage.

## 5. Current observed baseline

A read-only check on 2026-12-28 reported approximately 13 MB of PostgreSQL database size. This is a point-in-time observation, not a full usage report. Storage, egress, disk, MAU and function usage must be checked in Supabase Usage before pilot expansion.

The project was reported ACTIVE_HEALTHY on PostgreSQL 17.11 in eu-west-1. The organisation is on the Free plan.

## 6. Mandatory onboarding release gates

Do not onboard real tenant/property records until all applicable gates below are evidenced:

- [ ] Recover the exact SQL source for all three missing applied production migrations; do not reconstruct and pretend authenticity.
- [ ] Reconcile the complete production migration ledger and replay the full chain in a disposable environment from empty state.
- [ ] Review and test organization/tenant isolation against real Supabase Auth and RLS using at least two synthetic organizations.
- [ ] Remove unsafe authenticated self-provisioning and verify invitation-only landlord provisioning.
- [ ] Verify role boundaries, especially caretaker, accountant, landlord and tenant.
- [ ] Complete payment write-authorization and concurrency tests; keep live payments disabled until separately approved.
- [ ] Enable leaked-password protection and verify password, magic-link and reset flows using controlled test accounts.
- [ ] Verify email sender, redirect allowlists and invitation/reset email delivery.
- [ ] Complete desktop/mobile browser acceptance and authenticated landlord/tenant workflows.
- [ ] Complete a backup and restore drill, including Storage files.
- [ ] Review privacy notice, controller identity/contact, retention/deletion procedures and applicable Kenyan data-protection obligations.
- [ ] Confirm monitoring, incident response, support ownership and the Free-plan inactivity/availability limitation.

## 7. Explicitly out of scope

This runbook does not authorize or perform production schema changes, migration repair/replay, RLS or Auth setting changes, Vercel environment edits, secret rotation, production deployments, customer invitations, live payment activation, or data deletion.

## 8. Launch posture

The Free plan is suitable for continued development and a tightly controlled, synthetic-data pilot. It is not a reliable long-term foundation for a service that paying landlords and tenants depend on continuously because of inactivity pausing and the lack of automatic daily backups. Reassess the plan before accepting ongoing customer reliance or real tenant data.
