begin;

create table public.ledger_photo_reservations (
  path text primary key,
  member_id uuid not null references public.profiles(id) on delete cascade,
  reserved_at timestamptz not null default clock_timestamp()
);
create index ledger_photo_reservations_member_time
  on public.ledger_photo_reservations (member_id, reserved_at);
create index inventory_logs_by_photo on public.inventory_logs (photo)
  where photo is not null;

alter table public.ledger_photo_reservations enable row level security;
revoke all on public.ledger_photo_reservations from public, anon, authenticated;

create function public.reserve_ledger_photo(photo_path text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  reserved timestamptz;
  now_at timestamptz;
  uploaded boolean;
begin
  if not public.is_horizon_member() then
    raise exception using errcode = '42501', message = 'Only active members can upload ledger photos.';
  end if;
  if photo_path is null or photo_path !~ (
    '^' || actor::text ||
    '/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f]{64}[.](jpg|png|webp)$'
  ) then
    raise exception 'This ledger photo path is invalid.';
  end if;

  -- Serialize quota checks for the same member, including simultaneous requests.
  perform 1 from public.profiles where id = actor for update;
  now_at := clock_timestamp();
  select exists (select 1 from storage.objects
    where bucket_id = 'ledger-photos' and name = photo_path) into uploaded;
  if uploaded and exists (select 1 from public.inventory_logs where photo = photo_path) then
    return false;
  end if;
  select reserved_at into reserved from public.ledger_photo_reservations where path = photo_path;
  if found then
    if reserved <= now_at - interval '30 minutes' then
      raise exception 'This photo upload expired. Reopen the stock form to start again.';
    end if;
    return not uploaded;
  end if;
  if uploaded then
    raise exception 'This photo upload expired. Reopen the stock form to start again.';
  end if;
  if (select count(*) from public.ledger_photo_reservations
      where member_id = actor and reserved_at > now_at - interval '24 hours') >= 20 then
    raise exception 'Daily photo limit reached. Try again later or submit without a photo.';
  end if;
  if (
    select count(*) from storage.objects o
    where o.bucket_id = 'ledger-photos' and split_part(o.name, '/', 1) = actor::text
      and not exists (select 1 from public.inventory_logs where photo = o.name)
  ) + (
    select count(*) from public.ledger_photo_reservations r
    where r.member_id = actor and r.reserved_at > now_at - interval '30 minutes'
      and not exists (select 1 from storage.objects o where o.bucket_id = 'ledger-photos' and o.name = r.path)
  ) >= 20 then
    raise exception 'Too many unfinished ledger photos. Ask an admin to clean up expired uploads.';
  end if;

  insert into public.ledger_photo_reservations (path, member_id, reserved_at)
  values (photo_path, actor, now_at);
  return true;
end;
$$;

create function public.can_upload_ledger_photo(photo_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_horizon_member() and exists (
    select 1 from public.ledger_photo_reservations r
    where r.path = photo_path and r.member_id = auth.uid()
      and r.reserved_at > statement_timestamp() - interval '30 minutes'
  );
$$;

drop policy ledger_photos_upload on storage.objects;
create policy ledger_photos_upload on storage.objects for insert to authenticated
with check (bucket_id = 'ledger-photos' and public.can_upload_ledger_photo(name));

create function public.check_ledger_photo_reservation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.photo is not null and not exists (
    select 1 from public.ledger_photo_reservations
    where path = new.photo and member_id = new."user"
      and reserved_at > clock_timestamp() - interval '30 minutes'
  ) then
    raise exception 'This photo upload expired. Reopen the stock form to start again.';
  end if;
  return new;
end;
$$;
create trigger guard_ledger_photo before insert on public.inventory_logs
  for each row execute function public.check_ledger_photo_reservation();

create function public.can_remove_expired_ledger_photo(photo_path text, uploaded_at timestamptz)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_horizon_admin()
    and uploaded_at < statement_timestamp() - interval '24 hours'
    and not exists (select 1 from public.inventory_logs where photo = photo_path)
    and not exists (
      select 1 from public.ledger_photo_reservations
      where path = photo_path and reserved_at > statement_timestamp() - interval '30 minutes'
    );
$$;

create policy ledger_expired_photos_read on storage.objects for select to authenticated
using (bucket_id = 'ledger-photos' and public.can_remove_expired_ledger_photo(name, created_at));
create policy ledger_expired_photos_delete on storage.objects for delete to authenticated
using (bucket_id = 'ledger-photos' and public.can_remove_expired_ledger_photo(name, created_at));

create function public.expired_ledger_photo_paths()
returns setof text language sql stable security definer set search_path = '' as $$
  select o.name from storage.objects o
  where o.bucket_id = 'ledger-photos' and public.can_remove_expired_ledger_photo(o.name, o.created_at)
  order by o.created_at, o.name limit 100;
$$;

revoke execute on function public.reserve_ledger_photo(text),
  public.can_upload_ledger_photo(text), public.check_ledger_photo_reservation(),
  public.can_remove_expired_ledger_photo(text, timestamptz), public.expired_ledger_photo_paths()
  from public, anon, authenticated;
grant execute on function public.reserve_ledger_photo(text),
  public.can_upload_ledger_photo(text),
  public.can_remove_expired_ledger_photo(text, timestamptz), public.expired_ledger_photo_paths()
  to authenticated;

commit;
