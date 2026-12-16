begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'attendance-admin@example.test', '{"name":"Test admin"}'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'attendance-member@example.test', '{"name":"Test member"}'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'attendance-other@example.test', '{"name":"Other member"}');
update public.profiles set active = true where id in (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
);
update public.profiles set role = 'admin' where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true);
do $$
declare
  member uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  first_session uuid := '11111111-1111-4111-8111-111111111111';
  second_session uuid := '22222222-2222-4222-8222-222222222222';
begin
  perform public.attendance_check_in(first_session, member);
  perform public.attendance_check_in(first_session, member);
  begin
    perform public.attendance_check_in(second_session, member);
    raise exception using errcode = 'XX000', message = 'Duplicate open session was accepted';
  exception when raise_exception then null;
  end;
  perform public.attendance_check_out(first_session);
  perform public.attendance_check_out(first_session);
  perform public.attendance_check_in(first_session, member);
  perform public.attendance_check_in(second_session, member);
  assert (select count(*) from public.attendance_sessions where member_id = member) = 2;
  assert (select count(*) from public.attendance_sessions where member_id = member and checked_out_at is null) = 1;
end;
$$;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
do $$
begin
  assert (select count(*) from public.attendance_sessions) = 2;
  begin
    perform public.attendance_check_out('22222222-2222-4222-8222-222222222222');
    raise exception using errcode = 'XX000', message = 'Member recorded attendance';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', true);
do $$ begin assert (select count(*) from public.attendance_sessions) = 0; end; $$;

rollback;
