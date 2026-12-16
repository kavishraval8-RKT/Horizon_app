begin;

create function public.list_team_profiles()
returns table (id uuid, name text, email text, role text, active boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only active administrators can view team profiles.';
  end if;
  return query
    select p.id, p.name, u.email::text, p.role, p.active
    from public.profiles p join auth.users u on u.id = p.id;
end;
$$;

create function public.set_team_profile_active(member_id uuid, profile_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare current_profile public.profiles;
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only active administrators can change profile status.';
  end if;
  if profile_active is null then raise exception 'Choose an active status.'; end if;

  -- Serialize status changes so two admins cannot deactivate each other concurrently.
  perform pg_advisory_xact_lock(318051, 191408);
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only active administrators can change profile status.';
  end if;

  select * into current_profile from public.profiles where id = member_id for update;
  if not found then raise exception 'This profile is unavailable.'; end if;
  if current_profile.active = profile_active then return; end if;
  if not profile_active and current_profile.role = 'admin' and not exists (
    select 1 from public.profiles where id <> member_id and role = 'admin' and active
  ) then
    raise exception 'Keep at least one administrator profile active.';
  end if;

  update public.profiles set active = profile_active where id = member_id;
end;
$$;

revoke execute on function public.list_team_profiles(), public.set_team_profile_active(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.list_team_profiles(), public.set_team_profile_active(uuid, boolean)
  to authenticated;
notify pgrst, 'reload schema';
commit;
