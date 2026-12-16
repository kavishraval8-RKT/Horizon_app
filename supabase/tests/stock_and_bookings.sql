begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'admin@example.test', '{"name":"Test admin"}'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'member@example.test', '{"name":"Test member"}'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'other@example.test', '{"name":"Other member"}');
update public.profiles set active = true where id in (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
);
update public.profiles set role = 'admin' where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true);
insert into public.inventory (id, name, department, total_quantity, available_quantity) values
  ('11111111-1111-4111-8111-111111111111', 'Part A', 'Mechanical', 5, 5),
  ('22222222-2222-4222-8222-222222222222', 'Part B', 'Avionics', 1, 1);
insert into public.equipment (id, name) values ('33333333-3333-4333-8333-333333333333', 'Test printer');

select set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', true);
do $$
begin
  assert (select count(*) from public.inventory) = 0, 'Inactive account can read inventory';
  begin
    perform public.apply_stock('99999999-9999-4999-8999-999999999999',
      '[{"item":"11111111-1111-4111-8111-111111111111","action":"Checked Out","quantity":1}]');
    assert false, 'Inactive account checked out stock';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
do $$
declare
  part uuid := '11111111-1111-4111-8111-111111111111';
  printer uuid := '33333333-3333-4333-8333-333333333333';
  checkout jsonb := '[{"item":"11111111-1111-4111-8111-111111111111","action":"Checked Out","quantity":3}]';
  booking_start timestamptz := date_trunc('hour', now()) + interval '1 day';
begin
  perform public.apply_stock('44444444-4444-4444-8444-444444444444', checkout);
  perform public.apply_stock('44444444-4444-4444-8444-444444444444', checkout);
  assert (select available_quantity from public.inventory where id = part) = 2, 'Checkout or retry changed stock incorrectly';
  assert (select count(*) from public.inventory_logs where item = part) = 1, 'Checkout retry duplicated ledger';

  begin
    update public.inventory set available_quantity = 5 where id = part;
    assert false, 'Member edited stock directly';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set role = 'admin' where id = auth.uid();
    assert false, 'Member promoted self';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.apply_stock('55555555-5555-4555-8555-555555555555',
      '[{"item":"11111111-1111-4111-8111-111111111111","action":"Checked Out","quantity":1},
        {"item":"22222222-2222-4222-8222-222222222222","action":"Checked Out","quantity":2}]');
    assert false, 'Oversold second item';
  exception when raise_exception then null;
  end;
  assert (select available_quantity from public.inventory where id = part) = 2, 'Failed basket partially applied';
  assert (select count(*) from public.inventory_logs where item = part) = 1, 'Failed basket left a ledger row';

  perform public.apply_stock('66666666-6666-4666-8666-666666666666',
    '[{"item":"11111111-1111-4111-8111-111111111111","action":"Returned","quantity":1},
      {"item":"11111111-1111-4111-8111-111111111111","action":"Returned Damaged","quantity":1}]');
  assert (select available_quantity from public.inventory where id = part) = 3, 'Damaged return went back on shelf';
  begin
    perform public.apply_stock('77777777-7777-4777-8777-777777777777',
      '[{"item":"11111111-1111-4111-8111-111111111111","action":"Returned","quantity":2}]');
    assert false, 'Over-return accepted';
  exception when raise_exception then null;
  end;

  insert into public.bookings (equipment, "start", "end")
    values (printer, booking_start, booking_start + interval '1 hour');
  begin
    insert into public.bookings (equipment, "start", "end")
      values (printer, booking_start + interval '30 minutes', booking_start + interval '2 hours');
    assert false, 'Overlapping slot accepted';
  exception when exclusion_violation then null;
  end;
  insert into public.bookings (equipment, "start", "end")
    values (printer, booking_start + interval '1 hour', booking_start + interval '2 hours');
  begin
    insert into public.bookings (equipment, "start", "end")
      values (printer, booking_start + interval '3 hours', booking_start + interval '2 hours');
    assert false, 'Backwards booking accepted';
  exception when check_violation then null;
  end;
  assert (select count(*) from public.bookings where equipment = printer) = 2, 'Adjacent booking was not saved';
end;
$$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true);
do $$
declare
  part uuid := '11111111-1111-4111-8111-111111111111';
begin
  perform public.edit_inventory(part, 'Renamed part', 7);
  assert (select available_quantity from public.inventory where id = part) = 5, 'Admin edit overwrote stock movements';
  begin
    perform public.archive_inventory(part);
    assert false, 'Archived part with stock still checked out';
  exception when raise_exception then null;
  end;
  delete from public.bookings where equipment = '33333333-3333-4333-8333-333333333333';
  assert (select count(*) from public.bookings) = 0, 'Admin unable to cancel booking';
end;
$$;

rollback;
