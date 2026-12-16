import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { createClient as createSupabaseAdminClient, type SupabaseClient } from "@supabase/supabase-js";

export const runtime = "nodejs";

type AuthAdminUser = {
  id: string;
  email?: string;
  invited_at?: string | null;
  app_metadata?: Record<string, unknown>;
};

function json(status: number, body: Record<string, unknown>) {
  return NextResponse.json(body, {
    status,
    headers: { "Cache-Control": "private, no-store, max-age=0" },
  });
}

function normalizeEmail(value: unknown) {
  return String(value ?? "").trim().toLowerCase();
}

async function findUserByEmail(admin: SupabaseClient, email: string) {
  for (let page = 1; page <= 20; page += 1) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw new Error("auth_user_lookup_failed");
    const found = data.users.find((candidate) => normalizeEmail(candidate.email) === email);
    if (found) return found as AuthAdminUser;
    if (data.users.length < 1000) return null;
  }
  throw new Error("auth_user_lookup_limit");
}

export async function POST(request: NextRequest) {
  if (process.env.VERCEL_ENV === "preview") {
    return json(503, { error: "Landlord invitations are disabled in Preview until an isolated test database is configured." });
  }

  const origin = request.headers.get("origin");
  if (!origin || origin !== request.nextUrl.origin) {
    return json(403, { error: "Request origin is not allowed." });
  }

  const supabase = await createClient();
  const { data: sessionData, error: sessionError } = await supabase.auth.getUser();
  const actor = sessionData.user;
  if (sessionError || !actor?.email || !actor.email_confirmed_at) {
    return json(401, { error: "A verified administrator session is required." });
  }

  const admins = (process.env.PROPERTYOS_PILOT_ADMIN_EMAILS ?? "")
    .split(",")
    .map((value) => normalizeEmail(value))
    .filter(Boolean);
  if (admins.length === 0) {
    return json(503, { error: "Pilot landlord invitations are not configured." });
  }
  if (!admins.includes(normalizeEmail(actor.email))) {
    return json(403, { error: "This account is not authorized to administer the pilot." });
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return json(400, { error: "A valid JSON request is required." });
  }
  if (!body || typeof body !== "object") {
    return json(400, { error: "Invitation details are required." });
  }

  const input = body as Record<string, unknown>;
  const email = normalizeEmail(input.email);
  const fullName = String(input.full_name ?? "").trim();
  const organizationName = String(input.organization_name ?? "").trim();

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) {
    return json(400, { error: "Enter a valid landlord email address." });
  }
  if (fullName.length < 2 || fullName.length > 100) {
    return json(400, { error: "The landlord name must be between 2 and 100 characters." });
  }
  if (organizationName.length < 2 || organizationName.length > 100) {
    return json(400, { error: "The workspace name must be between 2 and 100 characters." });
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!supabaseUrl || !serviceKey) {
    return json(503, { error: "The secure invitation service is not configured." });
  }

  const redirectTo = process.env.PROPERTYOS_AUTH_REDIRECT_URL
    || "https://propertyosai.cc.cd/auth/callback?next=%2Fauth%2Fcomplete";
  try {
    const redirectUrl = new URL(redirectTo);
    if (redirectUrl.protocol !== "https:" || redirectUrl.pathname !== "/auth/callback") {
      return json(503, { error: "The secure invitation redirect is not configured correctly." });
    }
  } catch {
    return json(503, { error: "The secure invitation redirect is not configured correctly." });
  }

  const admin = createSupabaseAdminClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
  });

  // Check tenant identity before creating or marking any Auth invitation.
  // A landlord request for an existing tenant email must not leave behind a
  // privileged landlord invitation as a side effect of returning a conflict.
    const escapedEmailPattern = email.replaceAll("\\", "\\\\").replaceAll("%", "\\%").replaceAll("_", "\\_");
    const { data: tenantMatches, error: tenantLookupError } = await admin
      .from("tenants")
      .select("id,email,auth_user_id")
      .ilike("email", escapedEmailPattern)
      .limit(2);

    if (tenantLookupError) {
      console.error("PropertyOS landlord/tenant identity check failed:", tenantLookupError.code);
      return json(503, { error: "The account ownership check is temporarily unavailable." });
    }

    const exactTenantMatches = (tenantMatches ?? []).filter(
      (candidate) => normalizeEmail(candidate.email) === email
    );
    if (exactTenantMatches.length > 0) {
      return json(409, {
        error: "This email is associated with a tenant record. Send the tenant invitation from that tenant's property workspace instead.",
      });
    }

  let invitedUser: AuthAdminUser | null;
  let invitationSent = false;
  try {
    invitedUser = await findUserByEmail(admin, email);
    if (invitedUser && (!invitedUser.invited_at
      || invitedUser.app_metadata?.propertyos_invitation_role !== "landlord")) {
      return json(409, {
        error: "This email already has an account without a matching landlord pilot invitation. Review it manually before granting workspace access.",
      });
    }

    if (!invitedUser) {
      const { data: invitation, error: invitationError } = await admin.auth.admin.inviteUserByEmail(email, {
        data: { full_name: fullName },
        redirectTo,
      });

      if (invitationError || !invitation.user) {
        invitedUser = await findUserByEmail(admin, email);
        if (!invitedUser?.invited_at
          || invitedUser.app_metadata?.propertyos_invitation_role !== "landlord") {
          console.error("PropertyOS pilot landlord invitation failed:", invitationError?.code ?? "empty_user");
          return json(502, { error: "The invitation could not be completed. Verify the email and retry." });
        }
      } else {
        // Authorization markers belong in app_metadata: user_metadata is
        // user-editable and must never grant a privileged workspace role.
        const { data: marked, error: markerError } = await admin.auth.admin.updateUserById(
          invitation.user.id,
          {
            app_metadata: {
              ...(invitation.user.app_metadata ?? {}),
              propertyos_invitation_role: "landlord",
            },
          }
        );
        if (markerError || !marked.user?.invited_at
          || marked.user.app_metadata?.propertyos_invitation_role !== "landlord") {
          console.error("PropertyOS pilot invitation verification failed:", markerError?.code ?? "missing_trusted_invitation_marker");
          return json(502, { error: "The invitation was created but could not yet be verified. Retry safely." });
        }
        invitedUser = marked.user as AuthAdminUser;
        invitationSent = true;
      }
    }

    const { data: organizationId, error: provisionError } = await admin.rpc(
      "provision_invited_landlord_workspace",
      { p_user_id: invitedUser.id, p_name: organizationName }
    );

    if (provisionError || !organizationId) {
      console.error("PropertyOS landlord workspace provisioning failed:", provisionError?.code ?? "empty_result");
      return json(502, {
        error: "The invitation exists, but workspace provisioning is not complete. Retry this request; it is safe to repeat.",
      });
    }

    console.info("PropertyOS pilot landlord provisioned", {
      administratorUserId: actor.id,
      invitedUserId: invitedUser.id,
      organizationId,
    });

    return json(201, {
      ok: true,
      invitationSent,
      organizationId,
      message: invitationSent
        ? "Invitation sent and landlord workspace provisioned."
        : "Existing pilot invitation recovered and landlord workspace provisioned.",
    });
  } catch (error) {
    const code = error instanceof Error ? error.message : "unexpected_error";
    console.error("PropertyOS pilot landlord provisioning failed:", code);
    return json(503, { error: "The pilot invitation service is temporarily unavailable." });
  }
}
