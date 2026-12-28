import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const login = readFileSync(new URL("../app/login/login-form.tsx", import.meta.url), "utf8");
const signup = readFileSync(new URL("../app/signup/page.tsx", import.meta.url), "utf8");

test("public login does not expose self-service account creation", () => {
  assert.doesNotMatch(login, /\.auth\.signUp\s*\(/);
  assert.doesNotMatch(login, /Create account|Create landlord account|mode === ["']signup["']/);
  assert.doesNotMatch(login, /initialMode|setMode\(/);
});

test("invitation landing page directs applicants to the approved sign-in path", () => {
  assert.match(signup, /invitation-only/i);
  assert.match(signup, /verified invitation/i);
  assert.match(signup, /href=["']\/login["']/);
  assert.doesNotMatch(signup, /\.auth\.signUp\s*\(/);
});

test("existing invited users retain password, magic-link and recovery entry points", () => {
  assert.match(login, /signInWithPassword\s*\(/);
  assert.match(login, /signInWithOtp\s*\(/);
  assert.match(login, /shouldCreateUser:\s*false/);
  assert.match(login, /href=["']\/forgot-password["']/);
});
