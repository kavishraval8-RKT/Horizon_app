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
  values (new.id, member_name, setup ->> 'role', (setup ->> 'active')::boolean)
  on conflict (id) do update
    set name = excluded.name, role = excluded.role, active = excluded.active;

  if setup ->> 'card_uid' is not null then
    insert into public.attendance_cards (card_uid, member_id)
    values (setup ->> 'card_uid', new.id);
  end if;
  return new;
end;
$$;

-- GoTrue inserts the user before writing admin app metadata, within one transaction.
-- Only apply the first setup write so later Auth changes cannot reset profile status.
create trigger on_horizon_user_setup_written
after update of raw_app_meta_data on auth.users
for each row when (
  old.raw_app_meta_data -> 'horizon_team_setup' is null
  and new.raw_app_meta_data -> 'horizon_team_setup' is not null
) execute function public.create_horizon_profile();

commit;
