# PropertyOS AI — Company Launch Operations Pack

**Parent enterprise / initial operating identity:** Stariuxe Enterprises  
**Product:** PropertyOS AI — Kenya-first rental property operations software  
**Pilot model:** Invitation-only, with each landlord manually approved  
**Pricing decision:** Undecided; no public price, paid conversion or billing promise until approved  
**Document status:** Internal working document; not legal advice or evidence of completed registrations  
**Release posture:** Controlled landlord pilot only after all pilot gates pass  
**Production policy:** No production deployment, live payment activation, customer-data import, paid advertising, or public launch without the required separate approval.

## 1. Confirmed business decisions

The owner has selected the following launch direction:

- **Operating identity:** Stariuxe Enterprises will be the initial operating identity for PropertyOS AI.
- **Pilot access:** Invitation-only. The business will identify and manually approve a small first cohort of landlords. This is not permission to create accounts or collect customer information before the pilot gate passes.
- **Pricing:** Undecided. Keep pricing unpublished and do not charge, advertise a price, activate subscriptions or promise a free-to-paid conversion schedule until the owner approves a pricing model after reviewing pilot feedback and operating costs.

**Legal-entity safeguard:** The selection of Stariuxe Enterprises as the operating identity does not establish its legal form or automatically prove that it is the correct contracting party. Before signing contracts, issuing invoices, processing personal data or accepting money, confirm its legal status, registered details and tax position with the appropriate Kenyan authorities/advisers. Do not describe PropertyOS AI Limited as incorporated unless its BRS certificate confirms that fact. Keep the contracting party, invoice issuer, data-controller/processor identity, support contact and registered address consistent across all customer-facing documents.

## 2. Company identity and claims control

- Use **PropertyOS AI** as the product/brand name, operated under the **Stariuxe Enterprises** identity as selected by the owner, subject to the legal-entity verification above.
- Do not describe **PropertyOS AI Limited** as an incorporated company until the Business Registration Service certificate confirms the approved legal name and incorporation.
- Do not claim that M-Pesa collection, automated reminders, AI insights, customer counts, testimonials, certifications or security guarantees are live unless independently verified.
- Do not describe landlord rent recorded in customer workspaces as PropertyOS subscription revenue.
- Keep pricing unpublished while the pricing decision remains undecided.

## 3. Launch stages and non-negotiable gates

### Stage A — Internal readiness (no customer personal data)

Complete the following before inviting pilot landlords:

- [ ] Confirm Stariuxe Enterprises' legal form, registered details and authority to operate/contract.
- [ ] Confirm whether PropertyOS AI Limited has separately been incorporated; do not assume it has.
- [ ] Confirm ownership and access to the domain, GitHub repository, Vercel project and Supabase project.
- [ ] Name a technical owner, privacy contact, customer-support owner and incident decision-maker.
- [ ] Complete the security, privacy, support, backup/restore and incident runbooks.
- [ ] Verify production routes and monitoring without creating accounts or submitting customer information.
- [ ] Use synthetic test data only in isolated test environments.
- [ ] Establish a change log and approval record for every production change.
- [ ] Prepare a small invitation-only pilot cohort plan, invitation wording and manual approval process; do not send invitations until pilot approval.

### Stage B — Invitation-only controlled landlord pilot

The pilot gate is **not passed** until every item below is evidenced against the exact release candidate and production deployment:

- [ ] Approved secure enquiry flow is deployed to production.
- [ ] A consented synthetic enquiry is successfully submitted and persisted; duplicate, invalid, bot and service-failure paths are tested. Use a designated test identity and remove the test record under an approved retention process.
- [ ] Landlord signup, sign-in, sign-out, password reset and session expiry pass real browser tests.
- [ ] Landlord workspace creation and core property, unit, tenant, lease, rent-charge, manual-payment and maintenance workflows pass with synthetic records.
- [ ] Tenant and landlord access isolation is tested with at least two separate test identities and organisations.
- [ ] Critical RLS, server-action, API, authentication and secret-handling issues are resolved.
- [ ] Supabase leaked-password protection is enabled and the security advisor is re-run.
- [ ] Privacy notice, terms, controller/processor roles, lawful basis, data retention, data-subject requests, processor contracts, cross-border transfers and breach response are reviewed and approved.
- [ ] Applicable ODPC registration or exemption position is documented before personal data is processed.
- [ ] Support, complaint, incident escalation, data correction/deletion and pilot exit processes are ready.
- [ ] A named human owner signs the pilot acceptance record.
- [ ] Each pilot landlord is manually approved and receives clear scope, limitations, support and privacy information.

A successful homepage response or build alone never satisfies this gate. Invitation-only does not waive privacy, security or data-protection obligations.

### Stage C — Live rent collection (separate approval)

Do not activate live rent collection until all of the following are complete:

- [ ] Daraja sandbox STK push tests pass.
- [ ] Callback authenticity, signature/token validation and replay protection pass.
- [ ] Success, failure, cancellation, timeout, underpayment and overpayment scenarios pass.
- [ ] Duplicate callback and reused receipt-number scenarios are idempotent and reconciled safely.
- [ ] Payments after manual settlement and payment-to-rent-charge allocation are tested.
- [ ] Tenant credits and refunds/adjustments are accounted for correctly.
- [ ] Reconciliation reports match provider sandbox records and internal ledger entries.
- [ ] Live Daraja credentials and callback URL are reviewed by the authorised account owner without exposing secrets.
- [ ] Applicable payment, consumer, tax, privacy and contractual obligations are reviewed.
- [ ] The business owner gives explicit written approval for live-payment activation.

Sandbox success is not permission to process live funds.

## 4. Current known technical blockers (baseline 1 December 2026)

These are observations from the connected project review and must be refreshed before acting:

1. Secure enquiry capture PR #4 is open. Its exact-head preview and live Turnstile/site-verification plus persisted test-enquiry evidence are outstanding.
2. PR #28 is a temporary fail-closed change that removes a misleading client-only enquiry form. It remains open and must not be confused with a working enquiry backend.
3. PR #25 contains role-aware signup and tenant/landlord routing, but real authenticated end-to-end testing is outstanding.
4. PR #29 proposes tightening tenant payment visibility to a rent charge on that same tenant's lease. It is not merged or deployed; test cross-tenant and cross-organisation denial and staff access before release.
5. PR #26 contains payment, reconciliation and concerns functionality. It is not approved for live use; sandbox testing is outstanding.
6. Supabase reports leaked-password protection disabled (WARN), one RLS-enabled/no-policy informational finding for `public.pilot_leads`, 13 multiple-permissive-policy performance warnings and 36 unused-index informational findings.
7. Vercel production and preview build quota failures have previously blocked exact-commit previews. Do not bypass quotas by upgrading or spending without approval.
8. Website uptime checks have returned HTTP 429. Distinguish monitoring rate limits from actual user-facing downtime and verify from independent, non-invasive probes.

Do not automatically merge these PRs. Review each diff, exact head SHA, CI, preview and security evidence independently.

## 5. Invitation-only pilot onboarding and customer support

### Pilot admission

- Start with a deliberately small cohort. The owner has not yet approved a numeric cohort size; do not invent one.
- Build the candidate list through the owner's own lawful contacts and referrals; do not scrape or purchase personal data.
- Manually approve each landlord against a simple documented suitability and support-capacity check.
- Explain the pilot scope, supported workflows, limitations, support hours, data use and that pricing remains undecided.
- Do not promise that the pilot is permanently free or that future prices are fixed.
- Use a dedicated test/demo workspace first.
- Do not ask for national ID/passport numbers or documents unless a separately approved legal/security requirement is established.
- Collect only the minimum information necessary for the agreed workflow.
- Explain that payment instructions shown in the product are not proof of payment.
- Do not ask customers to send passwords, OTPs, API keys, bank credentials or full payment-card details to support.
- Do not invite landlords until the controlled-pilot gate is formally passed and the owner approves commencement.

### Support intake

Record only: ticket reference, date/time, affected feature, severity, non-sensitive description, steps to reproduce, app version/deployment SHA and resolution status. Avoid copying tenant names, phone numbers, lease documents, payment credentials or other unnecessary personal data into issue trackers.

Severity:
- **P0 — Critical:** suspected unauthorised access, cross-tenant disclosure, secret exposure, incorrect payment allocation or material data loss. Escalate immediately; suspend the affected feature through an approved incident procedure.
- **P1 — High:** core landlord workflow unavailable, incorrect rent balance, authentication failure affecting multiple users. Acknowledge promptly and provide a workaround only if safe.
- **P2 — Normal:** isolated usability issue or non-critical feature defect. Log, reproduce with synthetic data and schedule.
- **P3 — Low:** cosmetic issue or enhancement request. Add to product backlog.

Never promise a resolution time until the technical owner confirms it.

## 6. Security, privacy and incident response

- Enforce least privilege for GitHub, Vercel, Supabase and domain access; use individual accounts and MFA where available.
- Keep Supabase secret/service-role credentials, Daraja credentials, Turnstile secret and AI provider credentials server-side only. Never put secrets in browser bundles, source code, tickets, screenshots or logs.
- Treat a Supabase service-role/secret key as capable of bypassing RLS. Restrict its use to narrowly scoped server-side code with explicit authorization checks.
- Keep production and preview credentials separated where practical; do not use live payment credentials in preview.
- Require code review, CI, preview testing and a recorded approval before production changes.
- Maintain verified backups and test restoration before onboarding customer records.
- Define retention and deletion periods for enquiry records, accounts, tenancy records, payment records, support tickets, logs and backups. Do not delete financial/audit records without checking statutory retention requirements.
- Maintain a data inventory, processing-purpose register, processor/subprocessor list, access register and data-breach response procedure.
- On suspected breach: preserve evidence, restrict affected access through an approved incident action, notify the incident owner and privacy lead, assess scope and legal notification duties, communicate through approved channels, document decisions and complete remediation. Do not make unsupported claims that no data was affected.

## 7. Kenya company, tax and data-protection administration

The following are owner/legal/accounting actions; this document does not claim they are complete:

- [ ] Confirm Stariuxe Enterprises' legal form, registered name/details, ownership and authority to contract and operate the service.
- [ ] Confirm whether PropertyOS AI Limited has been incorporated. Obtain and verify the BRS certificate, official company search/director-shareholder details and approved legal name. If not incorporated, use accurate current legal-party wording and do not imply limited-company status.
- [ ] Confirm company and relevant director KRA PIN/tax registrations and obligations with KRA or a Kenyan tax adviser.
- [ ] Confirm Nairobi County business permit requirements for the actual operating premises and business activity.
- [ ] Confirm invoicing, eTIMS, VAT registration/charging, income tax, payroll and employer obligations as applicable to actual turnover, staffing and legal form.
- [ ] Obtain Kenyan legal advice on customer terms, service levels, cancellation/refunds, limitation of liability, landlord/tenant responsibilities, payment handling and dispute resolution.
- [ ] Determine whether the business is a data controller, data processor, or both for each processing activity.
- [ ] Obtain an ODPC registration determination. ODPC guidance identifies property management among sectors with mandatory registration regardless of turnover or employee count; confirm whether the actual SaaS activities and roles fall within that category. Do not assume a small pilot is automatically exempt.
- [ ] Complete privacy notice, data-processing agreement, subprocessor disclosures, cross-border transfer safeguards, retention schedule, data-subject request process and breach-response procedure.
- [ ] Assess whether a data protection impact assessment is required for the actual data and processing risks.

Official references:
- Kenya Data Protection Act, 2019: https://kenyalaw.org/akn/ke/act/2019/24/
- ODPC registration guidance: https://www.odpc.go.ke/wp-content/uploads/2024/02/ODPC-Guidance-Note-on-Registration-of-Data-Controllers-and-Data-Processors.pdf
- ODPC FAQs: https://odpc.go.ke/faqs/
- ODPC registration portal: https://cie.odpc.go.ke/Account/Register
- Business Registration Service information: https://www.doingbusinesskenya.go.ke/launch-your-business/
- KRA company PIN registration: https://www.kra.go.ke/business/companies-partnerships/companies-partnerships-pin-taxes/companies-partnerships-pin-registration/

## 8. Commercial readiness and pricing decision

**Pricing status: UNDECIDED — owner decision required after pilot learning.**

Until the owner approves a pricing model:
- Do not publish prices, activate subscriptions, charge pilot landlords or imply a fixed future price.
- Do not promise the pilot is permanently free; describe it as an invitation-only evaluation with commercial terms to be agreed before any paid service.
- Collect structured, non-sensitive feedback on value, feature usage and support effort during the pilot.
- Estimate actual cost per active landlord/property, including hosting, database, email, payment provider, support and compliance costs.
- Compare candidate pricing models only after understanding property/unit volumes, willingness to pay and support costs.
- Before paid conversion, document customer segment, plan limits, included support, monthly/annual billing, taxes, cancellation, refunds, failed-payment handling, trial duration, service availability, data export and account closure.
- Maintain a subscription ledger that separates company subscription revenue from rent paid to landlords.

No ads should be published or budget committed until the landing page, offer, claims, target audience, creative, conversion tracking, budget and spend approval are all confirmed.

## 9. Launch decision record

Record each decision with date, release commit/deployment ID, evidence links, decision-maker and result.

| Decision | Owner selection | Status |
|---|---|---|
| Initial operating identity | Stariuxe Enterprises | Selected; legal form/contracting authority to verify |
| Pilot access model | Invitation-only, manually approved | Selected; do not invite until pilot gate passes |
| Pricing | Undecided | No prices or paid conversion authorised |
| Internal readiness | — | Pending evidence |
| Controlled landlord pilot | — | NOT PASSED |
| Live rent collection | — | NOT APPROVED |
| Paid public launch | — | NOT APPROVED |

**Final rule:** If a requirement is not tested or supported by evidence, label it NOT VERIFIED. Do not turn an assumption into a PASS. No production deployment, live payment activation, customer-data import, PR merge or paid spend is authorised by this document.
