import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { signOut } from "@/app/dashboard/actions";
import { createMaintenanceRequest, reportRentPayment } from "./actions";

const money = (value: number) =>
  new Intl.NumberFormat("en-KE", { style: "currency", currency: "KES", maximumFractionDigits: 0 }).format(value);

export default async function TenantPortalPage({ searchParams }: { searchParams: Promise<{ success?: string; error?: string }> }) {
  const params = await searchParams;
  const supabase = await createClient();
  const { data: authData, error: authError } = await supabase.auth.getUser();
  const user = authData.user;
  if (authError || !user) redirect("/login?next=%2Ftenant-portal");

  // A tenant may only see tenant records explicitly linked to their verified
  // Supabase Auth user. Never accept a tenant ID from the URL or form.
  const { data: tenants, error: tenantError } = await supabase
    .from("tenants")
    .select("id,organization_id,full_name")
    .eq("auth_user_id", user.id);

  if (tenantError) {
    return <main style={{ minHeight: "100vh", padding: 32, background: "#f3f5ef", color: "#183b32" }}>
      <h1>Your tenant portal</h1><p>We could not load your account. Please refresh or contact your property manager.</p>
    </main>;
  }

  if (!tenants?.length) {
    return <main style={{ minHeight: "100vh", padding: 32, background: "#f3f5ef", color: "#183b32" }}>
      <h1>Your tenant portal</h1><p>Your account is signed in, but it has not yet been linked to a tenant record. Please ask your landlord to connect your account.</p>
      <form action={signOut}><button type="submit">Sign out</button></form>
    </main>;
  }

  const tenantIds = tenants.map((tenant) => tenant.id);
  const organizationIds = [...new Set(tenants.map((tenant) => tenant.organization_id))];
  const [{ data: leases, error: leaseError }, { data: instructions, error: instructionsError }] = await Promise.all([
    supabase.from("leases")
      .select("id,organization_id,unit_id,tenant_id,start_date,end_date,monthly_rent,rent_due_day,status,units(unit_number,properties(name,address,county))")
      .in("tenant_id", tenantIds)
      .in("organization_id", organizationIds)
      .eq("status", "active"),
    supabase.from("property_payment_instructions")
      .select("organization_id,method,label,beneficiary_name,bank_name,account_name,account_number,paybill_number,till_number,phone_number,account_reference,instructions")
      .in("organization_id", organizationIds)
      .eq("is_active", true),
  ]);

  const activeLeases = leases ?? [];
  const leaseIds = activeLeases.map((lease) => lease.id);
  const { data: charges, error: chargesError } = leaseIds.length
    ? await supabase.from("rent_charges")
        .select("id,organization_id,lease_id,billing_period,due_date,amount,amount_paid,status")
        .in("lease_id", leaseIds)
        .in("organization_id", organizationIds)
        .order("due_date", { ascending: false })
        .limit(100)
    : { data: [], error: null };

  const [{ data: paymentRows, error: paymentError }, { data: maintenanceRows, error: maintenanceError }] = await Promise.all([
    supabase.from("payments").select("id,rent_charge_id,amount,method,status,provider_reference,created_at").in("tenant_id", tenantIds).in("organization_id", organizationIds).order("created_at", { ascending: false }).limit(50),
    supabase.from("maintenance_requests").select("id,title,description,priority,status,reported_at,unit_id").in("tenant_id", tenantIds).in("organization_id", organizationIds).order("reported_at", { ascending: false }).limit(50),
  ]);

  const leaseErrorMessage = leaseError || chargesError || instructionsError || paymentError || maintenanceError;
  const chargeRows = charges ?? [];
  const paymentHistory = paymentRows ?? [];
  const maintenanceHistory = maintenanceRows ?? [];
  const pendingByCharge = paymentHistory.filter((payment) => payment.status === "pending").reduce((totals: Record<string, number>, payment) => {
    totals[payment.rent_charge_id] = (totals[payment.rent_charge_id] ?? 0) + Number(payment.amount || 0);
    return totals;
  }, {});
  const errors: Record<string, string> = {
    account: "We could not verify your tenant account. Please contact your property manager.",
    payment_validation: "Check the payment amount and method.",
    payment_charge: "That rent charge is not linked to your active lease.",
    payment_load: "We could not check pending payment reports. Refresh before submitting again.",
    payment_amount: "The amount exceeds the remaining balance after pending reports.",
    payment_save: "Your payment report could not be saved. Please try again.",
    maintenance_validation: "Enter a clear title, description and priority.",
    maintenance_lease: "Select one of your active leases.",
    maintenance_save: "Your maintenance request could not be saved. Please try again.",
  };
  const successes: Record<string, string> = {
    payment_reported: "Payment reported. It remains pending until your landlord verifies it.",
    maintenance_reported: "Maintenance request submitted to your property manager.",
  };
  const outstanding = chargeRows.reduce((sum, charge) => sum + Math.max(0, Number(charge.amount) - Number(charge.amount_paid)), 0);

  return <main style={{ minHeight: "100vh", padding: "28px 5%", background: "linear-gradient(135deg,#f3f5ef,#e9eee8 55%,#f4f3ed)", color: "#183b32" }}>
    <header style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 16, padding: 18, background: "rgba(255,255,255,.8)", borderRadius: 14 }}>
      <div><strong style={{ fontSize: 20 }}>PropertyOS AI</strong><div style={{ fontSize: 12, color: "#687573" }}>TENANT PORTAL</div></div>
      <form action={signOut}><button type="submit" style={{ padding: "10px 14px", borderRadius: 6, border: "1px solid #cfd9d0", background: "white", color: "#183b32" }}>Sign out</button></form>
    </header>
    <section style={{ maxWidth: 1100, margin: "36px auto" }}>
      <p style={{ letterSpacing: 2, fontSize: 11, color: "#638a7e" }}>YOUR RENTAL HOME</p>
      <h1 style={{ fontSize: 36 }}>Welcome{tenants[0].full_name ? ", " + tenants[0].full_name : ""}.</h1>
      <p style={{ color: "#687573" }}>View your active lease, rent charges and the payment instructions shared by your landlord.</p>
      {params.error && <p role="alert" style={{ padding: 14, borderRadius: 8, background: "#f9e8e2", color: "#8a3829" }}>{errors[params.error] ?? "Something went wrong. Please refresh or contact your property manager."}</p>}
      {params.success && <p role="status" style={{ padding: 14, borderRadius: 8, background: "#e5f1e9", color: "#245a3e" }}>{successes[params.success] ?? "Saved."}</p>}
      {leaseErrorMessage && <p role="alert" style={{ padding: 14, borderRadius: 8, background: "#f9e8e2", color: "#8a3829" }}>Some account information could not be loaded. Please refresh or contact your property manager. Do not submit another payment report until the page has loaded successfully.</p>}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(210px,1fr))", gap: 16, margin: "24px 0" }}>
        <article style={{ padding: 20, background: "white", borderRadius: 12 }}><small>ACTIVE LEASES</small><h2>{activeLeases.length}</h2></article>
        <article style={{ padding: 20, background: "white", borderRadius: 12 }}><small>OUTSTANDING RENT</small><h2>{money(outstanding)}</h2></article>
        <article style={{ padding: 20, background: "white", borderRadius: 12 }}><small>RENT CHARGES</small><h2>{chargeRows.length}</h2></article>
      </div>
      <section style={{ padding: 22, background: "white", borderRadius: 12, marginBottom: 18 }}>
        <h2>Your active lease</h2>
        {!activeLeases.length ? <p>No active lease is linked to your tenant account yet. Please contact your property manager.</p> : activeLeases.map((lease) => {
          const unit = Array.isArray(lease.units) ? lease.units[0] : lease.units;
          const property = unit && (Array.isArray(unit.properties) ? unit.properties[0] : unit.properties);
          return <article key={lease.id} style={{ padding: 14, marginTop: 12, border: "1px solid #e3e9e3", borderRadius: 8 }}>
            <strong>{property?.name ?? "Rental property"} · Unit {unit?.unit_number ?? "—"}</strong>
            <p>{property?.address ?? property?.county ?? ""}</p>
            <p>Monthly rent: <strong>{money(Number(lease.monthly_rent))}</strong></p>
            <p>Lease starts: {lease.start_date} · Due day: {lease.rent_due_day}</p>
          </article>;
        })}
      </section>
      <section style={{ padding: 22, background: "white", borderRadius: 12, marginBottom: 18 }}>
        <h2>Rent charges</h2>
        {!chargeRows.length ? <p>No rent charges are currently available.</p> : <div style={{ overflowX: "auto" }}><table style={{ width: "100%", borderCollapse: "collapse", textAlign: "left" }}>
          <thead><tr><th style={{ padding: 10 }}>Period</th><th style={{ padding: 10 }}>Due date</th><th style={{ padding: 10 }}>Amount</th><th style={{ padding: 10 }}>Paid</th><th style={{ padding: 10 }}>Balance</th><th style={{ padding: 10 }}>Status</th><th style={{ padding: 10 }}>Report payment</th></tr></thead>
          <tbody>{chargeRows.map((charge) => <tr key={charge.id} style={{ borderTop: "1px solid #e3e9e3" }}>
            <td style={{ padding: 10 }}>{String(charge.billing_period).slice(0, 7)}</td><td style={{ padding: 10 }}>{charge.due_date}</td><td style={{ padding: 10 }}>{money(Number(charge.amount))}</td><td style={{ padding: 10 }}>{money(Number(charge.amount_paid))}</td><td style={{ padding: 10 }}>{money(Math.max(0, Number(charge.amount) - Number(charge.amount_paid)))}</td><td style={{ padding: 10 }}>{charge.status}{pendingByCharge[charge.id] ? <div style={{ fontSize: 11, color: "#8a5a1f" }}>KES {pendingByCharge[charge.id].toLocaleString("en-KE")} pending review</div> : null}</td><td style={{ padding: 10, minWidth: 250 }}>{Math.max(0, Number(charge.amount) - Number(charge.amount_paid) - (pendingByCharge[charge.id] ?? 0)) > 0 ? <form action={reportRentPayment} style={{ display: "grid", gap: 6 }}><input type="hidden" name="rent_charge_id" value={charge.id}/><input name="amount" type="number" min="0.01" step="0.01" max={Math.max(0, Number(charge.amount) - Number(charge.amount_paid) - (pendingByCharge[charge.id] ?? 0))} required aria-label="Payment amount in KES" placeholder="Amount (KES)" style={{ padding: 8, border: "1px solid #cfd9d0", borderRadius: 6 }}/><select name="method" required aria-label="Payment method" style={{ padding: 8, border: "1px solid #cfd9d0", borderRadius: 6 }}><option value="mpesa">M-Pesa</option><option value="bank">Bank transfer</option><option value="cash">Cash</option><option value="card">Card</option><option value="check">Cheque</option><option value="other">Other</option></select><input name="reference" maxLength={100} aria-label="Payment reference (optional)" placeholder="Transaction reference (optional)" style={{ padding: 8, border: "1px solid #cfd9d0", borderRadius: 6 }}/><button type="submit" style={{ padding: 9, border: 0, borderRadius: 6, background: "#183b32", color: "#fff", fontWeight: 700 }}>Report payment</button></form> : <small style={{ color: "#687573" }}>{pendingByCharge[charge.id] ? "Awaiting landlord verification" : "No balance due"}</small>}</td>
          </tr>)}</tbody>
        </table></div>}
      </section>
      <section style={{ padding: 22, background: "white", borderRadius: 12, marginBottom: 18 }}>
        <h2>Payment reports</h2>
        <p style={{ color: "#687573" }}>Reports are not proof of payment. Your landlord must verify each report before it changes your rent balance. PropertyOS does not move money or confirm payments automatically.</p>
        {!paymentHistory.length ? <p>No payment reports yet.</p> : paymentHistory.map((payment) => <article key={payment.id} style={{ padding: 12, borderTop: "1px solid #e3e9e3" }}><b>{money(Number(payment.amount))} · {payment.method}</b><div style={{ fontSize: 13, color: "#687573" }}>{payment.status} · {new Date(payment.created_at).toLocaleString("en-KE")}{payment.provider_reference ? " · Ref: " + payment.provider_reference : ""}</div></article>)}
      </section>
      <section style={{ padding: 22, background: "white", borderRadius: 12, marginBottom: 18 }}>
        <h2>Request maintenance</h2>
        <p style={{ color: "#687573" }}>Tell your property manager about a repair or issue in your active rental unit.</p>
        {!activeLeases.length ? <p>A maintenance request becomes available once you have an active lease linked to your account.</p> : <form action={createMaintenanceRequest} style={{ display: "grid", gap: 10, maxWidth: 620 }}>
          <label style={{ display: "grid", gap: 5, fontSize: 13 }}>Rental unit<select name="lease_id" required style={{ padding: 11, border: "1px solid #cfd9d0", borderRadius: 6 }}>{activeLeases.map((lease) => { const unit = Array.isArray(lease.units) ? lease.units[0] : lease.units; const property = unit && (Array.isArray(unit.properties) ? unit.properties[0] : unit.properties); return <option key={lease.id} value={lease.id}>{property?.name ?? "Property"} · Unit {unit?.unit_number ?? "—"}</option>; })}</select></label>
          <label style={{ display: "grid", gap: 5, fontSize: 13 }}>Issue title<input name="title" required minLength={3} maxLength={160} placeholder="e.g. Leaking kitchen tap" style={{ padding: 11, border: "1px solid #cfd9d0", borderRadius: 6 }}/></label>
          <label style={{ display: "grid", gap: 5, fontSize: 13 }}>Describe the issue<textarea name="description" required minLength={5} maxLength={3000} rows={4} placeholder="Describe what happened and where it is located." style={{ padding: 11, border: "1px solid #cfd9d0", borderRadius: 6 }}/></label>
          <label style={{ display: "grid", gap: 5, fontSize: 13 }}>Priority<select name="priority" style={{ padding: 11, border: "1px solid #cfd9d0", borderRadius: 6 }}><option value="normal">Normal</option><option value="low">Low</option><option value="high">High</option><option value="urgent">Urgent</option></select></label>
          <button type="submit" style={{ padding: 12, border: 0, borderRadius: 6, background: "#183b32", color: "#fff", fontWeight: 700 }}>Submit maintenance request</button>
        </form>}
        <h3 style={{ marginTop: 24 }}>Your requests</h3>
        {!maintenanceHistory.length ? <p>No maintenance requests yet.</p> : maintenanceHistory.map((request) => <article key={request.id} style={{ padding: 12, borderTop: "1px solid #e3e9e3" }}><b>{request.title}</b><div style={{ fontSize: 13, color: "#687573" }}>{request.priority} priority · {request.status} · {new Date(request.reported_at).toLocaleDateString("en-KE")}</div>{request.description && <p style={{ marginBottom: 0 }}>{request.description}</p>}</article>)}
      </section>
      <section style={{ padding: 22, background: "white", borderRadius: 12 }}>
        <h2>Payment instructions</h2>
        <p style={{ color: "#687573" }}>Use only the payment details confirmed by your landlord. This portal does not initiate or confirm payments.</p>
        {!instructions?.length ? <p>No payment instructions have been shared yet. Contact your landlord before sending money.</p> : instructions.map((item, index) => <article key={index} style={{ padding: 14, border: "1px solid #e3e9e3", borderRadius: 8, marginTop: 10 }}>
          <strong>{item.label} · {item.method}</strong>
          {item.beneficiary_name && <p>Beneficiary: {item.beneficiary_name}</p>}
          {item.bank_name && <p>Bank: {item.bank_name}</p>}
          {item.account_name && <p>Account name: {item.account_name}</p>}
          {item.account_number && <p>Account number: {item.account_number}</p>}
          {item.paybill_number && <p>Paybill: {item.paybill_number}</p>}
          {item.till_number && <p>Till: {item.till_number}</p>}
          {item.phone_number && <p>Phone: {item.phone_number}</p>}
          {item.account_reference && <p>Reference: {item.account_reference}</p>}
          {item.instructions && <p>{item.instructions}</p>}
        </article>)}
      </section>
    </section>
  </main>;
}
