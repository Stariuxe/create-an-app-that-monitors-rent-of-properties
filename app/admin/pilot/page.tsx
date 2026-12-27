import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import InviteLandlordForm from "./invite-form";

export const dynamic = "force-dynamic";
export const metadata = {
  title: "Pilot administration | PropertyOS AI",
  robots: { index: false, follow: false },
};

export default async function PilotAdministrationPage() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getUser();
  const user = data.user;
  if (error || !user?.email || !user.email_confirmed_at) {
    redirect("/login?next=%2Fadmin%2Fpilot");
  }

  const allowedAdmins = (process.env.PROPERTYOS_PILOT_ADMIN_EMAILS ?? "")
    .split(",")
    .map((value) => value.trim().toLowerCase())
    .filter(Boolean);
  if (!allowedAdmins.includes(user.email.trim().toLowerCase())) {
    redirect("/dashboard");
  }

  return (
    <main style={{ minHeight: "100vh", background: "#f3f5ef", color: "#132c2a", padding: "40px 6%" }}>
      <section style={{ maxWidth: 760, margin: "0 auto", background: "white", border: "1px solid #dce5de", borderRadius: 18, padding: 28, boxShadow: "0 14px 38px rgba(19,44,42,.07)" }}>
        <a href="/dashboard" style={{ color: "#315c49", fontSize: 13 }}>← Return to workspace</a>
        <p style={{ color: "#6d9e8b", fontSize: 11, letterSpacing: 2, marginTop: 28 }}>STARUIXE · CONTROLLED PILOT</p>
        <h1 style={{ fontSize: 30, margin: "8px 0 12px" }}>Invite a landlord</h1>
        <p style={{ color: "#687573", lineHeight: 1.7, marginBottom: 24 }}>
          Provision a new landlord account and its organization workspace. Access is restricted to the configured pilot administrator email allowlist.
        </p>
        <InviteLandlordForm />
      </section>
    </main>
  );
}
