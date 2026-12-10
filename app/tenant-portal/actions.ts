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

export async function reportRentPayment(formData: FormData) {
  // Disabled until the atomic database RPC and concurrent-session tests exist.
  // A read-then-insert check can be raced by simultaneous submissions.
  redirect("/tenant-portal?error=payment_claims_unavailable");
  const chargeId = String(formData.get("rent_charge_id") ?? "").trim();
  const amount = Number(formData.get("amount"));
  const method = String(formData.get("method") ?? "");
  const reference = String(formData.get("reference") ?? "").trim().slice(0, 100);
  if (!chargeId || !Number.isFinite(amount) || amount <= 0 ||
      !["mpesa", "bank", "cash", "card", "check", "other"].includes(method)) {
    redirect("/tenant-portal?error=payment_validation");
  }

  const { supabase, tenants } = await tenantContext();
  const tenantIds = tenants.map((tenant) => tenant.id);
  const organizationIds = [...new Set(tenants.map((tenant) => tenant.organization_id))];
  const { data: leases, error: leaseError } = await supabase
    .from("leases")
    .select("id,organization_id,tenant_id")
    .in("tenant_id", tenantIds)
    .in("organization_id", organizationIds)
    .eq("status", "active");
  if (leaseError || !leases?.length) redirect("/tenant-portal?error=payment_charge");

  const leaseIds = leases.map((lease) => lease.id);
  const { data: charge, error: chargeError } = await supabase
    .from("rent_charges")
    .select("id,organization_id,lease_id,amount,amount_paid,status")
    .eq("id", chargeId)
    .in("organization_id", organizationIds)
    .in("lease_id", leaseIds)
    .maybeSingle();
  if (chargeError || !charge || charge.status === "paid" || charge.status === "waived") {
    redirect("/tenant-portal?error=payment_charge");
  }

  const { data: pendingPayments, error: pendingError } = await supabase
    .from("payments")
    .select("amount")
    .eq("rent_charge_id", charge.id)
    .eq("organization_id", charge.organization_id)
    .eq("status", "pending");
  if (pendingError) redirect("/tenant-portal?error=payment_load");

  const alreadyPending = (pendingPayments ?? []).reduce((sum, item) => sum + Number(item.amount || 0), 0);
  const remaining = Number(charge.amount) - Number(charge.amount_paid) - alreadyPending;
  if (amount > remaining + 0.00001) redirect("/tenant-portal?error=payment_amount");

  const matchingLease = leases.find((item) => item.id === charge.lease_id);
  const tenant = tenants.find((item) => item.id === matchingLease?.tenant_id);
  if (!tenant) redirect("/tenant-portal?error=payment_charge");

  const { error: insertError } = await supabase.from("payments").insert({
    organization_id: charge.organization_id,
    rent_charge_id: charge.id,
    tenant_id: tenant.id,
    amount,
    currency: "KES",
    method,
    status: "pending",
    provider_reference: reference || null,
    recorded_by: null,
    paid_at: null,
    notes: "Tenant-submitted payment claim. Awaiting landlord verification.",
  });
  if (insertError) {
    console.error("Tenant payment report failed:", insertError.code);
    redirect("/tenant-portal?error=payment_save");
  }

  revalidatePath("/tenant-portal");
  revalidatePath("/dashboard/operations");
  redirect("/tenant-portal?success=payment_reported");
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
