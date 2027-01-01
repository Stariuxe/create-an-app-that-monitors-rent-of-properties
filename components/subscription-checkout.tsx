"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";

type Plan = { code: string; display_name: string; price_kes: number; duration_days: number };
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
  plans,
  subscription,
}: {
  organizationId: string;
  organizationName: string;
  plans: Plan[];
  subscription: Subscription;
}) {
  const router = useRouter();
  const [phone, setPhone] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  async function startCheckout(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const response = await fetch("/api/subscriptions/checkout", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ organizationId, planCode: plans[0]?.code, phone }),
      });
      const result = await response.json();
      if (response.status === 202) {
        setMessage(result.message || "Payment request submitted. Check your phone.");
      } else {
        setError(result.error || "Checkout could not be started. Please try again.");
      }
    } catch {
      setError("We could not reach the payment service. Check your connection and try again.");
    } finally {
      setBusy(false);
    }
  }

  const active = subscription?.status === "active" && new Date(subscription.current_period_end).getTime() > Date.now();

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
          <>
            <p style={{ color: "#687573", lineHeight: 1.7 }}>No active paid subscription is recorded for this workspace yet.</p>
            <p style={{ color: "#687573", fontSize: 13 }}>Choose the founding offer to activate your subscription after M-Pesa confirms payment.</p>
          </>
        )}
        <button type="button" onClick={() => router.refresh()} style={{ marginTop: 8, border: "1px solid #b9c9bd", borderRadius: 8, background: "transparent", padding: "10px 14px", color: "#173b32", fontWeight: 700 }}>Refresh status</button>
      </section>

      <section style={{ background: "#173b32", color: "#fff", borderRadius: 16, padding: 26, boxShadow: "0 16px 36px rgba(19,44,42,.12)" }}>
        <p style={{ color: "#b8d8c8", fontSize: 11, letterSpacing: 2, fontWeight: 800, marginTop: 0 }}>FOUNDING LANDLORD OFFER</p>
        <h2 style={{ fontSize: 26, margin: "8px 0" }}>{plans[0]?.display_name || "Founding Landlord"}</h2>
        <p style={{ fontSize: 38, fontWeight: 800, letterSpacing: -1, margin: "12px 0 4px" }}>KES {Number(plans[0]?.price_kes ?? 1500).toLocaleString("en-KE")}<span style={{ fontSize: 14, fontWeight: 500, color: "#c8d8d0" }}> / {plans[0]?.duration_days ?? 30} days</span></p>
        <p style={{ color: "#d5e4dc", lineHeight: 1.65, fontSize: 14 }}>A simple monthly starting offer for {organizationName}, with the core tools to manage your portfolio.</p>
        <ul style={{ color: "#e1eee7", paddingLeft: 20, lineHeight: 1.9, fontSize: 14 }}>
          <li>Property and unit records</li>
          <li>Tenant, lease and rent tracking</li>
          <li>Payment records and portfolio overview</li>
          <li>Secure workspace access</li>
        </ul>
        <form onSubmit={startCheckout} style={{ marginTop: 22 }}>
          <label htmlFor="subscription-phone" style={{ display: "block", fontSize: 13, marginBottom: 8, color: "#e1eee7" }}>M-Pesa phone number</label>
          <input id="subscription-phone" type="tel" inputMode="tel" autoComplete="tel" required maxLength={20} placeholder="07xx xxx xxx" value={phone} onChange={(event) => setPhone(event.target.value)} style={{ width: "100%", boxSizing: "border-box", padding: 13, border: "1px solid #739487", borderRadius: 8, background: "#fff", color: "#173b32", fontSize: 16 }} />
          <button disabled={busy || plans.length === 0 || active} type="submit" style={{ width: "100%", marginTop: 12, padding: 14, border: 0, borderRadius: 8, background: busy ? "#93a99e" : "#b9e0c9", color: "#173b32", fontWeight: 800, cursor: busy ? "wait" : "pointer" }}>{busy ? "Starting secure checkout…" : active ? "Subscription active" : "Pay with M-Pesa →"}</button>
        </form>
        {message && <p role="status" style={{ marginTop: 14, padding: 12, borderRadius: 8, background: "rgba(185,224,201,.15)", color: "#e4f4e9", lineHeight: 1.6 }}>{message}</p>}
        {error && <p role="alert" style={{ marginTop: 14, padding: 12, borderRadius: 8, background: "rgba(255,220,210,.14)", color: "#ffe3dc", lineHeight: 1.6 }}>{error}</p>}
        <p style={{ color: "#c8d8d0", fontSize: 11, lineHeight: 1.6, marginBottom: 0 }}>Your subscription activates only after the payment callback is matched and verified. Never share your M-Pesa PIN with PropertyOS.</p>
      </section>
    </div>
  );
}
