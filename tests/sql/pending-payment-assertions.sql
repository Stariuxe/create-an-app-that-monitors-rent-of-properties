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
insert into public.payments (organization_id, rent_charge_id, tenant_id, amount, method, status)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000006',
        '00000000-0000-0000-0000-000000000002', 1000, 'mpesa', 'pending');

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
