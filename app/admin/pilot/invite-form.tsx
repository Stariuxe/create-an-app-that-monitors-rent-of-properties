"use client";

import { useState, type FormEvent } from "react";

export default function InviteLandlordForm() {
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setMessage("");
    setError("");

    const form = event.currentTarget;
    const data = new FormData(form);
    try {
      const response = await fetch("/api/admin/pilot/invite-landlord", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: data.get("email"),
          full_name: data.get("full_name"),
          organization_name: data.get("organization_name"),
        }),
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok) {
        setError(String(result.error ?? "The invitation could not be completed."));
        return;
      }
      setMessage(String(result.message ?? "Landlord workspace provisioned."));
      form.reset();
    } catch {
      setError("The invitation service could not be reached. You can safely retry.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} style={{ display: "grid", gap: 14, maxWidth: 560 }}>
      <label style={{ display: "grid", gap: 6, fontSize: 13, fontWeight: 650 }}>
        Landlord full name
        <input name="full_name" required minLength={2} maxLength={100} autoComplete="name"
          style={{ padding: 12, border: "1px solid #cbd5d1", borderRadius: 8 }} />
      </label>
      <label style={{ display: "grid", gap: 6, fontSize: 13, fontWeight: 650 }}>
        Landlord email
        <input name="email" type="email" required maxLength={254} autoComplete="email"
          style={{ padding: 12, border: "1px solid #cbd5d1", borderRadius: 8 }} />
      </label>
      <label style={{ display: "grid", gap: 6, fontSize: 13, fontWeight: 650 }}>
        Workspace / property business name
        <input name="organization_name" required minLength={2} maxLength={100}
          style={{ padding: 12, border: "1px solid #cbd5d1", borderRadius: 8 }} />
      </label>
      <button type="submit" disabled={busy}
        style={{ padding: 13, border: 0, borderRadius: 8, background: busy ? "#789087" : "#183b32", color: "white", fontWeight: 750 }}>
        {busy ? "Provisioning invitation…" : "Send landlord invitation"}
      </button>
      {error ? <p role="alert" style={{ color: "#8a3829", background: "#f9e8e2", padding: 12, borderRadius: 8 }}>{error}</p> : null}
      {message ? <p role="status" style={{ color: "#245a3e", background: "#e5f1e9", padding: 12, borderRadius: 8 }}>{message}</p> : null}
      <p style={{ color: "#687573", fontSize: 12, lineHeight: 1.6 }}>
        This sends a real Supabase invitation email and creates a landlord workspace. Use only after the pilot administrator allowlist, email sender, and invitation redirect have been verified.
      </p>
    </form>
  );
}
