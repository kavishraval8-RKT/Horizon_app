begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('adadadad-adad-4ada-8ada-adadadadad01', 'photo-admin@example.test', '{"name":"Photo admin"}'),
  ('adadadad-adad-4ada-8ada-adadadadad02', 'photo-member@example.test', '{"name":"Photo member"}');
update public.profiles set active = true where id in (
  'adadadad-adad-4ada-8ada-adadadadad01', 'adadadad-adad-4ada-8ada-adadadadad02'
);
update public.profiles set role = 'admin' where id = 'adadadad-adad-4ada-8ada-adadadadad01';

insert into public.inventory (id, name, department, total_quantity, available_quantity)
values ('adadadad-adad-4ada-8ada-adadadadad03', 'Test stock photos', 'Mechanical', 2, 2);

-- Simulate a historical orphan and a recent upload in the local Storage metadata fixture.
insert into storage.objects (bucket_id, name, created_at) values
  ('ledger-photos', 'test-fixtures/expired.jpg', now() - interval '25 hours'),
  ('ledger-photos', 'test-fixtures/recent.jpg', now() - interval '2 minutes');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'adadadad-adad-4ada-8ada-adadadadad02', true);
do $$
declare
  op uuid := 'adadadad-adad-4ada-8ada-adadadadad04';
  prefix text := auth.uid()::text || '/' || op::text || '/';
  path text := prefix || lpad('1', 64, '0') || '.jpg';
  payload jsonb;
begin
  assert not public.can_upload_ledger_photo(path);
  assert public.reserve_ledger_photo(path);
  assert public.reserve_ledger_photo(path), 'Retry consumes another upload allowance';
  assert public.can_upload_ledger_photo(path);
  insert into storage.objects (bucket_id, name) values ('ledger-photos', path);
  assert not public.reserve_ledger_photo(path), 'Existing upload should not be sent again';
  payload := jsonb_build_array(jsonb_build_object(
    'item', 'adadadad-adad-4ada-8ada-adadadadad03', 'action', 'Checked Out',
    'quantity', 1, 'photo', path));
  perform public.apply_stock(op, payload);
  perform public.apply_stock(op, payload);
  assert (select count(*) from public.inventory_logs where photo = path) = 1;

  for i in 2..20 loop
    assert public.reserve_ledger_photo(prefix || lpad(i::text, 64, '0') || '.jpg');
  end loop;
  begin
    perform public.reserve_ledger_photo(prefix || lpad('21', 64, '0') || '.jpg');
    raise exception using errcode = 'XX000', message = 'Photo quota was not enforced';
  exception when raise_exception then
    assert sqlerrm like 'Daily photo limit reached%';
  end;
  assert (select count(*) from public.expired_ledger_photo_paths()) = 0;
  assert not public.can_remove_expired_ledger_photo(path, now() - interval '25 hours');
end;
$$;

select set_config('request.jwt.claim.sub', 'adadadad-adad-4ada-8ada-adadadadad01', true);
do $$
begin
  assert (select count(*) from public.expired_ledger_photo_paths() p
    where p like 'test-fixtures/%') = 1;
  assert 'test-fixtures/expired.jpg' in (select public.expired_ledger_photo_paths());
  assert not public.can_remove_expired_ledger_photo(
    (select photo from public.inventory_logs where item = 'adadadad-adad-4ada-8ada-adadadadad03'),
    now() - interval '25 hours'
  );
end;
$$;

rollback;
