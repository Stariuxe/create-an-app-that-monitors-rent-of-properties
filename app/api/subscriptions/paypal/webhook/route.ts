import { NextRequest, NextResponse } from "next/server";
import { createClient as createAdminClient } from "@supabase/supabase-js";
import {
  getPayPalPlan,
  getPayPalSubscription,
  verifyPayPalWebhook,
} from "@/lib/payments/paypal";

export const runtime = "nodejs";

type PayPalEvent = {
  id?: string;
  event_type?: string;
  resource?: Record<string, unknown>;
};

function json(status: number, body: Record<string, unknown>) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

export async function POST(request: NextRequest) {
  if (process.env.VERCEL_ENV === "preview") {
    return json(503, { error: "PayPal webhook processing is disabled in Preview until it has an isolated non-production Supabase backend." });
  }
  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (contentLength > 32768) return json(413, { error: "Payload too large." });

  let event: PayPalEvent;
  try { event = await request.json() as PayPalEvent; } catch { return json(400, { error: "Invalid webhook payload." }); }
  if (!event?.id || !event.event_type || !event.resource || typeof event.resource !== "object") {
    return json(400, { error: "Missing PayPal event fields." });
  }

  const headers = {
    authAlgo: request.headers.get("paypal-auth-algo") ?? "",
    certUrl: request.headers.get("paypal-cert-url") ?? "",
    transmissionId: request.headers.get("paypal-transmission-id") ?? "",
    transmissionSig: request.headers.get("paypal-transmission-sig") ?? "",
    transmissionTime: request.headers.get("paypal-transmission-time") ?? "",
  };
  if (Object.values(headers).some((value) => !value)) return json(400, { error: "Missing PayPal signature headers." });

  try {
    const verified = await verifyPayPalWebhook({ ...headers, event });
    if (!verified) return json(401, { error: "PayPal webhook signature verification failed." });
  } catch (error) {
    console.error("PropertyOS PayPal webhook verification failed:", error instanceof Error ? error.message.slice(0, 120) : "verification_error");
    return json(503, { error: "Webhook verification is temporarily unavailable." });
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!supabaseUrl || !serviceKey) return json(503, { error: "Webhook processing is not configured." });
  const admin = createAdminClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const resource = event.resource;
  const resourceId = typeof resource.id === "string" ? resource.id : null;
  const billingAgreementId = typeof resource.billing_agreement_id === "string" ? resource.billing_agreement_id : null;
  const subscriptionId = billingAgreementId ?? (
    event.event_type.startsWith("BILLING.SUBSCRIPTION.") ? resourceId : null
  );

  const { data: eventState, error: eventError } = await admin.rpc("record_paypal_webhook_event", {
    p_event_id: event.id,
    p_event_type: event.event_type,
    p_resource_id: subscriptionId ?? resourceId,
    p_payload: event,
  });
  if (eventError) {
    console.error("PropertyOS PayPal webhook event could not be recorded:", eventError.code);
    return json(503, { error: "Webhook event could not be recorded." });
  }
  if (eventState === "processed") return json(200, { received: true, duplicate: true });

  try {
    if (event.event_type === "PAYMENT.SALE.COMPLETED" && subscriptionId) {
      const subscription = await getPayPalSubscription(subscriptionId);
      const planId = process.env.PAYPAL_PLAN_ID_FOUNDER?.trim();
      if (!planId || subscription.plan_id !== planId || subscription.status !== "ACTIVE" || !subscription.custom_id) {
        throw new Error("subscription_state_mismatch");
      }
      const plan = await getPayPalPlan(planId);
      const payment = subscription.billing_info?.last_payment;
      const nextBilling = subscription.billing_info?.next_billing_time;
      const amount = payment?.amount;
      if (
        !amount?.value ||
        !amount.currency_code ||
        amount.currency_code !== plan.currencyCode ||
        Number(amount.value) !== Number(plan.amount) ||
        !payment?.time ||
        !nextBilling ||
        !subscription.id
      ) {
        throw new Error("payment_details_mismatch");
      }

      const { data: outcome, error } = await admin.rpc("complete_paypal_subscription_payment", {
        p_custom_id: subscription.custom_id,
        p_paypal_subscription_id: subscription.id,
        p_currency_code: amount.currency_code,
        p_paid_amount: amount.value,
        p_period_start: payment.time,
        p_period_end: nextBilling,
        p_payer_email: subscription.subscriber?.email_address ?? null,
      });
      if (error || !["confirmed", "duplicate"].includes(String(outcome))) {
        throw new Error(error?.code ?? String(outcome ?? "subscription_payment_not_confirmed"));
      }
    } else if (subscriptionId && [
      "BILLING.SUBSCRIPTION.CANCELLED",
      "BILLING.SUBSCRIPTION.SUSPENDED",
      "BILLING.SUBSCRIPTION.EXPIRED",
      "BILLING.SUBSCRIPTION.PAYMENT.FAILED",
      "PAYMENT.SALE.REFUNDED",
      "PAYMENT.SALE.REVERSED",
    ].includes(event.event_type)) {
      const status = event.event_type === "BILLING.SUBSCRIPTION.CANCELLED" ? "cancelled"
        : event.event_type === "BILLING.SUBSCRIPTION.EXPIRED" ? "expired"
        : "past_due";
      const { error } = await admin.rpc("update_paypal_subscription_status", {
        p_paypal_subscription_id: subscriptionId,
        p_status: status,
      });
      if (error) throw new Error(error.code);
    }

    const { error: finishError } = await admin.rpc("finish_paypal_webhook_event", {
      p_event_id: event.id,
      p_status: "processed",
    });
    if (finishError) throw new Error(finishError.code);
    return json(200, { received: true });
  } catch (error) {
    const reason = error instanceof Error ? error.message : "processing_error";
    await admin.rpc("finish_paypal_webhook_event", {
      p_event_id: event.id,
      p_status: "failed",
    });
    console.error("PropertyOS PayPal webhook processing deferred:", reason.slice(0, 140));
    return json(503, { error: "PayPal event is awaiting safe reconciliation." });
  }
}
