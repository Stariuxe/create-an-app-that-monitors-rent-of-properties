import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const read = (path) => {
  assert.ok(existsSync(path), `Missing expected feature file: ${path}`);
  return readFileSync(path, "utf8");
};

test("core public, account, workspace and tenant routes exist", () => {
  const routes = [
    "app/page.tsx",
    "app/login/page.tsx",
    "app/signup/page.tsx",
    "app/forgot-password/page.tsx",
    "app/update-password/page.tsx",
    "app/dashboard/page.tsx",
    "app/dashboard/operations/page.tsx",
    "app/dashboard/portfolio/page.tsx",
    "app/dashboard/wellbeing/page.tsx",
    "app/dashboard/settings/page.tsx",
    "app/tenant-portal/page.tsx",
    "app/business-tools/page.tsx",
    "app/business-tools/email-signatures/page.tsx",
    "app/privacy/page.tsx",
    "app/terms/page.tsx",
    "app/api/health/route.ts",
    "app/api/assistant/route.ts",
    "app/api/payments/mpesa/callback/[token]/route.ts",
    "app/auth/callback/route.ts",
    "app/auth/complete/route.ts",
  ];
  for (const route of routes) assert.ok(existsSync(route), `Route missing: ${route}`);
});

test("middleware protects landlord, business-tool and tenant workspaces", () => {
  const middleware = read("middleware.ts");
  for (const route of ["/dashboard", "/business-tools", "/tenant-portal"]) {
    assert.ok(middleware.includes(`path.startsWith("${route}")`), `Missing protected route: ${route}`);
    assert.ok(middleware.includes(`"${route}/:path*"`), `Missing matcher for: ${route}`);
  }
  assert.match(middleware, /auth\.getClaims\(\)/);
  assert.match(middleware, /Fail closed|auth_unavailable/);
});

test("login supports password signup/sign-in, persisted sessions and email sign-in links", () => {
  const login = read("app/login/login-form.tsx");
  for (const method of ["signUp", "signInWithPassword", "getSession", "signInWithOtp"]) {
    assert.ok(login.includes(`auth.${method}`), `Missing auth flow: ${method}`);
  }
  assert.match(login, /Show password|Hide password/);
  assert.match(login, /window\.location\.(assign|replace)/);
});

test("password recovery has request and authenticated update flows", () => {
  const forgot = read("app/forgot-password/page.tsx");
  const update = read("app/update-password/page.tsx");
  assert.match(forgot, /resetPasswordForEmail/);
  assert.match(forgot, /\/auth\/callback\?next=\/update-password/);
  assert.match(update, /PASSWORD_RECOVERY/);
  assert.match(update, /auth\.updateUser\(\{\s*password\s*\}\)/);
  assert.match(update, /password!==confirm|password !== confirm/);
});

test("auth completion routes verified tenants separately and prevents cached auth redirects", () => {
  const complete = read("app/auth/complete/route.ts");
  assert.match(complete, /auth\.getUser\(\)/);
  assert.match(complete, /roles\.includes\("tenant"\)/);
  assert.match(complete, /auth_user_id/);
  assert.match(complete, /create_workspace_for_current_user/);
  assert.match(complete, /private, no-store/);
});

test("tenant portal binds data access to the verified tenant identity and active leases", () => {
  const portal = read("app/tenant-portal/page.tsx");
  assert.match(portal, /auth\.getUser\(\)/);
  assert.match(portal, /eq\("auth_user_id", user\.id\)/);
  assert.match(portal, /in\("tenant_id", tenantIds\)/);
  assert.match(portal, /eq\("status", "active"\)/);
  assert.match(portal, /signOut/);
});

test("landlord operations expose property, unit, tenant, lease, rent and sandbox-payment actions", () => {
  const actions = read("app/dashboard/operations/actions.ts");
  for (const action of ["addProperty", "addUnit", "addTenant", "addLease", "addRentCharge", "startMpesaSandboxPayment"]) {
    assert.match(actions, new RegExp(`export async function ${action}\\b`), `Missing action: ${action}`);
  }
  assert.match(actions, /auth\.getClaims\(\)/);
  assert.match(actions, /SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY/);
});

test("portfolio intelligence supports validated financial records and status updates", () => {
  const actions = read("app/dashboard/portfolio/actions.ts");
  assert.match(actions, /export async function addPortfolioRecord/);
  assert.match(actions, /export async function updatePortfolioRecordStatus/);
  assert.match(actions, /landlord.*property_manager.*accountant|landlord", "property_manager", "accountant/);
  assert.match(actions, /allowedTypes/);
  assert.match(actions, /allowedStatuses/);
});

test("property wellbeing supports maintenance, repair payments and report delivery", () => {
  const actions = read("app/dashboard/wellbeing/actions.ts");
  for (const action of ["addMaintenanceRequest", "updateMaintenancePayment", "saveWellbeingReport", "sendWellbeingReport"]) {
    assert.match(actions, new RegExp(`export async function ${action}\\b`), `Missing action: ${action}`);
  }
  assert.match(actions, /escapeHtml/);
  assert.match(actions, /api\.resend\.com\/emails/);
  assert.match(actions, /amountPaid > Number\(finalCost\)/);
});

test("M-Pesa callback verifies its secret token and reconciles through the database RPC", () => {
  const callback = read("app/api/payments/mpesa/callback/[token]/route.ts");
  assert.match(callback, /timingSafeEqual/);
  assert.match(callback, /MPESA_CALLBACK_TOKEN/);
  assert.match(callback, /confirm_mpesa_sandbox_payment/);
  assert.match(callback, /paidAmount/);
  assert.match(callback, /payment\.status !== "pending"/);
});

test("AI navigation endpoint validates origin, bounds input and handles missing gateway configuration", () => {
  const assistant = read("app/api/assistant/route.ts");
  assert.match(assistant, /new URL\(origin\)\.host !== host/);
  assert.match(assistant, /rawBody\.length > 24000/);
  assert.match(assistant, /input\.slice\(-10\)/);
  assert.match(assistant, /row\.content\.trim\(\)\.slice\(0, 1800\)/);
  assert.match(assistant, /status: 503/);
  assert.match(assistant, /max_tokens: 500/);
});

test("PWA install and offline caching exclude private and authenticated pages", () => {
  const register = read("components/pwa-register.tsx");
  const install = read("components/install-app-button.tsx");
  const worker = read("public/sw.js");
  assert.match(register, /serviceWorker\.register\("\/sw\.js"/);
  assert.match(install, /beforeinstallprompt/);
  assert.match(worker, /url\.pathname\.startsWith\("\/api\/"\)/);
  assert.match(worker, /url\.pathname\.startsWith\("\/login"\)/);
  assert.match(worker, /url\.pathname\.startsWith\("\/dashboard"\)/);
  assert.match(worker, /url\.pathname\.startsWith\("\/auth"\)/);
  assert.match(worker, /request\.mode === "navigate" && url\.pathname === "\/"/);
});

test("workspace preferences, public legal pages and health endpoint are present", () => {
  const settings = read("app/dashboard/settings/settings-panel.tsx");
  const privacy = read("app/privacy/page.tsx");
  const terms = read("app/terms/page.tsx");
  const health = read("app/api/health/route.ts");
  assert.match(settings, /localStorage/);
  assert.match(settings, /reducedMotion/);
  assert.match(privacy, /Privacy Policy/);
  assert.match(terms, /Terms of Use/);
  assert.match(health, /status: "ok"/);
  assert.match(health, /Cache-Control/);
});

test("browser-facing source does not contain server-only credential variable names", () => {
  const clientFiles = [
    "lib/supabase/client.ts",
    "app/login/login-form.tsx",
    "components/property-assistant.tsx",
    "components/install-app-button.tsx",
  ];
  const forbidden = /SUPABASE_SERVICE_ROLE_KEY|SUPABASE_SECRET_KEY|MPESA_CONSUMER_SECRET|OPENAI_API_KEY/;
  for (const path of clientFiles) assert.doesNotMatch(read(path), forbidden, `Possible server secret reference in ${path}`);
});
