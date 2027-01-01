import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import SubscriptionCheckout from "@/components/subscription-checkout";

export const dynamic = "force-dynamic";

export default async function BillingPage() {
  const supabase = await createClient();
  const { data: claimsData } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub;
  if (!userId) redirect("/login?next=%2Fdashboard%2Fbilling");

  const { data: memberships, error: membershipError } = await supabase
    .from("organization_members")
    .select("organization_id, role, organizations(name)")
    .eq("user_id", userId)
    .in("role", ["landlord", "property_manager", "accountant", "caretaker"])
    .limit(1);

  if (membershipError) {
    console.error("PropertyOS billing membership lookup failed:", membershipError.code);
    return <main className="workspace-page"><h1>Billing unavailable</h1><p>We could not verify workspace access. Please refresh or sign in again.</p></main>;
  }

  const membership = memberships?.[0];
  if (!membership?.organization_id) redirect("/dashboard");

  const org = Array.isArray(membership.organizations) ? membership.organizations[0] : membership.organizations;
  const [{ data: plans, error: plansError }, { data: subscription, error: subscriptionError }] = await Promise.all([
    supabase.rpc("get_subscription_plans"),
    supabase.rpc("get_organization_subscription", { p_organization_id: membership.organization_id }),
  ]);

  if (plansError || subscriptionError) {
    console.error("PropertyOS subscription catalog lookup failed:", plansError?.code ?? subscriptionError?.code);
  }

  const activeSubscription = Array.isArray(subscription) ? subscription[0] ?? null : null;

  return (
    <main className="workspace-page" style={{ maxWidth: 980, margin: "0 auto", padding: "12px 0 48px" }}>
      <div style={{ marginBottom: 28 }}>
        <p style={{ color: "#6d9e8b", fontSize: 11, letterSpacing: 2, fontWeight: 800 }}>ACCOUNT · BILLING</p>
        <h1 style={{ color: "#173b32", fontSize: 34, letterSpacing: -1.2, margin: "8px 0" }}>Subscription & billing</h1>
        <p style={{ color: "#687573", lineHeight: 1.7 }}>Manage access for {org?.name || "your workspace"}. Your rent records and tenant payments remain separate from your PropertyOS subscription.</p>
      </div>
      {plansError || subscriptionError ? (
        <section style={{ padding: 24, background: "#fff", border: "1px solid #e2e8e2", borderRadius: 14 }}>
          <h2>Billing is temporarily unavailable</h2>
          <p>Please try again later. Your property and rent records have not been changed.</p>
        </section>
      ) : (
        <SubscriptionCheckout
          organizationId={membership.organization_id}
          organizationName={org?.name || "Your workspace"}
          plans={plans ?? []}
          subscription={activeSubscription}
        />
      )}
    </main>
  );
}
