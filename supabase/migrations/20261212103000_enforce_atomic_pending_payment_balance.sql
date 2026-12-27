-- Enforce pending rent-payment balance limits inside the database.
-- The charge row lock serializes concurrent pending claims for the same charge.
-- This migration is intentionally delivered in the safety PR branch; it is not
-- applied to the production Supabase project by this commit.

-- A verified Auth identity may belong to only one tenant row across all
-- organizations. This closes the race where simultaneous invitation/linking
-- requests could attach one login to two tenants. NULL remains valid for
-- tenants who have not been invited or linked yet.
create unique index if not exists tenants_auth_user_id_unique
  on public.tenants (auth_user_id)
  where auth_user_id is not null;

create or replace function private.is_org_staff(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.organization_members m
    where m.organization_id = target_org
      and m.user_id = (select auth.uid())
      and m.role in (
        'landlord'::public.app_role,
        'property_manager'::public.app_role,
        'accountant'::public.app_role,
        'platform_admin'::public.app_role
      )
  );
$function$;

create or replace function private.enforce_pending_payment_balance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_charge public.rent_charges%rowtype;
  v_pending numeric := 0;
  v_remaining numeric := 0;
  v_is_staff boolean;
  v_is_service_role boolean := coalesce((select auth.jwt() ->> 'role'), '') = 'service_role';
begin
  -- Confirmed, failed and reversed transitions do not create a new claim.
  if new.status <> 'pending' then
    return new;
  end if;

  if (select auth.uid()) is null and not v_is_service_role then
    raise exception 'Authenticated payment submission required'
      using errcode = '28000';
  end if;

  -- The service role is reserved for trusted server-side payment initiation.
  -- It may create only an unpaid M-Pesa claim; it is still subject to the
  -- active-lease, charge ownership and outstanding-balance checks below.
  if v_is_service_role and (
    new.method <> 'mpesa'
    or new.recorded_by is not null
    or new.paid_at is not null
  ) then
    raise exception 'Service-role pending payments are restricted to unpaid M-Pesa claims'
      using errcode = '42501';
  end if;

  v_is_staff := private.is_org_staff(new.organization_id);

  -- Non-staff, non-service callers must be the tenant linked to this exact active lease.
  if not v_is_staff and not v_is_service_role and not exists (
    select 1
    from public.tenants t
    join public.leases l
      on l.tenant_id = t.id
     and l.organization_id = t.organization_id
    where t.id = new.tenant_id
      and t.organization_id = new.organization_id
      and t.auth_user_id = (select auth.uid())
      and l.id = (
        select rc.lease_id
        from public.rent_charges rc
        where rc.id = new.rent_charge_id
          and rc.organization_id = new.organization_id
      )
      and l.status = 'active'
  ) then
    raise exception 'Payment claim is not linked to the authenticated tenant'
      using errcode = '42501';
  end if;

  -- Lock the charge before reading pending claims. Every pending insert/update
  -- for this charge takes the same lock, preventing concurrent over-claims.
  select rc.*
    into v_charge
  from public.rent_charges rc
  join public.leases l
    on l.id = rc.lease_id
   and l.organization_id = rc.organization_id
  where rc.id = new.rent_charge_id
    and rc.organization_id = new.organization_id
    and l.tenant_id = new.tenant_id
    and l.status = 'active'
  for update of rc;

  if not found then
    raise exception 'No active rent charge exists for this tenant'
      using errcode = '23514';
  end if;

  if v_charge.status in ('paid', 'waived') then
    raise exception 'This rent charge cannot accept another payment claim'
      using errcode = '23514';
  end if;

  select coalesce(sum(p.amount), 0)
    into v_pending
  from public.payments p
  where p.rent_charge_id = new.rent_charge_id
    and p.organization_id = new.organization_id
    and p.status = 'pending'
    and p.id <> new.id;

  v_remaining := greatest(
    0,
    v_charge.amount - coalesce(v_charge.amount_paid, 0) - v_pending
  );

  if new.amount is null or new.amount <= 0 or new.amount > v_remaining then
    raise exception 'Pending payment claims exceed the outstanding rent balance'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.enforce_pending_payment_balance() from public, anon, authenticated;

drop trigger if exists payments_enforce_pending_balance on public.payments;
create trigger payments_enforce_pending_balance
before insert or update of
  organization_id,
  rent_charge_id,
  tenant_id,
  amount,
  status
on public.payments
for each row
execute function private.enforce_pending_payment_balance();

-- A tenant may read only payments attached to a rent charge on that same
-- tenant's lease. This prevents a malformed/staff-created row from exposing
-- another tenant's payment through a mismatched tenant_id/rent_charge_id pair.
drop policy if exists "Tenants view their own payments" on public.payments;

create policy "Tenants view their own payments"
on public.payments
for select
to authenticated
using (
  exists (
    select 1
    from public.tenants t
    join public.leases l
      on l.tenant_id = t.id
     and l.organization_id = t.organization_id
    join public.rent_charges rc
      on rc.lease_id = l.id
     and rc.organization_id = l.organization_id
    where t.id = payments.tenant_id
      and t.organization_id = payments.organization_id
      and t.auth_user_id = (select auth.uid())
      and rc.id = payments.rent_charge_id
  )
);

-- Invitation-only pilot: close the direct PostgREST workspace-provisioning path.
-- The application no longer calls this RPC. Landlord workspaces and memberships
-- must be provisioned by the trusted pilot administration workflow.
drop policy if exists "Authenticated users can create their own organization" on public.organizations;
revoke insert on table public.organizations from anon, authenticated;

drop policy if exists "Organization creators can add themselves as landlord" on public.organization_members;
revoke insert, update, delete on table public.organization_members from anon, authenticated;

revoke all on function public.create_workspace_for_current_user(text)
  from public, anon, authenticated, service_role;
revoke all on function private.create_workspace_for_current_user_impl(text)
  from public, anon, authenticated, service_role;

-- Trusted, service-role-only provisioning for invitation-only landlord pilots.
-- This function is called only after the server has sent/verified an Auth invite.
create or replace function public.provision_invited_landlord_workspace(
  p_user_id uuid,
  p_name text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invited_at timestamptz;
  v_invitation_role text;
  v_organization_id uuid;
  v_name text := btrim(coalesce(p_name, ''));
begin
  if p_user_id is null then
    raise exception 'Invited user is required' using errcode = '22023';
  end if;
  if length(v_name) < 2 or length(v_name) > 100 then
    raise exception 'Workspace name must be between 2 and 100 characters' using errcode = '22023';
  end if;

  select u.invited_at, u.raw_app_meta_data ->> 'propertyos_invitation_role'
    into v_invited_at, v_invitation_role
  from auth.users u
  where u.id = p_user_id;

  if not found or v_invited_at is null or v_invitation_role is distinct from 'landlord' then
    raise exception 'A landlord-specific Auth invitation is required' using errcode = '42501';
  end if;

  select m.organization_id into v_organization_id
  from public.organization_members m
  where m.user_id = p_user_id
    and m.role = 'landlord'::public.app_role
  order by m.created_at asc
  limit 1;

  if v_organization_id is not null then
    return v_organization_id;
  end if;

  if exists (
    select 1 from public.organization_members m
    where m.user_id = p_user_id
  ) then
    raise exception 'User already has a different workspace membership' using errcode = '23505';
  end if;

  insert into public.organizations (name, created_by)
  values (v_name, p_user_id)
  returning id into v_organization_id;

  insert into public.organization_members (organization_id, user_id, role)
  values (v_organization_id, p_user_id, 'landlord'::public.app_role);

  return v_organization_id;
end;
$$;

revoke all on function public.provision_invited_landlord_workspace(uuid, text)
  from public, anon, authenticated;
grant execute on function public.provision_invited_landlord_workspace(uuid, text)
  to service_role;

-- All payment writes must go through trusted server actions or the
-- security-definer recording RPCs. The tenant claim feature is disabled until
-- its evidence and approval workflow is ready.
drop policy if exists "Staff manage payments" on public.payments;
drop policy if exists "Tenants create pending payments" on public.payments;
create policy "Staff view payments"
on public.payments
for select
to authenticated
using (private.is_org_staff(organization_id));

revoke insert, update, delete on table public.payments from anon, authenticated;

-- Manual payment RPCs are the only authenticated write path. SECURITY DEFINER
-- is safe here because each function verifies the caller's org staff role,
-- validates inputs, locks the rent charge, and preserves pending M-Pesa
-- reservations before recording confirmed money.
create or replace function public.record_cash_rent_payment(
  p_organization_id uuid,
  p_rent_charge_id uuid,
  p_amount numeric,
  p_received_from text default null,
  p_reference text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_charge public.rent_charges%rowtype;
  v_tenant_id uuid;
  v_new_paid numeric;
  v_pending numeric := 0;
  v_payment_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not private.is_org_staff(p_organization_id) then
    raise exception 'Workspace access denied' using errcode = '42501';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 999999999999 then
    raise exception 'Invalid cash payment amount' using errcode = '22023';
  end if;
  if p_received_from is not null and char_length(btrim(p_received_from)) > 120 then
    raise exception 'Payer name is too long' using errcode = '22023';
  end if;
  if p_reference is not null and char_length(btrim(p_reference)) > 120 then
    raise exception 'Receipt reference is too long' using errcode = '22023';
  end if;

  select * into v_charge
  from public.rent_charges
  where id = p_rent_charge_id and organization_id = p_organization_id
  for update;
  if not found then
    raise exception 'Rent charge not found' using errcode = 'P0002';
  end if;
  if v_charge.status in ('paid', 'waived') then
    raise exception 'This rent charge cannot accept another payment' using errcode = '23514';
  end if;

  select coalesce(sum(p.amount), 0) into v_pending
  from public.payments p
  where p.organization_id = p_organization_id
    and p.rent_charge_id = p_rent_charge_id
    and p.status = 'pending';

  if p_amount > (v_charge.amount - v_charge.amount_paid - v_pending) then
    raise exception 'Cash payment exceeds the unreserved outstanding balance' using errcode = '22023';
  end if;

  select l.tenant_id into v_tenant_id
  from public.leases l
  where l.id = v_charge.lease_id and l.organization_id = p_organization_id;
  if v_tenant_id is null then
    raise exception 'Tenant not found for rent charge' using errcode = 'P0002';
  end if;

  v_new_paid := v_charge.amount_paid + p_amount;
  insert into public.payments (
    organization_id, rent_charge_id, tenant_id, amount, currency,
    method, status, paid_at, recorded_by, notes
  ) values (
    p_organization_id, p_rent_charge_id, v_tenant_id, p_amount, 'KES',
    'cash', 'confirmed', now(), v_user_id,
    concat_ws(' · ',
      case when nullif(btrim(p_received_from), '') is not null then 'Received from: ' || btrim(p_received_from) end,
      case when nullif(btrim(p_reference), '') is not null then 'Receipt/reference: ' || btrim(p_reference) end,
      'Cash recorded by landlord'
    )
  ) returning id into v_payment_id;

  update public.rent_charges
  set amount_paid = v_new_paid,
      status = case when v_new_paid >= v_charge.amount then 'paid' else 'partially_paid' end,
      updated_at = now()
  where id = v_charge.id and organization_id = p_organization_id;
  return v_payment_id;
end;
$function$;

create or replace function public.record_manual_rent_payment(
  p_organization_id uuid,
  p_rent_charge_id uuid,
  p_amount numeric,
  p_method text,
  p_reference text default null,
  p_received_from text default null,
  p_notes text default null,
  p_paid_at timestamptz default now()
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_charge public.rent_charges%rowtype;
  v_tenant_id uuid;
  v_new_paid numeric;
  v_pending numeric := 0;
  v_payment_id uuid;
  v_ref text := nullif(btrim(p_reference), '');
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not private.is_org_staff(p_organization_id) then
    raise exception 'Workspace access denied' using errcode = '42501';
  end if;
  if p_method not in ('bank', 'cash', 'card', 'check', 'other') then
    raise exception 'Unsupported manual payment method' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 999999999999 then
    raise exception 'Invalid payment amount' using errcode = '22023';
  end if;
  if length(coalesce(p_received_from, '')) > 120
     or length(coalesce(p_notes, '')) > 1000
     or length(coalesce(v_ref, '')) > 120 then
    raise exception 'Payment details too long' using errcode = '22023';
  end if;
  if p_paid_at is null or p_paid_at > now() + interval '5 minutes' then
    raise exception 'Invalid payment date' using errcode = '22023';
  end if;

  select * into v_charge
  from public.rent_charges
  where id = p_rent_charge_id and organization_id = p_organization_id
  for update;
  if not found then
    raise exception 'Rent charge not found' using errcode = 'P0002';
  end if;
  if v_charge.status in ('paid', 'waived') then
    raise exception 'This rent charge cannot accept another payment' using errcode = '23514';
  end if;

  select coalesce(sum(p.amount), 0) into v_pending
  from public.payments p
  where p.organization_id = p_organization_id
    and p.rent_charge_id = p_rent_charge_id
    and p.status = 'pending';

  if p_amount > (v_charge.amount - v_charge.amount_paid - v_pending) then
    raise exception 'Payment exceeds the unreserved outstanding balance' using errcode = '22023';
  end if;

  select l.tenant_id into v_tenant_id
  from public.leases l
  where l.id = v_charge.lease_id and l.organization_id = p_organization_id;
  if v_tenant_id is null then
    raise exception 'Tenant not found for rent charge' using errcode = 'P0002';
  end if;
  if v_ref is not null and exists (
    select 1 from public.payments p
    where p.organization_id = p_organization_id
      and p.method = p_method
      and p.provider_reference = v_ref
      and p.status = 'confirmed'
  ) then
    raise exception 'Payment reference already recorded' using errcode = '23505';
  end if;

  v_new_paid := v_charge.amount_paid + p_amount;
  insert into public.payments (
    organization_id, rent_charge_id, tenant_id, amount, currency,
    method, status, provider_reference, paid_at, recorded_by, notes
  ) values (
    p_organization_id, p_rent_charge_id, v_tenant_id, p_amount, 'KES',
    p_method, 'confirmed', v_ref, p_paid_at, v_user_id,
    concat_ws(' · ', nullif(btrim(p_received_from), ''), nullif(btrim(p_notes), ''),
      'Manually recorded by landlord')
  ) returning id into v_payment_id;

  update public.rent_charges
  set amount_paid = v_new_paid,
      status = case when v_new_paid >= v_charge.amount then 'paid' else 'partially_paid' end,
      updated_at = now()
  where id = v_charge.id and organization_id = p_organization_id;
  return v_payment_id;
end;
$function$;

create or replace function public.confirm_mpesa_sandbox_payment(
  p_checkout_id text,
  p_receipt text,
  p_paid_amount numeric
)
returns text
language plpgsql
security definer
set search_path = 'pg_catalog', 'public'
as $function$
declare
  v_payment public.payments%rowtype;
  v_charge public.rent_charges%rowtype;
  v_pending numeric := 0;
  v_new_paid numeric;
begin
  select * into v_payment
  from public.payments
  where provider_checkout_id = p_checkout_id
    and method = 'mpesa'
  for update;

  if not found then
    return 'unmatched';
  end if;
  if v_payment.status <> 'pending' then
    return 'duplicate';
  end if;

  if p_paid_amount is null or p_paid_amount <> v_payment.amount
     or p_receipt is null or length(p_receipt) = 0 then
    update public.payments
    set notes = 'Reconciliation required: Daraja callback amount or receipt did not match; pending balance remains reserved.'
    where id = v_payment.id;
    return 'mismatch';
  end if;

  select * into v_charge
  from public.rent_charges
  where id = v_payment.rent_charge_id
    and organization_id = v_payment.organization_id
  for update;

  if not found then
    raise exception 'Rent charge not found for M-Pesa payment';
  end if;

  select coalesce(sum(p.amount), 0) into v_pending
  from public.payments p
  where p.organization_id = v_payment.organization_id
    and p.rent_charge_id = v_payment.rent_charge_id
    and p.status = 'pending'
    and p.id <> v_payment.id;

  if v_payment.amount > (v_charge.amount - v_charge.amount_paid - v_pending) then
    update public.payments
    set notes = 'Reconciliation required: callback balance conflict; pending balance remains reserved.'
    where id = v_payment.id;
    return 'balance_conflict';
  end if;

  if exists (
    select 1 from public.payments p
    where p.method = 'mpesa'
      and p.provider_reference = p_receipt
      and p.status = 'confirmed'
      and p.id <> v_payment.id
  ) then
    update public.payments
    set notes = 'Reconciliation required: Daraja receipt was already recorded; pending balance remains reserved.'
    where id = v_payment.id;
    return 'duplicate_receipt';
  end if;

  v_new_paid := v_charge.amount_paid + v_payment.amount;
  update public.rent_charges
  set amount_paid = v_new_paid,
      status = case when v_new_paid >= v_charge.amount then 'paid' else 'partially_paid' end,
      updated_at = now()
  where id = v_charge.id;

  update public.payments
  set status = 'confirmed',
      provider_reference = p_receipt,
      paid_at = now(),
      notes = 'Daraja sandbox callback verified.'
  where id = v_payment.id;

  return 'confirmed';
end;
$function$;

-- Authenticated clients may read scoped payment history, but every write is
-- performed by a role-checked recording RPC or a trusted service-role action.
drop policy if exists "Staff manage payments" on public.payments;
drop policy if exists "Tenants create pending payments" on public.payments;
drop policy if exists "Staff view payments" on public.payments;
create policy "Staff view payments"
on public.payments
for select
to authenticated
using (private.is_org_staff(organization_id));

revoke insert, update, delete on table public.payments from anon, authenticated;

revoke all on function public.record_cash_rent_payment(uuid, uuid, numeric, text, text)
  from public, anon;
grant execute on function public.record_cash_rent_payment(uuid, uuid, numeric, text, text)
  to authenticated;

revoke all on function public.record_manual_rent_payment(uuid, uuid, numeric, text, text, text, text, timestamptz)
  from public, anon;
grant execute on function public.record_manual_rent_payment(uuid, uuid, numeric, text, text, text, text, timestamptz)
  to authenticated;

revoke all on function public.confirm_mpesa_sandbox_payment(text, text, numeric)
  from public, anon, authenticated;
grant execute on function public.confirm_mpesa_sandbox_payment(text, text, numeric)
  to service_role;

-- Validate dates only when a rent charge is inserted or its date fields
-- change. This deliberately permits payment/status updates to legacy rows that
-- already contain malformed dates, so a real pending payment can still settle
-- after provider reconciliation.
create or replace function private.validate_rent_charge_dates()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if new.billing_period < date '2000-01-01'
     or new.billing_period >= date '2100-01-01'
     or extract(day from new.billing_period) <> 1 then
    raise exception 'Billing period must be the first day of a plausible month' using errcode = '22023';
  end if;

  if new.due_date < new.billing_period
     or new.due_date > (new.billing_period + interval '2 months' - interval '1 day')::date then
    raise exception 'Due date must fall within the billing month or following month' using errcode = '22023';
  end if;

  return new;
end;
$function$;

drop trigger if exists rent_charges_validate_dates on public.rent_charges;
create trigger rent_charges_validate_dates
before insert or update of billing_period, due_date
on public.rent_charges
for each row execute function private.validate_rent_charge_dates();

revoke all on function private.validate_rent_charge_dates() from public, anon, authenticated, service_role;
