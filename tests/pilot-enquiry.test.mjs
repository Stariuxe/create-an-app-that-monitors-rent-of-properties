import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const homepage = readFileSync(new URL("../app/page.tsx", import.meta.url), "utf8");

test("pilot enquiry CTA opens a real email addressed to the PropertyOS team", () => {
  assert.match(homepage, /mailto:hello@propertyos\.ai\?/);
  assert.match(homepage, /PropertyOS%20AI%20pilot%20enquiry/);
  assert.match(homepage, /Email the PropertyOS team/);
});

test("homepage does not claim to save an enquiry in a client-only demo form", () => {
  assert.doesNotMatch(homepage, /submitInterest|setSubmitted|setEmail/);
  assert.doesNotMatch(homepage, /This demo form does not send or save your details/);
  assert.doesNotMatch(homepage, /This demo form has recorded your entry/);
});

test("homepage explains the visitor must send the email and avoids sensitive attachments", () => {
  assert.match(homepage, /Nothing is submitted or stored by this website until you send that email/);
  assert.match(homepage, /Please do not email tenant identity documents or sensitive payment information/);
});

test("public marketing calls to action route visitors to the pilot enquiry, not open signup", () => {
  assert.equal(homepage.includes('href="/signup"'), false);
  assert.match(homepage, /Request pilot access/);
});
