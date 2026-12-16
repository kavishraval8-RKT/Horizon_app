begin;

create table public.attendance_sessions (
  id uuid primary key,
  member_id uuid not null references public.profiles(id) on delete cascade,
  checked_in_at timestamptz not null default clock_timestamp(),
  checked_out_at timestamptz,
  checked_in_by uuid references public.profiles(id) on delete set null,
  checked_out_by uuid references public.profiles(id) on delete set null,
  check (checked_out_at is null or checked_out_at >= checked_in_at)
);

create unique index attendance_one_open_session
  on public.attendance_sessions(member_id) where checked_out_at is null;
create index attendance_member_history
  on public.attendance_sessions(member_id, checked_in_at desc, id);
create index attendance_team_history
  on public.attendance_sessions(checked_in_at desc, id);

alter table public.attendance_sessions enable row level security;
revoke all on public.attendance_sessions from public, anon, authenticated;
grant select on public.attendance_sessions to authenticated;

create policy attendance_read on public.attendance_sessions for select to authenticated
using (
  (select public.is_horizon_member())
  and (member_id = (select auth.uid()) or (select public.is_horizon_admin()))
);

create function public.attendance_check_in(session_id uuid, target_member uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only admins can record attendance.';
  end if;

  -- Serialize changes for this member. Check the original operation before
  -- validating current state so a lost response can be retried after check-out.
  perform 1 from public.profiles where id = target_member for update;
  if exists (
    select 1 from public.attendance_sessions
    where id = session_id and member_id = target_member and checked_in_by = auth.uid()
  ) then
    return;
  end if;
  if not exists (select 1 from public.profiles where id = target_member and active) then
    raise exception 'This member is no longer active.';
  end if;
  if exists (
    select 1 from public.attendance_sessions where member_id = target_member and checked_out_at is null
  ) then
    raise exception 'This member is already checked in.';
  end if;

  insert into public.attendance_sessions (id, member_id, checked_in_by)
  values (session_id, target_member, auth.uid());
end;
$$;

create function public.attendance_check_out(session_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  target_member uuid;
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only admins can record attendance.';
  end if;
  select member_id into target_member from public.attendance_sessions where id = session_id;
  if not found then
    raise exception 'This attendance session is unavailable.';
  end if;
  perform 1 from public.profiles where id = target_member for update;
  update public.attendance_sessions
  set checked_out_at = greatest(clock_timestamp(), checked_in_at), checked_out_by = auth.uid()
  where id = session_id and checked_out_at is null;
end;
$$;

revoke all on function public.attendance_check_in(uuid, uuid) from public, anon, authenticated;
revoke all on function public.attendance_check_out(uuid) from public, anon, authenticated;
grant execute on function public.attendance_check_in(uuid, uuid) to authenticated;
grant execute on function public.attendance_check_out(uuid) to authenticated;

commit;
