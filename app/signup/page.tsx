export const metadata = {
  title: "PropertyOS AI invitation access",
  description: "PropertyOS AI is currently onboarding a limited invitation-only landlord pilot.",
  robots: { index: false, follow: false },
};

export default function SignupPage() {
  return (
    <main style={{ minHeight: "100vh", display: "grid", placeItems: "center", padding: 24, background: "#102624" }}>
      <section style={{ width: "100%", maxWidth: 480, padding: 36, background: "#f3f2ec", borderRadius: 12, color: "#132c2a" }}>
        <a href="/" style={{ color: "#4d907f", fontWeight: 700, fontSize: 13 }}>← PropertyOS AI home</a>
        <p style={{ color: "#638a7e", fontSize: 11, letterSpacing: 2, marginTop: 32 }}>PROPERTYOS AI / INVITATION-ONLY PILOT</p>
        <h1 style={{ fontSize: 34, lineHeight: 1.1, margin: "12px 0" }}>Access by invitation.</h1>
        <p style={{ color: "#687573", fontSize: 14, lineHeight: 1.7, marginBottom: 24 }}>
          PropertyOS AI is onboarding a limited pilot group. New landlord accounts are created only through a verified invitation from the PropertyOS team. If you have already received an invitation, use the secure sign-in page to continue.
        </p>
        <a href="/login" style={{ display: "inline-block", padding: "13px 18px", borderRadius: 6, background: "#183b32", color: "#fff", fontWeight: 700, textDecoration: "none" }}>Sign in to PropertyOS →</a>
        <p style={{ color: "#687573", fontSize: 13, lineHeight: 1.6, marginTop: 20 }}>
          Need pilot access? <a href="mailto:hello@propertyos.ai?subject=PropertyOS%20AI%20Pilot%20Request" style={{ color: "#183b32", fontWeight: 700 }}>Contact the PropertyOS team</a>.
        </p>
      </section>
    </main>
  );
}
