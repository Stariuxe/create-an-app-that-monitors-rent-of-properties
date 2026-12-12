-- Enforce pending rent-payment balance limits inside the database.
-- The charge row lock serializes concurrent pending claims for the same charge.
-- This migration is intentionally delivered in the safety PR branch; it is not
-- applied to the production Supabase project by this commit.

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

  select u.invited_at, u.raw_user_meta_data ->> 'propertyos_invitation_role'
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
