"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";

async function tenantContext() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) redirect("/login?next=%2Ftenant-portal");

  const { data: tenants, error: tenantError } = await supabase
    .from("tenants")
    .select("id,organization_id")
    .eq("auth_user_id", data.user.id);

  if (tenantError || !tenants?.length) redirect("/tenant-portal?error=account");
  return { supabase, tenants };
}

export async function reportRentPayment(_formData: FormData) {
  // Hard stop in the server action as well as the UI. Direct Supabase REST
  // inserts are still possible until the database trigger/RLS migration lands.
  redirect("/tenant-portal?error=payment_claims_unavailable");
}
export async function createMaintenanceRequest(formData: FormData) {
  const leaseId = String(formData.get("lease_id") ?? "").trim();
  const title = String(formData.get("title") ?? "").trim();
  const description = String(formData.get("description") ?? "").trim();
  const priority = String(formData.get("priority") ?? "normal");
  if (!leaseId || title.length < 3 || title.length > 160 ||
      description.length < 5 || description.length > 3000 ||
      !["low", "normal", "high", "urgent"].includes(priority)) {
    redirect("/tenant-portal?error=maintenance_validation");
  }

  const { supabase, tenants } = await tenantContext();
  const tenantIds = tenants.map((tenant) => tenant.id);
  const organizationIds = [...new Set(tenants.map((tenant) => tenant.organization_id))];
  const { data: lease, error: leaseError } = await supabase
    .from("leases")
    .select("id,organization_id,tenant_id,unit_id")
    .eq("id", leaseId)
    .in("tenant_id", tenantIds)
    .in("organization_id", organizationIds)
    .eq("status", "active")
    .maybeSingle();
  if (leaseError || !lease) redirect("/tenant-portal?error=maintenance_lease");

  const { data: unit, error: unitError } = await supabase
    .from("units")
    .select("id,property_id")
    .eq("id", lease.unit_id)
    .eq("organization_id", lease.organization_id)
    .maybeSingle();
  if (unitError || !unit) redirect("/tenant-portal?error=maintenance_lease");

  const { error: insertError } = await supabase.from("maintenance_requests").insert({
    organization_id: lease.organization_id,
    property_id: unit.property_id,
    unit_id: unit.id,
    tenant_id: lease.tenant_id,
    title,
    description,
    priority,
    status: "open",
  });
  if (insertError) {
    console.error("Tenant maintenance request failed:", insertError.code);
    redirect("/tenant-portal?error=maintenance_save");
  }

  revalidatePath("/tenant-portal");
  revalidatePath("/dashboard/wellbeing");
  redirect("/tenant-portal?success=maintenance_reported");
}
