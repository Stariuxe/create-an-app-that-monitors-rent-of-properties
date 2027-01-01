import { NextRequest, NextResponse } from "next/server";
import { createClient as createSupabaseAdmin } from "@supabase/supabase-js";
import { timingSafeEqual } from "node:crypto";

export const runtime = "nodejs";

type CallbackItem = { Name?: string; Value?: string | number };
type DarajaCallback = {
  Body?: {
    stkCallback?: {
      CheckoutRequestID?: string;
      ResultCode?: number;
      ResultDesc?: string;
      CallbackMetadata?: { Item?: CallbackItem[] };
    };
  };
};

function validToken(received: string, expected: string): boolean {
  const a = Buffer.from(received);
  const b = Buffer.from(expected);
  return a.length === b.length && a.length >= 32 && timingSafeEqual(a, b);
}

export async function POST(
  request: NextRequest,
  { params }: { params: Promise<{ token: string }> },
) {
  const { token } = await params;
  const expected = process.env.MPESA_SUBSCRIPTION_CALLBACK_TOKEN;
  if (!expected || !validToken(token, expected)) {
    return NextResponse.json({ error: "Not found" }, { status: 404 });
  }

  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (contentLength > 16_384) {
    return NextResponse.json({ error: "Payload too large" }, { status: 413 });
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY;
  const shortcode = process.env.MPESA_SHORTCODE;
  if (!supabaseUrl || !serviceKey || !shortcode) {
    return NextResponse.json({ error: "Callback is not configured" }, { status: 503 });
  }

  let payload: DarajaCallback;
  try {
    payload = await request.json();
  } catch {
    return NextResponse.json({ error: "Invalid callback payload" }, { status: 400 });
  }

  const callback = payload?.Body?.stkCallback;
  const checkoutId = callback?.CheckoutRequestID;
  const resultCode = callback?.ResultCode;
  if (
    typeof checkoutId !== "string" ||
    checkoutId.length < 5 ||
    checkoutId.length > 128 ||
    !Number.isInteger(resultCode)
  ) {
    return NextResponse.json({ error: "Missing payment result identifiers" }, { status: 400 });
  }

  const admin = createSupabaseAdmin(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  if (resultCode !== 0) {
    const { data, error } = await admin.rpc("fail_subscription_payment", {
      p_checkout_request_id: checkoutId,
      p_result_code: resultCode,
      p_callback_payload: { resultCode, resultDescription: callback?.ResultDesc ?? "" },
    });
    if (error) {
      return NextResponse.json({ error: "Could not record payment result" }, { status: 500 });
    }
    return NextResponse.json({ received: true, outcome: data });
  }

  const items = callback?.CallbackMetadata?.Item ?? [];
  const value = (name: string) => items.find((item) => item.Name === name)?.Value;
  const receipt = value("MpesaReceiptNumber");
  const amount = value("Amount");
  const phone = value("PhoneNumber");

  if (
    typeof receipt !== "string" ||
    !receipt ||
    typeof amount !== "number" ||
    !Number.isSafeInteger(amount) ||
    typeof phone !== "number" ||
    !Number.isSafeInteger(phone)
  ) {
    return NextResponse.json({ error: "Payment confirmation metadata is incomplete" }, { status: 422 });
  }

  const { data, error } = await admin.rpc("complete_subscription_payment", {
    p_checkout_request_id: checkoutId,
    p_receipt_number: receipt,
    p_paid_amount: amount,
    p_paid_phone: String(phone),
    p_merchant_shortcode: shortcode,
    p_callback_payload: {
      resultCode,
      receiptNumber: receipt,
      amount,
      phoneNumber: String(phone),
    },
  });

  if (error) {
    return NextResponse.json({ error: "Could not safely reconcile payment" }, { status: 500 });
  }
  return NextResponse.json({ received: true, outcome: data });
}
