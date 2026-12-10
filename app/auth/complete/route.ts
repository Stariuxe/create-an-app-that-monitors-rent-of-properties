import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

/**
 * Validates the browser's cookie-backed session with Supabase before moving
 * the user into the workspace. All redirects are explicitly non-cacheable:
 * authentication responses must never be shared by a CDN.
 */
function redirectNoStore(request: NextRequest, path: string) {
  const response = NextResponse.redirect(new URL(path, request.url), 303);
  response.headers.set("Cache-Control", "private, no-store, max-age=0");
  return response;
}

export async function GET(request: NextRequest) {
  try {
    const supabase = await createClient();
    const { data: userData, error: userError } = await supabase.auth.getUser();
    const user = userData.user;

    if (userError || !user) {
      console.warn("PropertyOS auth completion: no verified user session.");
      return redirectNoStore(request, "/login?error=auth_callback");
    }

    const { data: memberships, error: membershipError } = await supabase
      .from("organization_members")
      .select("role")
      .eq("user_id", user.id);

    if (membershipError) {
      console.error("PropertyOS onboarding membership lookup failed:", membershipError.code);
      return redirectNoStore(request, "/dashboard?error=membership");
    }

    const roles = (memberships ?? []).map((item) => String(item.role));
    const staffRoles = new Set(["landlord", "property_manager", "accountant", "caretaker"]);

    if (roles.some((role) => staffRoles.has(role))) {
      return redirectNoStore(request, "/dashboard/operations");
    }

    if (roles.includes("tenant")) {
      return redirectNoStore(request, "/tenant-portal");
    }

    if (roles.length > 0) {
      return redirectNoStore(request, "/dashboard?error=permission");
    }

    // Some existing tenant accounts are linked directly on the tenant record
    // without an organization_members row. Detect that relationship before
    // treating a new account as a landlord and creating a new workspace.
    const { data: tenantRecords, error: tenantLookupError } = await supabase
      .from("tenants")
      .select("id")
      .eq("auth_user_id", user.id)
      .limit(1);

    if (tenantLookupError) {
      console.error("PropertyOS tenant account lookup failed:", tenantLookupError.code);
      return redirectNoStore(request, "/dashboard?error=membership");
    }

    if (tenantRecords?.length) {
      return redirectNoStore(request, "/tenant-portal");
    }

    const { data: profile, error: profileError } = await supabase
      .from("profiles")
      .select("full_name")
      .eq("id", user.id)
      .maybeSingle();

    if (profileError) {
      console.error("PropertyOS onboarding profile lookup failed:", profileError.code);
    }

    const emailName = String(user.email ?? "").split("@")[0];
    const baseName = (profile?.full_name?.trim() || emailName || "My").slice(0, 84);
    const { data: organizationId, error: workspaceError } = await supabase.rpc(
      "create_workspace_for_current_user",
      { p_name: `${baseName} Properties` }
    );

    if (workspaceError || !organizationId) {
      console.error("PropertyOS automatic workspace setup failed:", workspaceError?.code ?? "empty_result");
      return redirectNoStore(request, "/dashboard?error=create");
    }

    return redirectNoStore(request, "/dashboard/operations");
  } catch {
    // Do not log session data, tokens, email addresses, or raw auth responses.
    console.error("PropertyOS auth completion failed unexpectedly.");
    return redirectNoStore(request, "/login?error=auth_callback");
  }
}
