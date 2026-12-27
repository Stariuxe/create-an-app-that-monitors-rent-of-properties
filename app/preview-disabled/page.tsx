export const metadata = {
  title: "Preview temporarily disabled | PropertyOS AI",
  robots: { index: false, follow: false },
};

export default function PreviewDisabledPage() {
  return (
    <main style={{ minHeight: "100vh", display: "grid", placeItems: "center", background: "#f3f5ef", color: "#17342f", padding: 24 }}>
      <section style={{ width: "100%", maxWidth: 620, background: "#fff", border: "1px solid #dce5de", borderRadius: 18, padding: 32, boxShadow: "0 14px 38px rgba(19,44,42,.07)" }}>
        <p style={{ color: "#6d9e8b", fontSize: 11, letterSpacing: 2, fontWeight: 800 }}>PROPERTYOS AI · SAFE PREVIEW</p>
        <h1 style={{ fontSize: 30, lineHeight: 1.2, margin: "12px 0" }}>Interactive preview is temporarily disabled</h1>
        <p style={{ color: "#536560", lineHeight: 1.7 }}>
          This preview environment currently shares production Supabase credentials. To protect live property, landlord and tenant records, application routes and API requests are blocked here.
        </p>
        <p style={{ color: "#536560", lineHeight: 1.7 }}>
          Automated database, security, dependency and production-build checks continue in GitHub Actions. Interactive preview testing can resume after a dedicated test database is available and connected.
        </p>
      </section>
    </main>
  );
}
