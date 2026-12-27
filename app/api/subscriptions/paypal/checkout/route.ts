import { NextRequest, NextResponse } from "next/server";
import { randomUUID } from "node:crypto";
import { createClient as createAdminClient } from "@supabase/supabase-js";
import { createClient as createUserClient } from "@/lib/supabase/server";
import { createPayPalSubscription, getPayPalPlan } from "@/lib/payments/paypal";

export const runtime = "nodejs";

function json(status: number, body: Record<string, unknown>) {
  return NextResponse.json(body, {
    status,
    headers: { "Cache-Control": "private, no-store, max-age=0" },
  });
}

export async function POST(request: NextRequest) {
  if (process.env.VERCEL_ENV === "preview") {
    return json(503, { error: "PayPal checkout is disabled in Preview until an isolated test database and sandbox credentials are configured." });
  }
  if (!request.headers.get("origin") || request.headers.get("origin") !== request.nextUrl.origin) {
    return json(403, { error: "Request origin is not allowed." });
  }

  const userClient = await createUserClient();
  const { data: authData, error: authError } = await userClient.auth.getUser();
  const user = authData.user;
  if (authError || !user?.email || !user.email_confirmed_at) {
    return json(401, { error: "Sign in with a verified email to manage your subscription." });
  }

  let input: unknown;
  try { input = await request.json(); } catch { return json(400, { error: "Invalid checkout request." }); }
  if (!input || typeof input !== "object") return json(400, { error: "Invalid checkout request." });
  const body = input as Record<string, unknown>;
  const organizationId = typeof body.organizationId === "string" ? body.organizationId : "";
  const planCode = typeof body.planCode === "string" ? body.planCode : "";
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(organizationId) || planCode !== "founder") {
    return json(400, { error: "Invalid workspace or subscription plan." });
  }

  const { data: memberships, error: membershipError } = await userClient
    .from("organization_members")
    .select("role")
    .eq("organization_id", organizationId)
    .eq("user_id", user.id)
    .in("role", ["landlord", "property_manager", "accountant"])
    .limit(1);
  if (membershipError || !memberships?.length) {
    return json(403, { error: "You do not have permission to manage billing for this workspace." });
  }

  const planId = process.env.PAYPAL_PLAN_ID_FOUNDER?.trim();
  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!planId || !supabaseUrl || !serviceKey) {
    return json(503, { error: "PayPal billing setup is incomplete. No payment has been started." });
  }

  const admin = createAdminClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  let customId: string | null = null;
  try {
    const [plan, catalog] = await Promise.all([
      getPayPalPlan(planId),
      userClient.rpc("get_subscription_plans"),
    ]);
    if (catalog.error || !Array.isArray(catalog.data) || !catalog.data.some((item: { code?: string }) => item.code === planCode)) {
      return json(409, { error: "The PropertyOS subscription plan is not active." });
    }
    if (plan.intervalUnit !== "MONTH" || plan.intervalCount !== 1) {
      return json(409, { error: "The configured PayPal plan must bill every one month." });
    }

    customId = randomUUID();
    const { error: recordError } = await admin.rpc("create_paypal_subscription_checkout", {
      p_custom_id: customId,
      p_organization_id: organizationId,
      p_user_id: user.id,
      p_plan_code: planCode,
      p_paypal_plan_id: plan.id,
      p_expected_amount: plan.amount,
      p_currency_code: plan.currencyCode,
    });
    if (recordError) {
      console.error("PropertyOS PayPal checkout record failed:", recordError.code);
      return json(409, { error: "A subscription checkout could not be prepared. Please refresh and try again." });
    }

    const origin = request.nextUrl.origin;
    let subscription: { id: string; approvalUrl: string };
    try {
      subscription = await createPayPalSubscription({
        planId: plan.id,
        customId,
        email: user.email,
        returnUrl: new URL("/dashboard/billing?paypal=return", origin).toString(),
        cancelUrl: new URL("/dashboard/billing?paypal=cancel", origin).toString(),
      });
    } catch (providerError) {
      await admin.rpc("mark_paypal_subscription_checkout_reconciliation", { p_custom_id: customId });
      throw providerError;
    }

    const { data: attached, error: attachError } = await admin.rpc("attach_paypal_subscription_checkout", {
      p_custom_id: customId,
      p_paypal_subscription_id: subscription.id,
    });
    if (attachError || attached !== true) {
      console.error("PropertyOS PayPal subscription attachment failed:", attachError?.code ?? "not_attached");
      return json(200, { approvalUrl: subscription.approvalUrl, reconciliationPending: true });
    }

    return json(200, { approvalUrl: subscription.approvalUrl });
  } catch (error) {
    if (customId) await admin.rpc("mark_paypal_subscription_checkout_reconciliation", { p_custom_id: customId });
    const message = error instanceof Error ? error.message : "paypal_checkout_error";
    console.error("PropertyOS PayPal checkout failed:", message.slice(0, 160));
    return json(503, { error: "PayPal did not return a confirmed checkout result. PropertyOS has held the request for reconciliation; do not retry yet." });
  }
}
