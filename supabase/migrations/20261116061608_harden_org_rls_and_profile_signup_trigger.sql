
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create or replace function private.is_org_member(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.organization_members m
    where m.organization_id = target_org
      and m.user_id = (select auth.uid())
  );
$$;

create or replace function private.is_org_landlord(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.organization_members m
    where m.organization_id = target_org
      and m.user_id = (select auth.uid())
      and m.role = 'landlord'::public.app_role
  );
$$;

create or replace function private.is_org_creator(target_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.organizations o
    where o.id = target_org
      and o.created_by = (select auth.uid())
  );
$$;

revoke all on function private.is_org_member(uuid) from public, anon;
revoke all on function private.is_org_landlord(uuid) from public, anon;
revoke all on function private.is_org_creator(uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.is_org_member(uuid) to authenticated;
grant execute on function private.is_org_landlord(uuid) to authenticated;
grant execute on function private.is_org_creator(uuid) to authenticated;

drop policy if exists "Members can view their organizations" on public.organizations;
create policy "Members can view their organizations"
  on public.organizations for select to authenticated
  using (private.is_org_member(id));

drop policy if exists "Landlords can update their organizations" on public.organizations;
create policy "Landlords can update their organizations"
  on public.organizations for update to authenticated
  using (private.is_org_landlord(id))
  with check (private.is_org_landlord(id));

drop policy if exists "Landlords can delete their organizations" on public.organizations;
create policy "Landlords can delete their organizations"
  on public.organizations for delete to authenticated
  using (private.is_org_landlord(id));

drop policy if exists "Organization creators can add themselves as landlord" on public.organization_members;
create policy "Organization creators can add themselves as landlord"
  on public.organization_members for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and role = 'landlord'::public.app_role
    and private.is_org_creator(organization_id)
  );

create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function private.handle_new_auth_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_auth_user();
