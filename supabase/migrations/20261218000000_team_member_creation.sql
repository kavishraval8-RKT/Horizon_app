begin;

create or replace function public.create_horizon_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  member_name text := left(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), 100);
  setup jsonb := new.raw_app_meta_data -> 'horizon_team_setup';
begin
  if setup is null then
    insert into public.profiles (id, name) values (new.id, member_name);
    return new;
  end if;

  -- Only the Auth Admin API can set raw_app_meta_data. Re-check the
  -- administrator here so creation and optional card assignment are atomic.
  perform 1 from public.profiles
  where id = (setup ->> 'admin_id')::uuid and active and role = 'admin'
  for share;
  if not found then
    raise exception using errcode = '42501', message = 'Only active administrators can add team members.';
  end if;

  if member_name = '' or coalesce(setup ->> 'role', '') not in ('member', 'admin')
    or jsonb_typeof(setup -> 'active') is distinct from 'boolean' then
    raise exception 'Invalid team member details.';
  end if;

  insert into public.profiles (id, name, role, active)
  values (new.id, member_name, setup ->> 'role', (setup ->> 'active')::boolean);

  if setup ->> 'card_uid' is not null then
    insert into public.attendance_cards (card_uid, member_id)
    values (setup ->> 'card_uid', new.id);
  end if;
  return new;
end;
$$;

-- Admins can issue a card before activating the member. The scan RPC
-- continues to reject attendance for inactive profiles.
create policy profiles_read_for_admins on public.profiles for select to authenticated
  using ((select public.is_horizon_admin()));

create or replace function public.assign_attendance_card(card_id text, target_member uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare uid text := upper(regexp_replace(card_id, '[[:space:]:-]', '', 'g'));
begin
  if not public.is_horizon_admin() then
    raise exception using errcode = '42501', message = 'Only admins can assign cards.';
  end if;
  if uid is null or uid !~ '^([0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$' then
    raise exception 'Enter a valid hexadecimal RFID card ID.';
  end if;
  perform 1 from public.profiles where id = target_member for update;
  if not found then raise exception 'Select an existing member.'; end if;
  insert into public.attendance_cards (card_uid, member_id)
  values (uid, target_member) on conflict do nothing;
  if not exists (select 1 from public.attendance_cards where card_uid = uid and member_id = target_member) then
    raise exception 'This card is already assigned. Remove its current assignment first.';
  end if;
end;
$$;

notify pgrst, 'reload schema';
commit;
