import { NextRequest, NextResponse } from "next/server";
import { createClient as createSupabaseAdmin } from "@supabase/supabase-js";
import { createClient as createUserClient } from "@/lib/supabase/server";
import { assertDarajaConfigured, initiateStkPush } from "@/lib/payments/daraja";

export const runtime = "nodejs";

type PendingPayment = {
  payment_id: string;
  amount_kes: number;
  phone_number: string;
  account_reference: string;
  plan_code: string;
};

function jsonError(message: string, status: number) {
  return NextResponse.json({ error: message }, { status });
}

export async function POST(request: NextRequest) {
  if (request.headers.get("origin") !== request.nextUrl.origin) {
    return jsonError("Invalid request origin", 403);
  }

  const userClient = await createUserClient();
  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) return jsonError("Sign in to manage your subscription", 401);

  let input: unknown;
  try {
    input = await request.json();
  } catch {
    return jsonError("Invalid request body", 400);
  }
  if (!input || typeof input !== "object") return jsonError("Invalid checkout details", 400);

  const body = input as Record<string, unknown>;
  const organizationId = typeof body.organizationId === "string" ? body.organizationId : "";
  const planCode = typeof body.planCode === "string" ? body.planCode : "";
  const phone = typeof body.phone === "string" ? body.phone : "";
  if (
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(organizationId) ||
    !/^[a-z0-9_-]{2,40}$/.test(planCode) ||
    phone.length > 32 ||
    !phone.trim()
  ) {
    return jsonError("Invalid checkout details", 400);
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY;
  const shortcode = process.env.MPESA_SHORTCODE;
  if (!supabaseUrl || !serviceKey || !shortcode) {
    return jsonError("Subscription payments are not configured yet", 503);
  }

  try {
    assertDarajaConfigured();
  } catch {
    return jsonError("Subscription payment setup is incomplete. No payment was created.", 503);
  }

  const admin = createSupabaseAdmin(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: pendingData, error: pendingError } = await userClient.rpc(
    "create_subscription_payment",
    {
      p_organization_id: organizationId,
      p_plan_code: planCode,
      p_phone_number: phone,
      p_merchant_shortcode: shortcode,
    },
  );

  if (pendingError || !pendingData || typeof pendingData !== "object") {
    return jsonError(
      pendingError?.code === "23505"
        ? "A payment is already awaiting confirmation. Please wait while it is reconciled."
        : "This subscription plan is not available for checkout yet.",
      409,
    );
  }

  const pending = pendingData as PendingPayment;
  if (
    typeof pending.payment_id !== "string" ||
    !Number.isSafeInteger(pending.amount_kes) ||
    typeof pending.phone_number !== "string" ||
    typeof pending.account_reference !== "string"
  ) {
    return jsonError("Could not prepare the subscription payment", 500);
  }

  try {
    const stk = await initiateStkPush({
      phone: pending.phone_number,
      amountKes: pending.amount_kes,
      accountReference: pending.account_reference,
      transactionDesc: "PropertyOS",
    });

    const { data: attached, error: attachError } = await admin.rpc(
      "attach_subscription_stk_request",
      {
        p_payment_id: pending.payment_id,
        p_merchant_request_id: stk.merchantRequestId,
        p_checkout_request_id: stk.checkoutRequestId,
      },
    );

    if (attachError || attached !== true) {
      await admin.rpc("mark_subscription_payment_reconciliation", {
        p_payment_id: pending.payment_id,
        p_merchant_request_id: stk.merchantRequestId,
        p_checkout_request_id: stk.checkoutRequestId,
      });
      return jsonError(
        "M-Pesa received the request, but PropertyOS is reconciling its status. Do not retry yet.",
        202,
      );
    }

    return NextResponse.json({
      status: "pending",
      message: "Check your phone and approve the M-Pesa prompt. Your plan changes only after payment is verified.",
      paymentId: pending.payment_id,
    }, { status: 202 });
  } catch {
    await admin.rpc("mark_subscription_payment_reconciliation", {
      p_payment_id: pending.payment_id,
    });
    return jsonError(
      "The payment request could not be confirmed. PropertyOS has held it for reconciliation; do not retry yet.",
      202,
    );
  }
}
