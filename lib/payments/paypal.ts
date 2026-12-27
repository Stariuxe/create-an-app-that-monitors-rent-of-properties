type PayPalEnvironment = "sandbox" | "live";

type PayPalConfig = {
  environment: PayPalEnvironment;
  clientId: string;
  clientSecret: string;
  webhookId: string;
};

export type PayPalPlanDetails = {
  id: string;
  name: string;
  status: string;
  amount: string;
  currencyCode: string;
  intervalUnit: string;
  intervalCount: number;
  totalCycles: number;
};

type PayPalLink = { href?: string; rel?: string; method?: string };

function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) throw new Error("Missing PayPal server configuration: " + name);
  return value;
}

function config(): PayPalConfig {
  const environment = process.env.PAYPAL_ENVIRONMENT ?? "sandbox";
  if (environment !== "sandbox" && environment !== "live") {
    throw new Error("PAYPAL_ENVIRONMENT must be sandbox or live");
  }
  return {
    environment,
    clientId: required("PAYPAL_CLIENT_ID"),
    clientSecret: required("PAYPAL_CLIENT_SECRET"),
    webhookId: required("PAYPAL_WEBHOOK_ID"),
  };
}

function apiOrigin(environment: PayPalEnvironment): string {
  return environment === "live"
    ? "https://api-m.paypal.com"
    : "https://api-m.sandbox.paypal.com";
}

async function accessToken(cfg = config()): Promise<string> {
  const credentials = Buffer.from(cfg.clientId + ":" + cfg.clientSecret).toString("base64");
  const response = await fetch(apiOrigin(cfg.environment) + "/v1/oauth2/token", {
    method: "POST",
    headers: {
      Authorization: "Basic " + credentials,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials",
    cache: "no-store",
    signal: AbortSignal.timeout(12000),
  });
  const body = await response.json().catch(() => null) as { access_token?: string } | null;
  if (!response.ok || !body?.access_token) {
    throw new Error("PayPal authentication failed (" + response.status + ")");
  }
  return body.access_token;
}

async function api<T>(path: string, init: RequestInit = {}, cfg = config()): Promise<T> {
  const token = await accessToken(cfg);
  const response = await fetch(apiOrigin(cfg.environment) + path, {
    ...init,
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
    cache: "no-store",
    signal: init.signal ?? AbortSignal.timeout(15000),
  });
  const body = await response.json().catch(() => null);
  if (!response.ok) {
    const detail = body && typeof body === "object" && "name" in body
      ? String((body as { name: unknown }).name)
      : "provider_error";
    throw new Error("PayPal request failed (" + response.status + "): " + detail);
  }
  return body as T;
}

export async function getPayPalPlan(planId: string): Promise<PayPalPlanDetails> {
  if (!/^P-[A-Z0-9]+(?:-[A-Z0-9]+)*$/.test(planId)) {
    throw new Error("PayPal subscription plan ID is invalid");
  }
  const plan = await api<{
    id: string;
    name: string;
    status: string;
    billing_cycles?: Array<{
      tenure_type?: string;
      frequency?: { interval_unit?: string; interval_count?: number };
      total_cycles?: number;
      pricing_scheme?: { fixed_price?: { value?: string; currency_code?: string } };
    }>;
  }>("/v1/billing/plans/" + encodeURIComponent(planId), { method: "GET" });

  const regular = (plan.billing_cycles ?? []).find((cycle) => cycle.tenure_type === "REGULAR");
  const price = regular?.pricing_scheme?.fixed_price;
  const intervalUnit = regular?.frequency?.interval_unit;
  const intervalCount = regular?.frequency?.interval_count;
  const totalCycles = regular?.total_cycles;
  if (
    plan.status !== "ACTIVE" ||
    !price?.value ||
    !price.currency_code ||
    !intervalUnit ||
    !Number.isInteger(intervalCount) ||
    totalCycles !== 0 ||
    Number(price.value) <= 0
  ) {
    throw new Error("PayPal plan is not active or has no valid recurring price");
  }
  return {
    id: plan.id,
    name: plan.name,
    status: plan.status,
    amount: price.value,
    currencyCode: price.currency_code,
    intervalUnit,
    intervalCount: intervalCount as number,
    totalCycles: totalCycles as number,
  };
}

export async function createPayPalSubscription(input: {
  planId: string;
  customId: string;
  email: string;
  returnUrl: string;
  cancelUrl: string;
}): Promise<{ id: string; approvalUrl: string }> {
  const body = await api<{ id?: string; links?: PayPalLink[] }>(
    "/v1/billing/subscriptions",
    {
      method: "POST",
      headers: { "PayPal-Request-Id": input.customId },
      body: JSON.stringify({
        plan_id: input.planId,
        custom_id: input.customId,
        subscriber: { email_address: input.email },
        application_context: {
          brand_name: "PropertyOS AI",
          locale: "en-GB",
          shipping_preference: "NO_SHIPPING",
          user_action: "SUBSCRIBE_NOW",
          return_url: input.returnUrl,
          cancel_url: input.cancelUrl,
        },
      }),
    },
  );
  const approval = body.links?.find((link) => link.rel === "approve")?.href;
  if (!body.id || !approval || !approval.startsWith("https://")) {
    throw new Error("PayPal did not return a valid subscription approval link");
  }
  return { id: body.id, approvalUrl: approval };
}

export async function getPayPalSubscription(subscriptionId: string): Promise<{
  id: string;
  plan_id: string;
  status: string;
  custom_id?: string;
  subscriber?: { email_address?: string };
  billing_info?: {
    last_payment?: { amount?: { value?: string; currency_code?: string }; time?: string };
    next_billing_time?: string;
  };
}> {
  if (!/^I-[A-Z0-9]+$/.test(subscriptionId)) throw new Error("Invalid PayPal subscription ID");
  return api("/v1/billing/subscriptions/" + encodeURIComponent(subscriptionId), { method: "GET" });
}

export async function verifyPayPalWebhook(input: {
  authAlgo: string;
  certUrl: string;
  transmissionId: string;
  transmissionSig: string;
  transmissionTime: string;
  event: unknown;
}): Promise<boolean> {
  const cfg = config();
  const result = await api<{ verification_status?: string }>(
    "/v1/notifications/verify-webhook-signature",
    {
      method: "POST",
      body: JSON.stringify({
        auth_algo: input.authAlgo,
        cert_url: input.certUrl,
        transmission_id: input.transmissionId,
        transmission_sig: input.transmissionSig,
        transmission_time: input.transmissionTime,
        webhook_id: cfg.webhookId,
        webhook_event: input.event,
      }),
    },
    cfg,
  );
  return result.verification_status === "SUCCESS";
}
