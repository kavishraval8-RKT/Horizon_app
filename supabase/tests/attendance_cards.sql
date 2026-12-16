begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('1ba214b8-1600-4c6e-bb8b-000000000001', 'cards-admin@example.test', '{"name":"Cards admin"}'),
  ('1ba214b8-1600-4c6e-bb8b-000000000002', 'cards-member@example.test', '{"name":"Cards member"}'),
  ('1ba214b8-1600-4c6e-bb8b-000000000003', 'cards-other@example.test', '{"name":"Cards other"}');
update public.profiles set active = true where id::text like '1ba214b8-%';
update public.profiles set role = 'admin' where id = '1ba214b8-1600-4c6e-bb8b-000000000001';
insert into public.attendance_readers (label, token_hash)
values ('Test reader', sha256(convert_to(repeat('a', 32), 'UTF8')));

set local role authenticated;
select set_config('request.jwt.claim.sub', '1ba214b8-1600-4c6e-bb8b-000000000001', true);
select public.assign_attendance_card('aa:bb:cc:dd', '1ba214b8-1600-4c6e-bb8b-000000000002');
do $$
begin
  assert (select count(*) from public.attendance_cards where card_uid = 'AABBCCDD') = 1;
  begin
    perform public.assign_attendance_card('AABBCCDD', '1ba214b8-1600-4c6e-bb8b-000000000003');
    assert false, 'Another member gained an already assigned card';
  exception when raise_exception then
    assert sqlerrm like 'This card is already assigned%';
  end;
end;
$$;

select set_config('request.jwt.claim.sub', '1ba214b8-1600-4c6e-bb8b-000000000002', true);
do $$
begin
  assert (select count(*) from public.attendance_cards) = 0;
  begin
    perform public.assign_attendance_card('02030405', auth.uid());
    assert false, 'Member gained card assignment privileges';
  exception when insufficient_privilege then null;
  end;
  assert not has_function_privilege('authenticated', 'public.record_attendance_card_scan(text,text,timestamptz)', 'EXECUTE');
  assert not has_function_privilege('anon', 'public.record_attendance_card_scan(text,text,timestamptz)', 'EXECUTE');
end;
$$;

set local role service_role;
do $$
declare
  tap timestamptz := date_trunc('second', clock_timestamp()) - interval '15 seconds';
  token text := repeat('a', 32);
begin
  assert public.record_attendance_card_scan(repeat('b', 32), 'AABBCCDD', tap)->>'type' = 'unauthorized';
  assert public.record_attendance_card_scan(token, '02030405', tap)->>'type' = 'unknown';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap - interval '1 day')->>'type' = 'stale';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap)->>'type' = 'entry';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap)->>'type' = 'entry';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap + interval '2 seconds')->>'type' = 'complete';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap + interval '10 seconds')->>'type' = 'exit';
  assert public.record_attendance_card_scan(token, 'AABBCCDD', tap)->>'type' = 'entry';
end;
$$;

set local role authenticated;
do $$
begin
  assert (select count(*) from public.attendance_sessions where checked_out_at is not null) = 1;
  assert (select count(*) from public.attendance_sessions where checked_out_at is null) = 0;
end;
$$;

rollback;
