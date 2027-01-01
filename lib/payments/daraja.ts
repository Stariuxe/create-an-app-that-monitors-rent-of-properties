type DarajaEnvironment = "sandbox" | "production";
type StkTransactionType = "CustomerPayBillOnline" | "CustomerBuyGoodsOnline";

export type StkPushInput = {
  phone: string;
  amountKes: number;
  accountReference: string;
  transactionDesc: string;
};

export type StkPushResult = {
  merchantRequestId: string;
  checkoutRequestId: string;
  responseCode: string;
  responseDescription: string;
  customerMessage?: string;
};

type DarajaConfig = {
  environment: DarajaEnvironment;
  consumerKey: string;
  consumerSecret: string;
  shortcode: string;
  passkey: string;
  callbackUrl: string;
  transactionType: StkTransactionType;
};

/**
 * Server-only Daraja STK Push adapter.
 *
 * Safety properties:
 * - Production is deny-by-default and requires MPESA_LIVE_PAYMENTS_ENABLED=true.
 * - Does not retry an STK Push request; retrying can create duplicate prompts.
 * - Never logs credentials, access tokens, passkeys, or full phone numbers.
 * - Returns provider request IDs only; a successful HTTP response is NOT proof of payment.
 * - Subscription activation must happen only after a verified callback and server-side reconciliation.
 */
function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`Missing required payment configuration: ${name}`);
  return value;
}

function loadConfig(): DarajaConfig {
  const rawEnvironment = process.env.MPESA_ENVIRONMENT ?? "sandbox";
  if (rawEnvironment !== "sandbox" && rawEnvironment !== "production") {
    throw new Error("MPESA_ENVIRONMENT must be sandbox or production");
  }
  if (
    rawEnvironment === "production" &&
    process.env.MPESA_LIVE_PAYMENTS_ENABLED !== "true"
  ) {
    throw new Error("Live M-Pesa payments are disabled until explicitly enabled");
  }

  const transactionType =
    process.env.MPESA_TRANSACTION_TYPE ?? "CustomerPayBillOnline";
  if (
    transactionType !== "CustomerPayBillOnline" &&
    transactionType !== "CustomerBuyGoodsOnline"
  ) {
    throw new Error("Unsupported M-Pesa STK transaction type");
  }

  const callbackUrl = required("MPESA_CALLBACK_URL");
  const callbackToken = required("MPESA_SUBSCRIPTION_CALLBACK_TOKEN");
  if (!/^[A-Za-z0-9_-]{32,}$/.test(callbackToken)) {
    throw new Error("Subscription callback token must be a high-entropy URL-safe value");
  }
  const parsedCallbackUrl = new URL(callbackUrl);
  if (parsedCallbackUrl.protocol !== "https:") {
    throw new Error("M-Pesa callback URL must use HTTPS");
  }
  if (parsedCallbackUrl.pathname !== `/api/subscriptions/mpesa/callback/${callbackToken}` || parsedCallbackUrl.search || parsedCallbackUrl.hash) {
    throw new Error("M-Pesa callback URL does not match the dedicated subscription callback token");
  }

  return {
    environment: rawEnvironment,
    consumerKey: required("MPESA_CONSUMER_KEY"),
    consumerSecret: required("MPESA_CONSUMER_SECRET"),
    shortcode: required("MPESA_SHORTCODE"),
    passkey: required("MPESA_PASSKEY"),
    callbackUrl,
    transactionType,
  };
}

export function assertDarajaConfigured(): void {
  // Validate all server-side credentials and callback settings before creating a pending ledger row.
  loadConfig();
}

function normalizeKenyanPhone(input: string): string {
  const digits = input.replace(/[\s()+-]/g, "");
  const normalized = digits.startsWith("0")
    ? `254${digits.slice(1)}`
    : digits.startsWith("7") || digits.startsWith("1")
      ? `254${digits}`
      : digits;
  if (!/^254(?:7|1)\d{8}$/.test(normalized)) {
    throw new Error("Enter a valid Kenyan M-Pesa mobile number");
  }
  return normalized;
}

function darajaTimestamp(now = new Date()): string {
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "Africa/Nairobi",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  }).formatToParts(now);
  const part = (type: string) => parts.find((item) => item.type === type)?.value ?? "";
  return `${part("year")}${part("month")}${part("day")}${part("hour")}${part("minute")}${part("second")}`;
}

async function getAccessToken(config: DarajaConfig): Promise<string> {
  const origin =
    config.environment === "production"
      ? "https://api.safaricom.co.ke"
      : "https://sandbox.safaricom.co.ke";
  const credentials = Buffer.from(
    `${config.consumerKey}:${config.consumerSecret}`,
  ).toString("base64");
  const response = await fetch(
    `${origin}/oauth/v1/generate?grant_type=client_credentials`,
    {
      method: "GET",
      headers: { Authorization: `Basic ${credentials}` },
      cache: "no-store",
      signal: AbortSignal.timeout(12_000),
    },
  );
  if (!response.ok) throw new Error("M-Pesa authentication failed");
  const body: unknown = await response.json();
  if (
    !body ||
    typeof body !== "object" ||
    !("access_token" in body) ||
    typeof body.access_token !== "string" ||
    !body.access_token
  ) {
    throw new Error("M-Pesa returned an invalid authentication response");
  }
  return body.access_token;
}

export async function initiateStkPush(
  input: StkPushInput,
): Promise<StkPushResult> {
  if (!Number.isSafeInteger(input.amountKes) || input.amountKes < 1 || input.amountKes > 250_000) {
    throw new Error("Payment amount must be a whole KES amount between 1 and 250,000");
  }
  const accountReference = input.accountReference.trim();
  const transactionDesc = input.transactionDesc.trim();
  if (!/^[A-Za-z0-9._-]{1,12}$/.test(accountReference)) {
    throw new Error("Payment account reference must be 1–12 safe characters");
  }
  if (!transactionDesc || transactionDesc.length > 13) {
    throw new Error("Payment description must be 1–13 characters");
  }

  const config = loadConfig();
  const phone = normalizeKenyanPhone(input.phone);
  const timestamp = darajaTimestamp();
  const password = Buffer.from(
    `${config.shortcode}${config.passkey}${timestamp}`,
  ).toString("base64");
  const token = await getAccessToken(config);
  const origin =
    config.environment === "production"
      ? "https://api.safaricom.co.ke"
      : "https://sandbox.safaricom.co.ke";

  // Do not automatically retry this POST. Reconcile provider status before any new attempt.
  const response = await fetch(`${origin}/mpesa/stkpush/v1/processrequest`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    cache: "no-store",
    signal: AbortSignal.timeout(20_000),
    body: JSON.stringify({
      BusinessShortCode: config.shortcode,
      Password: password,
      Timestamp: timestamp,
      TransactionType: config.transactionType,
      Amount: input.amountKes,
      PartyA: phone,
      PartyB: config.shortcode,
      PhoneNumber: phone,
      CallBackURL: config.callbackUrl,
      AccountReference: accountReference,
      TransactionDesc: transactionDesc,
    }),
  });

  const body: unknown = await response.json().catch(() => null);
  if (!response.ok || !body || typeof body !== "object") {
    throw new Error("M-Pesa could not accept the payment request; check provider status before retrying");
  }

  const result = body as Record<string, unknown>;
  if (
    typeof result.ResponseCode !== "string" ||
    result.ResponseCode !== "0" ||
    typeof result.MerchantRequestID !== "string" ||
    typeof result.CheckoutRequestID !== "string"
  ) {
    throw new Error("M-Pesa rejected the payment request");
  }

  return {
    merchantRequestId: result.MerchantRequestID,
    checkoutRequestId: result.CheckoutRequestID,
    responseCode: result.ResponseCode,
    responseDescription:
      typeof result.ResponseDescription === "string"
        ? result.ResponseDescription
        : "Payment request accepted",
    customerMessage:
      typeof result.CustomerMessage === "string"
        ? result.CustomerMessage
        : undefined,
  };
}

