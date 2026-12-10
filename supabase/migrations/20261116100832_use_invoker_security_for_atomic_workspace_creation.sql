
create or replace function public.create_workspace_for_current_user(p_name text)
returns uuid
language plpgsql
security invoker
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

  with created_org as (
    insert into public.organizations (name, created_by)
    values (v_name, v_user_id)
    returning id
  ),
  added_member as (
    insert into public.organization_members (organization_id, user_id, role)
    select id, v_user_id, 'landlord'::public.app_role from created_org
    returning organization_id
  )
  select organization_id into v_organization_id from added_member;

  return v_organization_id;
end;
$function$;

revoke all on function public.create_workspace_for_current_user(text) from public, anon;
grant execute on function public.create_workspace_for_current_user(text) to authenticated;
