begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('bf100000-0000-4000-8000-000000000001', 'team-admin@example.test', '{"name":"Team Admin"}'),
  ('bf100000-0000-4000-8000-000000000002', 'team-member@example.test', '{"name":"Team Member"}');
update public.profiles set role = 'admin', active = true where id = 'bf100000-0000-4000-8000-000000000001';
update public.profiles set active = true where id = 'bf100000-0000-4000-8000-000000000002';

insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
  ('bf100000-0000-4000-8000-000000000003', 'new-active@example.test', '{"name":"Active member"}',
   '{"horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000001","role":"member","active":true,"card_uid":"4135AB60"}}'),
  ('bf100000-0000-4000-8000-000000000004', 'new-inactive@example.test', '{"name":"Inactive admin"}',
   '{"horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000001","role":"admin","active":false}}'),
  ('bf100000-0000-4000-8000-000000000005', 'normal-signup@example.test',
   '{"name":"Ordinary signup","horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000001","role":"admin","active":true}}', null);

do $$
begin
  assert (select name = 'Active member' and role = 'member' and active from public.profiles
    where id = 'bf100000-0000-4000-8000-000000000003');
  assert (select member_id = 'bf100000-0000-4000-8000-000000000003' from public.attendance_cards
    where card_uid = '4135AB60');
  assert (select role = 'admin' and not active from public.profiles
    where id = 'bf100000-0000-4000-8000-000000000004');
  assert (select role = 'member' and not active from public.profiles
    where id = 'bf100000-0000-4000-8000-000000000005');

  begin
    insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
      ('bf100000-0000-4000-8000-000000000006', 'duplicate-card@example.test', '{"name":"Duplicate card"}',
       '{"horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000001","role":"member","active":true,"card_uid":"4135AB60"}}');
    assert false, 'A duplicate card allowed partial account creation';
  exception when unique_violation then null;
  end;
  assert not exists (select 1 from auth.users where id = 'bf100000-0000-4000-8000-000000000006');

  begin
    insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
      ('bf100000-0000-4000-8000-000000000007', 'unauthorized@example.test', '{"name":"Unauthorized"}',
       '{"horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000002","role":"admin","active":true}}');
    assert false, 'A regular member gained provisioning access';
  exception when insufficient_privilege then null;
  end;
end;
$$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('bf100000-0000-4000-8000-000000000008', 'auth-create-flow@example.test', '{"name":"Auth create flow"}');
update auth.users set raw_app_meta_data =
  '{"horizon_team_setup":{"admin_id":"bf100000-0000-4000-8000-000000000001","role":"admin","active":true,"card_uid":"73FFC0A1"}}'
where id = 'bf100000-0000-4000-8000-000000000008';
do $$
begin
  assert (select role = 'admin' and active from public.profiles
    where id = 'bf100000-0000-4000-8000-000000000008');
  assert (select member_id = 'bf100000-0000-4000-8000-000000000008' from public.attendance_cards
    where card_uid = '73FFC0A1');
end;
$$;
update public.profiles set active = false where id = 'bf100000-0000-4000-8000-000000000008';
update auth.users set raw_app_meta_data = raw_app_meta_data || '{"providers":["email"]}'
where id = 'bf100000-0000-4000-8000-000000000008';
do $$
begin
  assert not (select active from public.profiles where id = 'bf100000-0000-4000-8000-000000000008');
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'bf100000-0000-4000-8000-000000000001', true);
select public.assign_attendance_card('683039A1', 'bf100000-0000-4000-8000-000000000004');
do $$
begin
  assert (select member_id = 'bf100000-0000-4000-8000-000000000004' from public.attendance_cards
    where card_uid = '683039A1');
  assert exists (select 1 from public.profiles where id = 'bf100000-0000-4000-8000-000000000004');
end;
$$;

select set_config('request.jwt.claim.sub', 'bf100000-0000-4000-8000-000000000002', true);
do $$
begin
  assert not exists (select 1 from public.profiles where id = 'bf100000-0000-4000-8000-000000000004');
end;
$$;

rollback;
