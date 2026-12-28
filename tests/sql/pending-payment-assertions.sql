alter table public.payments disable row level security;
grant insert, update on public.payments to authenticated, service_role;

do $$
begin
  begin
    insert into public.rent_charges (
      id, organization_id, lease_id, billing_period, due_date, amount, amount_paid, status
    ) values (
      '00000000-0000-0000-0000-000000000018',
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000004',
      date '2537-02-01', date '4363-05-31', 1000, 0, 'unpaid'
    );
    raise exception 'Expected implausible billing/due dates to be rejected';
  exception when data_exception then
    null;
  end;

  insert into public.rent_charges (
    id, organization_id, lease_id, billing_period, due_date, amount, amount_paid, status
  ) values (
    '00000000-0000-0000-0000-000000000019',
    '00000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000004',
    date '2026-12-01', date '2027-01-31', 1000, 0, 'unpaid'
  );
end $$;

-- The date trigger must not block a payment/status update on a legacy row.
update public.rent_charges
set amount_paid = 100, updated_at = now()
where id = '00000000-0000-0000-0000-00000000001a';

do $$
begin
  begin
    update public.rent_charges
    set due_date = date '4363-05-31'
    where id = '00000000-0000-0000-0000-00000000001a';
    raise exception 'Expected an invalid date-field update to be rejected';
  exception when data_exception then
    null;
  end;
end $$;

-- One Auth identity must never be linked to two tenant rows, including across
-- organizations. The partial unique index still permits unlinked tenants.
do $$
begin
  begin
    insert into public.tenants (id, organization_id, auth_user_id)
    values (
      '00000000-0000-0000-0000-000000000024',
      '00000000-0000-0000-0000-000000000099',
      '00000000-0000-0000-0000-000000000003'
    );
    raise exception 'Expected one Auth user to be limited to one tenant row';
  exception when unique_violation then
    null;
  end;
  if not exists (
    select 1 from pg_indexes
    where schemaname = 'public'
      and tablename = 'tenants'
      and indexname = 'tenants_auth_user_id_unique'
      and indexdef ilike '%UNIQUE%'
  ) then
    raise exception 'Expected the tenant Auth identity unique index to exist';
  end if;
end $$;

-- Exercise the trigger as separate Supabase JWT roles.
set role authenticated;
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000003"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';

insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000005',
        '00000000-0000-0000-0000-000000000002', 700, 'cash', 'pending');

do $$
begin
  insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
  values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000005',
          '00000000-0000-0000-0000-000000000002', 400, 'cash', 'pending');
  raise exception 'Expected over-balance claim to be rejected';
exception when check_violation then
  null;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000008"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000008';
do $$
begin
  insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
  values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000005',
          '00000000-0000-0000-0000-000000000002', 10, 'cash', 'pending');
  raise exception 'Expected another tenant payment claim to be rejected';
exception when insufficient_privilege then
  null;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000b"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$
begin
  insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
  values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000006',
          '00000000-0000-0000-0000-000000000002', 10, 'cash', 'pending');
  raise exception 'Expected caretaker payment claim to be rejected';
exception when insufficient_privilege then
  null;
end $$;

reset role;
set role service_role;
set request.jwt.claims = '{"role":"service_role"}';
set request.jwt.claim.sub = '';
insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status, provider_checkout_id)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000006',
        '00000000-0000-0000-0000-000000000002', 1000, 'mpesa', 'pending', 'checkout-6');

do $$
begin
  insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
  values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000009',
          '00000000-0000-0000-0000-000000000002', 10, 'cash', 'pending');
  raise exception 'Expected service-role non-M-Pesa claim to be rejected';
exception when insufficient_privilege then
  null;
end $$;

reset role;
do $$
begin
  if (select coalesce(sum(amount), 0) from public.payments
      where rent_charge_id = '00000000-0000-0000-0000-000000000005' and status = 'pending') <> 700 then
    raise exception 'Pending claim total did not preserve the expected balance';
  end if;
  if (select count(*) from public.payments
      where rent_charge_id = '00000000-0000-0000-0000-000000000006' and status = 'pending') <> 1 then
    raise exception 'Expected exactly one trusted M-Pesa pending claim';
  end if;
end $$;

select 'payment trigger authorization and balance assertions passed' as result;

-- The payment mutation functions reserve pending M-Pesa claims before
-- accepting manual cash/bank payments. They also enforce the staff role.
set role authenticated;
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
begin
  begin
    perform public.record_cash_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000005',
      301, 'Test payer', 'cash-over-reserved'
    );
    raise exception 'Expected cash payment above unreserved balance to be rejected';
  exception when data_exception then
    null;
  end;
  perform public.record_cash_rent_payment(
    '00000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000005',
    300, 'Test payer', 'cash-within-unreserved'
  );
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000010"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000010';
do $$
begin
  begin
    perform public.record_manual_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000006',
      1, 'cash', 'cash-during-mpesa-pending', 'Test payer', 'reserved balance', now()
    );
    raise exception 'Expected manual payment to respect pending M-Pesa reservation';
  exception when data_exception then
    null;
  end;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000b"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$
begin
  begin
    perform public.record_cash_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000005',
      1, 'Caretaker', 'not-authorized'
    );
    raise exception 'Expected caretaker cash recording to be rejected';
  exception when insufficient_privilege then
    null;
  end;
end $$;

reset role;
set role service_role;
set request.jwt.claims = '{"role":"service_role"}';
set request.jwt.claim.sub = '';
do $$
declare
  outcome text;
begin
  outcome := public.confirm_mpesa_sandbox_payment('checkout-6', 'receipt-6', 1000);
  if outcome <> 'confirmed' then
    raise exception 'Expected M-Pesa callback to confirm the reserved payment, got %', outcome;
  end if;
end $$;

reset role;
do $$
begin
  if (select coalesce(sum(amount), 0) from public.payments
      where rent_charge_id = '00000000-0000-0000-0000-000000000005' and status = 'pending') <> 700 then
    raise exception 'Manual cash recording must leave the tenant claim reservation intact';
  end if;
  if (select count(*) from public.payments
      where rent_charge_id = '00000000-0000-0000-0000-000000000006' and status = 'confirmed') <> 1 then
    raise exception 'Expected the reserved M-Pesa payment to confirm exactly once';
  end if;
end $$;

-- Re-enable production-equivalent RLS after trigger tests used temporary grants.
revoke insert, update, delete on public.payments from authenticated;
alter table public.payments enable row level security;


set role authenticated;

-- Invitation-only controls must block direct authenticated workspace creation.
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000b"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$
begin
  if has_table_privilege('authenticated', 'public.organizations', 'INSERT') then
    raise exception 'Authenticated role must not insert organizations directly';
  end if;
  if has_table_privilege('authenticated', 'public.organization_members', 'INSERT') then
    raise exception 'Authenticated role must not insert memberships directly';
  end if;
  if has_table_privilege('authenticated', 'public.organization_members', 'UPDATE')
     or has_table_privilege('authenticated', 'public.organization_members', 'DELETE') then
    raise exception 'Authenticated role must not change or delete memberships';
  end if;
  if has_table_privilege('authenticated', 'public.payments', 'INSERT')
     or has_table_privilege('authenticated', 'public.payments', 'UPDATE')
     or has_table_privilege('authenticated', 'public.payments', 'DELETE') then
    raise exception 'Authenticated clients must not directly mutate payment rows';
  end if;
  if has_function_privilege('authenticated', 'public.create_workspace_for_current_user(text)', 'EXECUTE')
     or has_function_privilege('authenticated', 'private.create_workspace_for_current_user_impl(text)', 'EXECUTE') then
    raise exception 'Authenticated role must not execute workspace provisioning functions';
  end if;
end $$;

do $$
begin
  begin
    insert into public.organizations (name, created_by)
    values ('Uninvited workspace', '00000000-0000-0000-0000-00000000000b');
    raise exception 'Expected direct organization creation to be rejected';
  exception when insufficient_privilege then
    null;
  end;
  begin
    perform public.create_workspace_for_current_user('Uninvited workspace');
    raise exception 'Expected direct workspace RPC to be rejected';
  exception when insufficient_privilege then
    null;
  end;
  begin
    insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
    values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000005',
            '00000000-0000-0000-0000-000000000002', 1, 'cash', 'pending');
    raise exception 'Expected direct authenticated payment insertion to be rejected';
  exception when insufficient_privilege then
    null;
  end;
  begin
    update public.payments set status = 'confirmed'
    where id = '00000000-0000-0000-0000-00000000000d';
    raise exception 'Expected direct authenticated payment update to be rejected';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- The shared staff helper must allow approved roles but never caretakers,
-- tenants, or cross-organization memberships.
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000b"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$
begin
  if private.is_org_staff('00000000-0000-0000-0000-000000000001') then
    raise exception 'Caretaker must not pass broad staff authorization';
  end if;
  if (select count(*) from public.payments) <> 0 then
    raise exception 'Caretaker must not read payment records';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
begin
  if not private.is_org_staff('00000000-0000-0000-0000-000000000001') then
    raise exception 'Landlord must retain staff authorization in its organization';
  end if;
  if private.is_org_staff('00000000-0000-0000-0000-000000000099') then
    raise exception 'Landlord must not gain staff authorization in another organization';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000f"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
do $$
begin
  if not private.is_org_staff('00000000-0000-0000-0000-000000000001') then
    raise exception 'Property manager must retain staff authorization';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000010"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000010';
do $$
begin
  if not private.is_org_staff('00000000-0000-0000-0000-000000000001') then
    raise exception 'Accountant must retain staff authorization';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000011"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000011';
do $$
begin
  if not private.is_org_staff('00000000-0000-0000-0000-000000000001') then
    raise exception 'Organization platform admin must retain staff authorization';
  end if;
  if private.is_org_staff('00000000-0000-0000-0000-000000000099') then
    raise exception 'Platform admin must not gain cross-organization access implicitly';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
begin
  if (select count(*) from public.payments) <> 4 then
    raise exception 'Landlord A must read its own scoped payment history only';
  end if;
  if exists (
    select 1 from public.payments
    where id = '00000000-0000-0000-0000-000000000021'
  ) then
    raise exception 'Landlord A can read a payment belonging to landlord B';
  end if;
end $$;

-- Landlord B sees its own payment but cannot enumerate landlord A's records.
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000020"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000020';
do $$
begin
  if (select count(*) from public.payments) <> 1 then
    raise exception 'Landlord B must see only its own organization payment';
  end if;
  if not exists (
    select 1 from public.payments
    where id = '00000000-0000-0000-0000-000000000021'
  ) then
    raise exception 'Landlord B cannot read its own payment';
  end if;
  if exists (
    select 1 from public.payments
    where organization_id = '00000000-0000-0000-0000-000000000001'
  ) then
    raise exception 'Landlord B can read landlord A payment records';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000003"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';

do $$
begin
  if (select count(*) from public.payments) <> 3 then
    raise exception 'Tenant 1 must see only its three valid rent-charge payments';
  end if;
  if exists (
    select 1 from public.payments
    where id = '00000000-0000-0000-0000-00000000000d'
  ) then
    raise exception 'Tenant 1 can see a payment attached to another tenant rent charge';
  end if;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000008"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000008';

do $$
begin
  if (select count(*) from public.payments) <> 0 then
    raise exception 'Tenant 2 must not see tenant 1 payment rows';
  end if;
end $$;

reset role;
select 'tenant payment read-isolation assertions passed' as result;

-- Invitation-only landlord provisioning is service-role-only and idempotent.
reset role;
insert into auth.users (id, email, invited_at, raw_user_meta_data, raw_app_meta_data) values
  -- A marker in user-editable metadata alone must never authorize landlord provisioning.
  ('00000000-0000-0000-0000-000000000015', 'invited-owner@example.test', now(), '{}', '{"propertyos_invitation_role":"landlord"}'),
  ('00000000-0000-0000-0000-000000000016', 'uninvited-owner@example.test', null, '{}', '{}'),
  ('00000000-0000-0000-0000-000000000017', 'tenant-invite@example.test', now(), '{}', '{}'),
  ('00000000-0000-0000-0000-000000000018', 'spoofed-metadata@example.test', now(), '{"propertyos_invitation_role":"landlord"}', '{}');

set role authenticated;
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000015"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000015';
do $$
begin
  if has_function_privilege('authenticated', 'public.provision_invited_landlord_workspace(uuid,text)', 'EXECUTE') then
    raise exception 'Authenticated role must not execute landlord provisioning';
  end if;
  begin
    perform public.provision_invited_landlord_workspace(
      '00000000-0000-0000-0000-000000000015', 'Pilot Landlord Workspace'
    );
    raise exception 'Expected authenticated landlord provisioning to be rejected';
  exception when insufficient_privilege then
    null;
  end;
end $$;

reset role;
set role service_role;
set request.jwt.claims = '{"role":"service_role"}';
set request.jwt.claim.sub = '';
do $$
declare
  first_org uuid;
  second_org uuid;
begin
  if not has_function_privilege('service_role', 'public.provision_invited_landlord_workspace(uuid,text)', 'EXECUTE') then
    raise exception 'Service role must be able to provision invited landlords';
  end if;

  first_org := public.provision_invited_landlord_workspace(
    '00000000-0000-0000-0000-000000000015', 'Pilot Landlord Workspace'
  );
  second_org := public.provision_invited_landlord_workspace(
    '00000000-0000-0000-0000-000000000015', 'Pilot Landlord Workspace'
  );

  if first_org is distinct from second_org then
    raise exception 'Repeated provisioning must return the same organization';
  end if;
  if (select count(*) from public.organizations where created_by = '00000000-0000-0000-0000-000000000015') <> 1 then
    raise exception 'Repeated provisioning must not create duplicate organizations';
  end if;
  if (select count(*) from public.organization_members
      where user_id = '00000000-0000-0000-0000-000000000015'
        and organization_id = first_org
        and role = 'landlord') <> 1 then
    raise exception 'Provisioned landlord membership was not created exactly once';
  end if;

  begin
    perform public.provision_invited_landlord_workspace(
      '00000000-0000-0000-0000-000000000016', 'Uninvited Workspace'
    );
    raise exception 'Expected non-invited user provisioning to be rejected';
  exception when insufficient_privilege then
    null;
  end;
  begin
    perform public.provision_invited_landlord_workspace(
      '00000000-0000-0000-0000-000000000017', 'Tenant Invitation Misuse'
    );
    raise exception 'Expected non-landlord invitation provisioning to be rejected';
  exception when insufficient_privilege then
    null;
  end;
  begin
    perform public.provision_invited_landlord_workspace(
      '00000000-0000-0000-0000-000000000018', 'Spoofed Metadata Workspace'
    );
    raise exception 'User-editable metadata must not authorize landlord provisioning';
  exception when insufficient_privilege then
    null;
  end;
end $$;

reset role;
select 'invitation-only landlord provisioning assertions passed' as result;


-- Regression tests for waived-charge protection and least-privilege RPC grants.
insert into public.rent_charges (
  id, organization_id, lease_id, billing_period, due_date, amount, amount_paid, status
) values (
  '00000000-0000-0000-0000-00000000001b',
  '00000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000004',
  date '2026-12-01', date '2026-12-31', 1000, 0, 'waived'
);

do $$
begin
  if has_function_privilege(
    'service_role',
    'public.record_cash_rent_payment(uuid,uuid,numeric,text,text)',
    'EXECUTE'
  ) then
    raise exception 'Service role must not execute the user-authenticated cash payment RPC';
  end if;
  if has_function_privilege(
    'service_role',
    'public.record_manual_rent_payment(uuid,uuid,numeric,text,text,text,text,timestamp with time zone)',
    'EXECUTE'
  ) then
    raise exception 'Service role must not execute the user-authenticated manual payment RPC';
  end if;
end $$;

set role authenticated;
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
begin
  begin
    perform public.record_cash_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-00000000001b',
      1, 'Test payer', 'waived-cash'
    );
    raise exception 'Expected cash payment against waived charge to be rejected';
  exception when check_violation then
    null;
  end;

  begin
    perform public.record_manual_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-00000000001b',
      1, 'bank', 'waived-manual', 'Test payer', 'waived charge', now()
    );
    raise exception 'Expected manual payment against waived charge to be rejected';
  exception when check_violation then
    null;
  end;
end $$;
reset role;

select 'waived-charge and least-privilege payment RPC assertions passed' as result;

-- Cross-organization write isolation: an otherwise valid staff role in one
-- workspace must not record money against another landlord's workspace.
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
begin
  begin
    perform public.record_cash_rent_payment(
      '00000000-0000-0000-0000-000000000099',
      '00000000-0000-0000-0000-000000000022',
      10, 'Landlord A', 'cross-org-attempt-a'
    );
    raise exception 'Landlord A must not record payments in landlord B workspace';
  exception when insufficient_privilege then
    null;
  end;
end $$;

set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000020"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000020';
do $$
begin
  begin
    perform public.record_cash_rent_payment(
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000005',
      10, 'Landlord B', 'cross-org-attempt-b'
    );
    raise exception 'Landlord B must not record payments in landlord A workspace';
  exception when insufficient_privilege then
    null;
  end;
end $$;

select 'cross-organization payment read and write isolation passed' as result;


-- Cross-organization isolation matrix for landlord-owned application records.
-- These checks run after the release migration replaces private.is_org_staff.
set role authenticated;
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-00000000000e"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000e';
do $$
declare
  item record;
  visible boolean;
  affected integer;
begin
  for item in
    select * from (values
      ('properties','00000000-0000-0000-0000-000000000031','00000000-0000-0000-0000-000000000032'),
      ('units','00000000-0000-0000-0000-000000000033','00000000-0000-0000-0000-000000000034'),
      ('tenants','00000000-0000-0000-0000-000000000035','00000000-0000-0000-0000-000000000036'),
      ('leases','00000000-0000-0000-0000-000000000037','00000000-0000-0000-0000-000000000038'),
      ('rent_charges','00000000-0000-0000-0000-000000000039','00000000-0000-0000-0000-000000000040'),
      ('reminders','00000000-0000-0000-0000-000000000041','00000000-0000-0000-0000-000000000042'),
      ('maintenance_requests','00000000-0000-0000-0000-000000000043','00000000-0000-0000-0000-000000000044'),
      ('property_wellbeing_reports','00000000-0000-0000-0000-000000000045','00000000-0000-0000-0000-000000000046')
    ) as matrix(table_name, own_id, foreign_id)
  loop
    execute format('select exists (select 1 from public.%I where id = $1)', item.table_name)
      into visible using item.foreign_id::uuid;
    if visible then
      raise exception 'Landlord A can read landlord B rows in %', item.table_name;
    end if;
    execute format('select exists (select 1 from public.%I where id = $1)', item.table_name)
      into visible using item.own_id::uuid;
    if not visible then
      raise exception 'Landlord A cannot read its own rows in %', item.table_name;
    end if;
    execute format('update public.%I set organization_id = organization_id where id = $1', item.table_name)
      using item.foreign_id::uuid;
    get diagnostics affected = row_count;
    if affected <> 0 then
      raise exception 'Landlord A altered landlord B rows in %', item.table_name;
    end if;
    execute format('delete from public.%I where id = $1', item.table_name)
      using item.foreign_id::uuid;
    get diagnostics affected = row_count;
    if affected <> 0 then
      raise exception 'Landlord A deleted landlord B rows in %', item.table_name;
    end if;
  end loop;
end $$;

-- Reciprocal read isolation: landlord B sees its own workspace and none of A.
set request.jwt.claims = '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000020"}';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000020';
do $$
declare
  item record;
  visible boolean;
begin
  for item in
    select * from (values
      ('properties','00000000-0000-0000-0000-000000000031','00000000-0000-0000-0000-000000000032'),
      ('units','00000000-0000-0000-0000-000000000033','00000000-0000-0000-0000-000000000034'),
      ('tenants','00000000-0000-0000-0000-000000000035','00000000-0000-0000-0000-000000000036'),
      ('leases','00000000-0000-0000-0000-000000000037','00000000-0000-0000-0000-000000000038'),
      ('rent_charges','00000000-0000-0000-0000-000000000039','00000000-0000-0000-0000-000000000040'),
      ('reminders','00000000-0000-0000-0000-000000000041','00000000-0000-0000-0000-000000000042'),
      ('maintenance_requests','00000000-0000-0000-0000-000000000043','00000000-0000-0000-0000-000000000044'),
      ('property_wellbeing_reports','00000000-0000-0000-0000-000000000045','00000000-0000-0000-0000-000000000046')
    ) as matrix(table_name, foreign_id, own_id)
  loop
    execute format('select exists (select 1 from public.%I where id = $1)', item.table_name)
      into visible using item.foreign_id::uuid;
    if visible then
      raise exception 'Landlord B can read landlord A rows in %', item.table_name;
    end if;
    execute format('select exists (select 1 from public.%I where id = $1)', item.table_name)
      into visible using item.own_id::uuid;
    if not visible then
      raise exception 'Landlord B cannot read its own rows in %', item.table_name;
    end if;
  end loop;
end $$;
reset role;
select 'cross-organization property, unit, tenant, lease, rent, reminder, maintenance and wellbeing isolation assertions passed' as result;
