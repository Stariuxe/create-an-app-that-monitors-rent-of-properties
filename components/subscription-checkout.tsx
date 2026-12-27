"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";

type PayPalPlan = {
  id: string;
  name: string;
  amount: string;
  currencyCode: string;
  intervalUnit: string;
  intervalCount: number;
} | null;

type Subscription = {
  plan_code: string;
  display_name: string;
  status: string;
  current_period_start: string;
  current_period_end: string;
} | null;

export default function SubscriptionCheckout({
  organizationId,
  organizationName,
  planAvailable,
  paypalPlan,
  subscription,
}: {
  organizationId: string;
  organizationName: string;
  planAvailable: boolean;
  paypalPlan: PayPalPlan;
  subscription: Subscription;
}) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [message, setMessage] = useState("");

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    if (params.get("paypal") === "return") {
      setMessage("PayPal approval was returned. PropertyOS is waiting for PayPal's verified payment notification before activating access. Refresh this page shortly.");
    } else if (params.get("paypal") === "cancel") {
      setMessage("Checkout was cancelled. Your PropertyOS subscription has not been activated.");
    }
  }, []);

  async function startCheckout() {
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const response = await fetch("/api/subscriptions/paypal/checkout", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ organizationId, planCode: "founder" }),
      });
      const result = await response.json();
      if (!response.ok || typeof result.approvalUrl !== "string") {
        setError(result.error || "PayPal checkout could not be started.");
        return;
      }
      window.location.assign(result.approvalUrl);
    } catch {
      setError("We could not reach PayPal. No subscription access has been granted.");
    } finally {
      setBusy(false);
    }
  }

  const active = subscription?.status === "active" && new Date(subscription.current_period_end).getTime() > Date.now();
  const price = paypalPlan
    ? paypalPlan.currencyCode + " " + Number(paypalPlan.amount).toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    : "Not configured";

  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(min(100%,320px),1fr))", gap: 18, alignItems: "start" }}>
      <section style={{ background: "rgba(255,255,255,.78)", border: "1px solid #dce6dd", borderRadius: 16, padding: 24, boxShadow: "0 12px 30px rgba(19,44,42,.05)" }}>
        <h2 style={{ color: "#173b32", marginTop: 0 }}>Current subscription</h2>
        {active ? (
          <>
            <p style={{ color: "#26704e", fontWeight: 800 }}>{subscription?.display_name} · Active</p>
            <p style={{ color: "#687573", lineHeight: 1.7 }}>Your workspace is active until {new Date(subscription!.current_period_end).toLocaleDateString("en-KE", { day: "numeric", month: "short", year: "numeric" })}.</p>
          </>
        ) : (
          <p style={{ color: "#687573", lineHeight: 1.7 }}>No active paid subscription is recorded for this workspace yet.</p>
        )}
        <button type="button" onClick={() => router.refresh()} style={{ marginTop: 8, border: "1px solid #b9c9bd", borderRadius: 8, background: "transparent", padding: "10px 14px", color: "#173b32", fontWeight: 700 }}>Refresh status</button>
      </section>

      <section style={{ background: "#173b32", color: "#fff", borderRadius: 16, padding: 26, boxShadow: "0 16px 36px rgba(19,44,42,.12)" }}>
        <p style={{ color: "#b8d8c8", fontSize: 11, letterSpacing: 2, fontWeight: 800, marginTop: 0 }}>FOUNDING LANDLORD OFFER</p>
        <h2 style={{ fontSize: 26, margin: "8px 0" }}>{paypalPlan?.name || "Founding Landlord"}</h2>
        <p style={{ fontSize: 34, fontWeight: 800, letterSpacing: -1, margin: "12px 0 4px" }}>
          {price}
          <span style={{ fontSize: 14, fontWeight: 500, color: "#c8d8d0" }}> / {paypalPlan ? paypalPlan.intervalCount + " " + paypalPlan.intervalUnit.toLowerCase() : "monthly plan pending"}</span>
        </p>
        <p style={{ color: "#d5e4dc", lineHeight: 1.65, fontSize: 14 }}>Subscription for {organizationName}, billed securely through PayPal.</p>
        <ul style={{ color: "#e1eee7", paddingLeft: 20, lineHeight: 1.9, fontSize: 14 }}>
          <li>Property and unit records</li>
          <li>Tenant, lease and rent tracking</li>
          <li>Payment records and portfolio overview</li>
          <li>Secure workspace access</li>
        </ul>
        <button
          disabled={busy || !planAvailable || !paypalPlan || active}
          type="button"
          onClick={startCheckout}
          style={{ width: "100%", marginTop: 12, padding: 14, border: 0, borderRadius: 8, background: busy ? "#93a99e" : "#b9e0c9", color: "#173b32", fontWeight: 800, cursor: busy ? "wait" : "pointer" }}
        >
          {busy ? "Connecting to PayPal…" : active ? "Subscription active" : "Continue with PayPal →"}
        </button>
        {!paypalPlan && <p role="status" style={{ color: "#ffe3a8", fontSize: 12, lineHeight: 1.6 }}>PayPal plan and server credentials still need to be configured. Checkout is safely disabled.</p>}
        {!planAvailable && <p role="status" style={{ color: "#ffe3a8", fontSize: 12, lineHeight: 1.6 }}>The PropertyOS subscription catalog is not active. Checkout is disabled.</p>}
        {message && <p role="status" style={{ marginTop: 14, padding: 12, borderRadius: 8, background: "rgba(185,224,201,.15)", color: "#e4f4e9", lineHeight: 1.6 }}>{message}</p>}
        {error && <p role="alert" style={{ marginTop: 14, padding: 12, borderRadius: 8, background: "rgba(255,220,210,.14)", color: "#ffe3dc", lineHeight: 1.6 }}>{error}</p>}
        <p style={{ color: "#c8d8d0", fontSize: 11, lineHeight: 1.6, marginBottom: 0 }}>Access activates only after PayPal's webhook signature and the recurring payment amount are verified. Tenant rent collection remains separate.</p>
      </section>
    </div>
  );
}
