begin;

create table public.attendance_cards (
  card_uid text primary key check (card_uid ~ '^([0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$'),
  member_id uuid not null references public.profiles(id) on delete cascade
);
alter table public.attendance_cards enable row level security;
revoke all on public.attendance_cards from public, anon, authenticated;
grant select, delete on public.attendance_cards to authenticated;
create policy attendance_cards_read on public.attendance_cards for select to authenticated
  using ((select public.is_horizon_admin()));
create policy attendance_cards_unlink on public.attendance_cards for delete to authenticated
  using ((select public.is_horizon_admin()));

create function public.assign_attendance_card(card_id text, target_member uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare uid text := upper(regexp_replace(card_id, '[[:space:]:-]', '', 'g'));
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only admins can assign cards.';
  end if;
  if uid is null or uid !~ '^([0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$' then
    raise exception 'Enter a valid hexadecimal RFID card ID.';
  end if;
  perform 1 from public.profiles where id = target_member and active for update;
  if not found then raise exception 'Select an active member.'; end if;
  insert into public.attendance_cards (card_uid, member_id)
  values (uid, target_member) on conflict do nothing;
  if not exists (select 1 from public.attendance_cards where card_uid = uid and member_id = target_member) then
    raise exception 'This card is already assigned. Remove its current assignment first.';
  end if;
end;
$$;

create table public.attendance_readers (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  token_hash bytea not null unique,
  active boolean not null default true
);
create table public.attendance_card_scans (
  reader_id uuid not null references public.attendance_readers(id),
  card_uid text not null,
  scanned_at timestamptz not null,
  member_id uuid not null references public.profiles(id) on delete cascade,
  session_id uuid not null references public.attendance_sessions(id) on delete cascade,
  action text not null check (action in ('entry', 'exit')),
  primary key (reader_id, card_uid, scanned_at)
);
create index attendance_card_scans_member_time
  on public.attendance_card_scans (member_id, scanned_at desc);
alter table public.attendance_readers enable row level security;
alter table public.attendance_card_scans enable row level security;
revoke all on public.attendance_readers, public.attendance_card_scans from public, anon, authenticated;

create function public.validate_attendance_reader(device_token text)
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.attendance_readers
  where active and device_token ~ '^[0-9a-f]{32}$'
    and token_hash = sha256(convert_to(device_token, 'UTF8'));
$$;

create function public.record_attendance_card_scan(device_token text, card_id text, tap_time timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  reader uuid := public.validate_attendance_reader(device_token);
  person uuid;
  display_name text;
  previous_action text;
  current_session uuid;
  scan_action text;
  received_at timestamptz := clock_timestamp();
begin
  if reader is null then return jsonb_build_object('type', 'unauthorized'); end if;
  if card_id is null or card_id !~ '^([0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$' or tap_time is null then
    return jsonb_build_object('type', 'invalid');
  end if;
  if tap_time < received_at - interval '5 minutes' or tap_time > received_at + interval '1 minute' then
    return jsonb_build_object('type', 'stale');
  end if;

  select p.id, p.name into person, display_name
  from public.attendance_cards c join public.profiles p on p.id = c.member_id
  where c.card_uid = card_id and p.active for update of p, c;
  if not found then return jsonb_build_object('type', 'unknown'); end if;

  -- The member lock also serializes scans against manual attendance.
  select action into previous_action from public.attendance_card_scans
  where reader_id = reader and card_uid = card_id and scanned_at = tap_time
    and member_id = person;
  if found then return jsonb_build_object('type', previous_action, 'name', display_name); end if;

  if exists (select 1 from public.attendance_card_scans
      where member_id = person and scanned_at >= tap_time - interval '5 seconds')
    or exists (select 1 from public.attendance_card_scans
      where reader_id = reader and card_uid = card_id and scanned_at = tap_time) then
    return jsonb_build_object('type', 'complete', 'name', display_name);
  end if;

  select id into current_session from public.attendance_sessions
  where member_id = person and checked_out_at is null;

  if exists (select 1 from public.attendance_sessions
      where member_id = person and (checked_in_at > tap_time + interval '5 seconds'
         or checked_out_at > tap_time + interval '5 seconds')) then
    return jsonb_build_object('type', 'stale');
  end if;

  if current_session is null then
    current_session := gen_random_uuid();
    insert into public.attendance_sessions (id, member_id, checked_in_at)
    values (current_session, person, least(tap_time, received_at));
    scan_action := 'entry';
  else
    update public.attendance_sessions
    set checked_out_at = greatest(checked_in_at, least(tap_time, received_at))
    where id = current_session;
    scan_action := 'exit';
  end if;

  insert into public.attendance_card_scans (reader_id, card_uid, scanned_at, member_id, session_id, action)
  values (reader, card_id, tap_time, person, current_session, scan_action);
  return jsonb_build_object('type', scan_action, 'name', display_name);
end;
$$;

revoke execute on function public.assign_attendance_card(text, uuid),
  public.validate_attendance_reader(text), public.record_attendance_card_scan(text, text, timestamptz)
  from public, anon, authenticated;
grant execute on function public.assign_attendance_card(text, uuid) to authenticated;
grant execute on function public.validate_attendance_reader(text),
  public.record_attendance_card_scan(text, text, timestamptz) to service_role;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
    and not exists (select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'attendance_sessions') then
    alter publication supabase_realtime add table public.attendance_sessions;
  end if;
end;
$$;

commit;
