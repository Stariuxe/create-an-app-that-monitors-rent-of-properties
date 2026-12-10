
create or replace function private.create_workspace_for_current_user_impl(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_organization_id uuid;
  v_name text := btrim(coalesce(p_name, ''));
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if length(v_name) < 2 or length(v_name) > 100 then
    raise exception 'Workspace name must be between 2 and 100 characters' using errcode = '22023';
  end if;

  select m.organization_id into v_organization_id
  from public.organization_members m
  where m.user_id = v_user_id and m.role = 'landlord'::public.app_role
  order by m.created_at asc limit 1;

  if v_organization_id is not null then
    return v_organization_id;
  end if;

  insert into public.organizations (name, created_by)
  values (v_name, v_user_id)
  returning id into v_organization_id;

  insert into public.organization_members (organization_id, user_id, role)
  values (v_organization_id, v_user_id, 'landlord'::public.app_role);

  return v_organization_id;
end;
$function$;

revoke all on function private.create_workspace_for_current_user_impl(text) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.create_workspace_for_current_user_impl(text) to authenticated;

create or replace function public.create_workspace_for_current_user(p_name text)
returns uuid
language sql
security invoker
set search_path = ''
as $function$
  select private.create_workspace_for_current_user_impl(p_name);
$function$;

revoke all on function public.create_workspace_for_current_user(text) from public, anon;
grant execute on function public.create_workspace_for_current_user(text) to authenticated;
