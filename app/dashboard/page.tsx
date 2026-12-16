import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

export default async function DashboardPage() {
  const supabase = await createClient();
  const { data: claimsData } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub;
  if (!userId) redirect("/login?next=%2Fdashboard");

  const { data: memberships, error } = await supabase
    .from("organization_members")
    .select("organization_id")
    .eq("user_id", userId)
    .limit(1);

  if (error) {
    console.error("PropertyOS membership lookup failed:", error.code);
    redirect("/login?error=tenant_link_unavailable");
  }

  if (memberships?.length) redirect("/dashboard/operations");

  // Invitation-only pilot: a signed-in account without a provisioned
  // organization membership must never create its own landlord workspace.
  redirect("/login?error=invitation_required");
}
