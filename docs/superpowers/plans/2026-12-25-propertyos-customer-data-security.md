# PropertyOS Customer-Data Security Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Make PropertyOS safe for a controlled landlord/tenant pilot by proving tenant isolation, restricting workspace provisioning and payment writes, and tightening the public application security boundary.

**Architecture:** Keep changes in a reviewable feature branch and validate database behavior against disposable PostgreSQL fixtures. Recover the exact production migration history before preparing any migration for live Supabase. Keep production data, secrets, and deployment untouched until the complete test matrix passes and the owner explicitly approves release.

**Tech Stack:** Next.js 15, TypeScript, Supabase Auth/PostgreSQL/RLS, GitHub Actions, disposable PostgreSQL integration tests.

**Spec:** PropertyOS invitation-only pilot and customer-data security requirements in the project handover and README.

## Global Constraints

- Never run DDL, DML, migration repair, or supabase db push against the live Supabase project during this plan.
- Never expose or copy service-role keys, access tokens, passwords, tenant records, or other secrets into source, logs, issues, or chat.
- Do not enable public self-registration or public workspace provisioning; landlord onboarding remains invitation-only.
- Every tenant-facing read/write must be scoped to the authenticated user, tenant, lease, and organization.
- Caretaker access must be explicit and least-privilege; do not inherit landlord/accountant permissions.
- Payment writes must remain atomic, idempotent, organization-scoped, and protected from overpayment and replay.
- Preview deployments must not access production data or production secrets.
- No real tenant data, real M-Pesa transactions, or paid infrastructure changes during QA.
- Any migration must replay in order on a disposable database and pass schema-diff and role-matrix checks before release approval.

## Review Focus

- Cross-organization identifiers supplied by a signed-in user must never disclose or mutate another organization's records; add negative tests for every sensitive table/RPC.
- Tenant accounts must not gain landlord, caretaker, or other tenant access by changing request parameters or stale metadata; test role and membership changes.
- An invitation must be verified server-side and provisioning must be idempotent; test missing, expired, wrong-role, replayed, and already-provisioned invitations.
- Concurrent and duplicate payment submissions must not over-claim a rent charge or confirm a payment twice; test races and replay.
- Authentication outages, missing configuration, and preview environments must fail closed without leaking internal details or customer data; test middleware and route behavior.

---

### Task 1: Recover and verify migration provenance

**Files:**
- Review: supabase/migrations/**
- Review: production migration ledger (read-only)
- Create: docs/security/migration-provenance.md
- Test: disposable PostgreSQL migration replay and schema comparison workflow

**Interfaces:**
- Consumes: the ordered production migration ledger and all corresponding source migration files.
- Produces: a verified, ordered migration chain and a documented list of any unrecovered source migrations.

- [ ] Compare every production migration version/name with repository migration files.
- [ ] Recover the three missing source migrations from trusted repository history or backups; do not reconstruct them from schema guesses.
- [ ] Replay the complete ordered chain on a disposable PostgreSQL database.
- [ ] Compare the replayed schema with a read-only production schema inventory.
- [ ] Record unresolved drift and stop if any source migration cannot be authenticated.

Expected: every production migration has an exact source file or is explicitly recorded as unrecovered; replay succeeds without modifying production.

### Task 2: Prove organization and role isolation

**Files:**
- Review: supabase/migrations/**
- Review: tests/sql/**
- Create/modify: SQL role-matrix fixtures and assertions under tests/sql/

**Interfaces:**
- Consumes: verified schema from Task 1.
- Produces: executable tests for landlord, property manager, accountant, caretaker, tenant, anonymous, and service-role permissions.

- [ ] Add failing tests for cross-organization reads and writes on properties, tenants, leases, rent charges, payments, and documents.
- [ ] Add failing tests for tenant-to-tenant access and mismatched tenant/lease/payment foreign keys.
- [ ] Add failing tests proving caretaker cannot invoke landlord-only financial or workspace-management operations.
- [ ] Run the tests against disposable PostgreSQL and verify expected denials.
- [ ] Implement only the minimum policy/function changes needed to pass.
- [ ] Re-run the full role matrix and existing payment concurrency suite.

Expected: all unauthorized operations are denied and all intended least-privilege operations still work.

### Task 3: Close invitation and payment privilege gaps

**Files:**
- Review: middleware.ts
- Review: server-side auth and workspace provisioning routes/actions
- Review: supabase/migrations/**
- Modify: focused tests and migrations only after Tasks 1–2 pass

**Interfaces:**
- Consumes: role matrix and verified migration chain.
- Produces: server-verified, idempotent invitation provisioning and strictly scoped payment RPCs.

- [ ] Add failing tests proving authenticated users cannot self-provision workspaces or create memberships directly.
- [ ] Test invitation missing/expired/wrong-role/replay and idempotent retry cases.
- [ ] Add failing tests proving direct payment table writes are denied and RPCs reject wrong organization, wrong tenant, invalid amount, duplicate reference, and replay.
- [ ] Implement least-privilege grants and server-side checks in a new ordered migration.
- [ ] Run the disposable PostgreSQL security and concurrency suites.

Expected: only a trusted invitation workflow provisions a landlord workspace; only authorized and validated payment paths mutate rent balances.

### Task 4: Harden web boundary and operational safeguards

**Files:**
- Review: next.config.ts
- Review: middleware.ts
- Review: app/api/**
- Modify: targeted security-header and route tests

**Interfaces:**
- Consumes: current Next.js route and auth patterns.
- Produces: tested security headers, safe error behavior, and preview isolation.

- [ ] Add tests for HSTS, CSP, frame denial, MIME protection, referrer policy, and cache controls on sensitive responses.
- [ ] Inventory actual inline scripts/styles and integrations before changing CSP; do not break auth or payment flows blindly.
- [ ] Test missing Supabase configuration and Auth outage behavior for protected routes.
- [ ] Verify preview routes and APIs cannot access production data or secrets.
- [ ] Add tests that health endpoints disclose no environment values or customer data.

Expected: security headers are present, private routes fail closed, and preview cannot reach production-backed APIs.

### Task 5: Customer journey and release gate

**Files:**
- Review: existing Playwright/browser workflows
- Modify: browser tests and docs/security/pilot-release-gate.md

**Interfaces:**
- Consumes: tested auth, role, database, and web-boundary behavior.
- Produces: an auditable pilot release checklist.

- [ ] Test invitation acceptance, login, logout, password reset email flow, and expired/replayed reset links against an isolated Supabase Auth project.
- [ ] Test landlord onboarding, property creation, tenant invitation/linking, rent charge visibility, and payment recording with synthetic data.
- [ ] Test two independent organizations concurrently and prove there is no cross-tenant data leakage.
- [ ] Run mobile and desktop browser suites, dependency audit, TypeScript check, production build, and database tests.
- [ ] Document backup/restore verification, MFA requirements, leaked-password protection, SMTP configuration, rate limiting, Cloudflare WAF/rules, monitoring, and incident-response ownership.
- [ ] Keep release blocked until all critical gates have evidence and the owner approves deployment.

Expected: an evidence-backed pilot release checklist; no production deployment or live customer-data onboarding is performed by this plan.

## Release decision

A passing build or browser smoke test alone is not sufficient. The pilot may open only after migration provenance, tenant isolation, invitation control, payment integrity, Auth email flows, backup/restore, and operational security checks are evidenced. Production migration/deployment is a separate explicitly approved action.
