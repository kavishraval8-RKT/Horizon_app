begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('c3350000-0000-4000-8000-000000000001', 'status-admin@example.test', '{"name":"Status admin"}'),
  ('c3350000-0000-4000-8000-000000000002', 'status-member@example.test', '{"name":"Status member"}');
update public.profiles set role = 'admin', active = true where id = 'c3350000-0000-4000-8000-000000000001';
insert into public.attendance_cards (card_uid, member_id)
values ('01F3A762', 'c3350000-0000-4000-8000-000000000002');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'c3350000-0000-4000-8000-000000000001', true);
do $$
begin
  assert exists (select 1 from public.list_team_profiles()
    where email = 'status-member@example.test' and not active);
  perform public.set_team_profile_active('c3350000-0000-4000-8000-000000000002', true);
  assert (select active from public.list_team_profiles() where email = 'status-member@example.test');
  begin
    perform public.set_team_profile_active('c3350000-0000-4000-8000-000000000001', false);
    assert false, 'The last administrator was deactivated';
  exception when raise_exception then
    assert sqlerrm = 'Keep at least one administrator profile active.';
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'c3350000-0000-4000-8000-000000000002', true);
do $$
begin
  begin
    perform public.list_team_profiles();
    assert false, 'A regular member could view team email addresses';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.set_team_profile_active('c3350000-0000-4000-8000-000000000002', false);
    assert false, 'A regular member could change profile status';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'c3350000-0000-4000-8000-000000000001', true);
select public.set_team_profile_active('c3350000-0000-4000-8000-000000000002', false);
do $$
begin
  assert not (select active from public.list_team_profiles() where email = 'status-member@example.test');
  assert exists (select 1 from public.attendance_cards where card_uid = '01F3A762');
end;
$$;

rollback;
