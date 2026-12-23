import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");
const completion = read("../app/auth/complete/route.ts");
const invitation = read("../app/api/admin/pilot/invite-landlord/route.ts");
const middleware = read("../middleware.ts");

test("auth completion requires a verified Supabase user and never self-provisions a workspace", () => {
  assert.match(completion, /supabase\.auth\.getUser\(\)/);
  assert.match(completion, /membershipError/);
  assert.match(completion, /invitation_required/);
  assert.doesNotMatch(completion, /create_workspace_for_current_user|provision_invited_landlord_workspace/);
});

test("auth completion redirects are private and non-cacheable", () => {
  assert.match(completion, /Cache-Control/);
  assert.match(completion, /private, no-store, max-age=0/);
  assert.match(completion, /303/);
});

test("landlord invitation endpoint fails closed in Preview and validates same-origin requests", () => {
  assert.match(invitation, /VERCEL_ENV === "preview"/);
  assert.match(invitation, /return json\(503,/);
  assert.match(invitation, /!origin \|\| origin !== request\.nextUrl\.origin/);
});

test("only a verified allowlisted administrator can issue landlord invitations", () => {
  assert.match(invitation, /supabase\.auth\.getUser\(\)/);
  assert.match(invitation, /actor\.email_confirmed_at/);
  assert.match(invitation, /PROPERTYOS_PILOT_ADMIN_EMAILS/);
  assert.match(invitation, /admins\.includes\(normalizeEmail\(actor\.email\)\)/);
});

test("landlord role marker is written to trusted app_metadata, not user-editable metadata", () => {
  assert.match(invitation, /app_metadata:\s*\{/);
  assert.match(invitation, /propertyos_invitation_role:\s*"landlord"/);
  assert.doesNotMatch(invitation, /user_metadata:\s*\{[^}]*propertyos_invitation_role/s);
  assert.match(invitation, /provision_invited_landlord_workspace/);
});

test("Preview middleware blocks API access and protected routes fail closed", () => {
  assert.match(middleware, /VERCEL_ENV === "preview"/);
  assert.match(middleware, /Preview API access is disabled/);
  assert.match(middleware, /supabase\.auth\.getClaims\(\)/);
  assert.match(middleware, /Fail closed for private routes/);
  assert.match(middleware, /runtime: "nodejs"/);
});
