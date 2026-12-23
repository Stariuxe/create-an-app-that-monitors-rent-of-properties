-- Expose a minimal customer-facing subscription catalog and status API.
-- Move the authenticated payment-creation definer behind a private helper.
-- The initial founding plan is a provisional launch offer; prices can be changed by an administrator.

alter function public.create_subscription_payment(uuid,text,text,text) set schema private;

create or replace function public.create_subscription_payment(
  p_organization_id uuid,
  p_plan_code text,
  p_phone_number text,
  p_merchant_shortcode text
)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.create_subscription_payment(
    p_organization_id, p_plan_code, p_phone_number, p_merchant_shortcode
  );
$function$;

grant usage on schema private to authenticated;
grant execute on function private.create_subscription_payment(uuid,text,text,text) to authenticated;
revoke all on function public.create_subscription_payment(uuid,text,text,text) from public, anon;
grant execute on function public.create_subscription_payment(uuid,text,text,text) to authenticated;

insert into private.subscription_plans (code, display_name, price_kes, duration_days, active)
values ('founder', 'Founding Landlord', 1500, 30, true)
on conflict (code) do nothing;

create or replace function private.list_subscription_plans()
returns table (code text, display_name text, price_kes integer, duration_days integer)
language sql
stable
security definer
set search_path = ''
as $function$
  select p.code, p.display_name, p.price_kes, p.duration_days
  from private.subscription_plans p
  where p.active = true and p.price_kes is not null
  order by p.price_kes, p.code;
$function$;

revoke all on function private.list_subscription_plans() from public, anon;
grant execute on function private.list_subscription_plans() to authenticated;

create or replace function public.get_subscription_plans()
returns table (code text, display_name text, price_kes integer, duration_days integer)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.list_subscription_plans();
$function$;

revoke all on function public.get_subscription_plans() from public, anon;
grant execute on function public.get_subscription_plans() to authenticated;

create or replace function private.get_organization_subscription(p_organization_id uuid)
returns table (
  plan_code text,
  display_name text,
  status text,
  current_period_start timestamptz,
  current_period_end timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if not private.is_org_staff(p_organization_id) then
    raise exception 'Workspace access denied' using errcode = '42501';
  end if;
  return query
  select s.plan_code, p.display_name, s.status, s.current_period_start, s.current_period_end
  from private.organization_subscriptions s
  join private.subscription_plans p on p.code = s.plan_code
  where s.organization_id = p_organization_id;
end;
$function$;

revoke all on function private.get_organization_subscription(uuid) from public, anon;
grant execute on function private.get_organization_subscription(uuid) to authenticated;

create or replace function public.get_organization_subscription(p_organization_id uuid)
returns table (
  plan_code text,
  display_name text,
  status text,
  current_period_start timestamptz,
  current_period_end timestamptz
)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.get_organization_subscription(p_organization_id);
$function$;

revoke all on function public.get_organization_subscription(uuid) from public, anon;
grant execute on function public.get_organization_subscription(uuid) to authenticated;
