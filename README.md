# PropertyOS AI — Cinematic Website

A responsive cinematic marketing website for PropertyOS AI, a Kenya-first property-management platform in development.

## Experience
- Architectural hero scene built with CSS (no WebGL dependency).
- Editorial product story, dashboard concept preview, feature overview and workflow.
- Pilot enquiry form with server-side validation, Cloudflare Turnstile verification, explicit consent, and private database storage.
- FAQ accordion and responsive navigation.
- Reduced-motion support and semantic HTML.

## Stack
- Next.js 15
- React 19
- TypeScript
- CSS

## Run locally
```bash
npm install
npm run dev
```
Open http://localhost:3000.

## Production readiness
1. Turnstile site and secret variable names `NEXT_2_TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY_12_` are present in Vercel Production and Preview. The code supports these names; values and live Siteverify are not verified. Several older/alternate Turnstile variable-name variants also remain; do not delete them without checking every consumer.
2. `SUPABASE_SERVICE_ROLE_KEY` is present by name in Vercel Production and Preview. Its value was not read; confirm it matches the connected Supabase project before enabling server-side pilot enquiry insertion. Keep it server-only and never use a `NEXT_PUBLIC_` prefix.
3. `MPESA_CONSUMER_KEY`, `MPESA_CONSUMER_SECRET`, and `MPESA_PASSKEY` are present by name in Vercel Production and Preview. Their values were not read; verify `MPESA_ENVIRONMENT=sandbox` and confirm sandbox credentials before testing. No live payment execution is approved.
4. After a preview built from the exact current PR head is available, test a real pilot enquiry and verify it appears in `public.pilot_leads`.
5. Add a real privacy notice, terms and company contact details.
6. Replace sample dashboard values with verified product data only when the product backend is ready. Current values are illustrative.
7. Confirm feature availability before publishing. Tenant portal, M-Pesa, automated reminders and AI insights are not yet fully verified as production-ready.
8. Verify the legal company name after BRS registration. PropertyOS AI Limited remains a proposed company name pending registration.
9. Add analytics only with appropriate privacy and consent configuration.
10. Run accessibility, mobile, browser and production build checks before deployment.

## Brand
**PropertyOS AI**  
**Every Property. Under Control.**  
Nairobi, Kenya.

## Installable website (PWA)
- The public marketing site can be installed from supported browsers using the Install app action or browser menu.
- The service worker caches only the public home page and public static assets for a basic offline fallback.
- API, login, dashboard, account and other user-specific routes are excluded from service-worker caching.
- This is an installable web app, not a native Android APK or iOS App Store application.

## Security and performance baseline
- Global HSTS, CSP, frame, MIME-sniffing, referrer and permissions headers are configured in `next.config.ts`.
- Next.js response compression is enabled; static assets use browser cache-first behavior via the service worker.
- Never put Supabase service-role keys, OpenAI keys, M-Pesa credentials or encryption keys in client-side code.
- Supabase database/storage encryption at rest and TLS are platform-level controls; verify the current project configuration and use RLS for tenant/property-level authorization before storing live customer data.
- The CSP is a baseline and must be tested against every production integration before tightening further.
- Run `npm run build` and browser checks after each security-header or PWA change.

## Pilot enquiry capture
- The homepage form posts to `/api/pilot-interest`.
- Cloudflare Turnstile is required and verified server-side, with the hostname checked against the request origin.
- The database table `public.pilot_leads` stores the normalized email, consent timestamp/version, source and creation timestamp only.
- RLS is enabled and direct `anon` / `authenticated` table privileges are revoked. The API uses a server-only Supabase service key after challenge verification.
- Environment-variable names are present, but secret values and the live Turnstile/database round trip have not been verified. Keep pilot collection closed until the exact-head preview passes an end-to-end test.
- Never add the Supabase service-role/secret key to a `NEXT_PUBLIC_*` variable or client component.
