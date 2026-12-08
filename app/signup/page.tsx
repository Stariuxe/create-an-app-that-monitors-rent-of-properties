export const metadata = {
  title: "PropertyOS AI invitation access",
  description: "PropertyOS AI is currently running an invitation-only pilot.",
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
          PropertyOS AI is onboarding a limited pilot group. New accounts are created through a verified invitation from the PropertyOS team or your property manager. If you already have an account, sign in below.
        </p>
        <a href="/login" style={{ display: "inline-block", padding: "13px 18px", borderRadius: 6, background: "#183b32", color: "#fff", fontWeight: 700, textDecoration: "none" }}>Sign in to PropertyOS →</a>
      </section>
    </main>
  );
}
