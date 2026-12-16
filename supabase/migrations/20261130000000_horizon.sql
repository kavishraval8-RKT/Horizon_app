begin;

create extension if not exists btree_gist with schema extensions;
set local search_path = public, extensions;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '' check (length(name) <= 100),
  role text not null default 'member' check (role in ('member', 'admin')),
  active boolean not null default false
);

create function public.create_horizon_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, name)
  values (new.id, left(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), 100));
  return new;
end;
$$;

create trigger on_horizon_user_created after insert on auth.users
for each row execute function public.create_horizon_profile();

insert into public.profiles (id) select id from auth.users on conflict do nothing;

create function public.is_horizon_member()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.profiles where id = auth.uid() and active);
$$;

create function public.is_horizon_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.profiles where id = auth.uid() and active and role = 'admin');
$$;

create table public.inventory (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 160),
  department text not null check (department in ('Avionics', 'Mechanical')),
  category text not null default '' check (length(category) <= 100),
  total_quantity integer not null check (total_quantity >= 0),
  available_quantity integer not null check (available_quantity between 0 and total_quantity),
  archived boolean not null default false
);

create table public.stock_operations (
  id uuid not null,
  actor uuid not null references public.profiles(id),
  lines jsonb not null,
  primary key (actor, id)
);

create table public.inventory_logs (
  id uuid primary key default gen_random_uuid(),
  item uuid not null references public.inventory(id),
  "user" uuid not null references public.profiles(id),
  quantity integer not null check (quantity > 0),
  action text not null check (action in ('Checked Out', 'Returned', 'Returned Damaged', 'Damaged', 'Restocked')),
  batch uuid not null,
  notes text not null default '' check (length(notes) <= 2000),
  photo text,
  created timestamptz not null default clock_timestamp()
);

create index inventory_logs_item_user on public.inventory_logs (item, "user");
create index inventory_logs_user_created on public.inventory_logs ("user", created, id);
create index inventory_logs_photo on public.inventory_logs (photo) where photo is not null;

create table public.progress_reports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles(id),
  tasks_completed text not null check (length(trim(tasks_completed)) between 1 and 8000),
  current_blockers text not null default '' check (length(current_blockers) <= 8000),
  created timestamptz not null default now()
);

create table public.procurement_requests (
  id uuid primary key default gen_random_uuid(),
  requested_by uuid not null default auth.uid() references public.profiles(id),
  item_name text not null check (length(trim(item_name)) between 1 and 160),
  quantity integer not null check (quantity > 0),
  department text not null check (department in ('Avionics', 'Mechanical')),
  justification text not null default '' check (length(justification) <= 8000),
  vendor_link text not null default '' check (length(vendor_link) <= 2000),
  status text not null default 'Pending' check (status in ('Pending', 'Approved', 'Rejected', 'Ordered', 'Delivered')),
  created timestamptz not null default now(),
  updated timestamptz not null default now()
);

create function public.mark_request_updated()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status is distinct from old.status then
    new.updated := now();
  end if;
  return new;
end;
$$;

create trigger procurement_status_updated before update of status on public.procurement_requests
for each row execute function public.mark_request_updated();

create table public.equipment (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 160),
  notes text not null default '' check (length(notes) <= 2000)
);

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  equipment uuid not null references public.equipment(id) on delete cascade,
  "user" uuid not null default auth.uid() references public.profiles(id),
  "start" timestamptz not null,
  "end" timestamptz not null,
  purpose text not null default '' check (length(purpose) <= 2000),
  constraint booking_valid_times check ("end" > "start" and "end" - "start" <= interval '24 hours'),
  constraint booking_no_overlap exclude using gist
    (equipment with =, tstzrange("start", "end", '[)') with &&)
);

create index bookings_equipment_start on public.bookings (equipment, "start");

alter table public.profiles enable row level security;
alter table public.inventory enable row level security;
alter table public.stock_operations enable row level security;
alter table public.inventory_logs enable row level security;
alter table public.progress_reports enable row level security;
alter table public.procurement_requests enable row level security;
alter table public.equipment enable row level security;
alter table public.bookings enable row level security;

revoke all on public.profiles, public.inventory, public.stock_operations, public.inventory_logs,
  public.progress_reports, public.procurement_requests, public.equipment, public.bookings
  from public, anon, authenticated;

grant select on public.profiles, public.inventory, public.inventory_logs, public.progress_reports,
  public.procurement_requests, public.equipment, public.bookings to authenticated;
grant update (name) on public.profiles to authenticated;
grant insert (id, name, department, category, total_quantity, available_quantity) on public.inventory to authenticated;
grant insert (id, user_id, tasks_completed, current_blockers), delete on public.progress_reports to authenticated;
grant insert (id, requested_by, item_name, quantity, department, justification, vendor_link, status),
  update (status), delete on public.procurement_requests to authenticated;
grant insert (id, name, notes), delete on public.equipment to authenticated;
grant insert (id, equipment, "user", "start", "end", purpose), delete on public.bookings to authenticated;

create policy profiles_read on public.profiles for select to authenticated
using (id = (select auth.uid()) or (active and (select public.is_horizon_member())));
create policy profiles_rename_self on public.profiles for update to authenticated
using (id = (select auth.uid()) and active)
with check (id = (select auth.uid()) and active);

create policy inventory_read on public.inventory for select to authenticated
using ((select public.is_horizon_member()));
create policy inventory_add on public.inventory for insert to authenticated
with check ((select public.is_horizon_admin()) and available_quantity = total_quantity and not archived);

create policy ledger_read on public.inventory_logs for select to authenticated
using ((select public.is_horizon_member()) and ("user" = (select auth.uid()) or (select public.is_horizon_admin())));

create policy reports_read on public.progress_reports for select to authenticated
using ((select public.is_horizon_member()) and (user_id = (select auth.uid()) or (select public.is_horizon_admin())));
create policy reports_create on public.progress_reports for insert to authenticated
with check ((select public.is_horizon_member()) and user_id = (select auth.uid()));
create policy reports_delete on public.progress_reports for delete to authenticated
using ((select public.is_horizon_admin()));

create policy requests_read on public.procurement_requests for select to authenticated
using ((select public.is_horizon_member()) and (requested_by = (select auth.uid()) or (select public.is_horizon_admin())));
create policy requests_create on public.procurement_requests for insert to authenticated
with check ((select public.is_horizon_member()) and requested_by = (select auth.uid()) and status = 'Pending');
create policy requests_manage on public.procurement_requests for update to authenticated
using ((select public.is_horizon_admin())) with check ((select public.is_horizon_admin()));
create policy requests_delete on public.procurement_requests for delete to authenticated
using ((select public.is_horizon_admin()));

create policy equipment_read on public.equipment for select to authenticated using ((select public.is_horizon_member()));
create policy equipment_create on public.equipment for insert to authenticated with check ((select public.is_horizon_admin()));
create policy equipment_delete on public.equipment for delete to authenticated using ((select public.is_horizon_admin()));

create policy bookings_read on public.bookings for select to authenticated using ((select public.is_horizon_member()));
create policy bookings_create on public.bookings for insert to authenticated
with check (
  (select public.is_horizon_member()) and "user" = (select auth.uid())
  and "start" >= statement_timestamp() and "end" <= statement_timestamp() + interval '91 days'
);
create policy bookings_cancel on public.bookings for delete to authenticated
using ((select public.is_horizon_member()) and ("user" = (select auth.uid()) or (select public.is_horizon_admin())));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ledger-photos', 'ledger-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy ledger_photos_upload on storage.objects for insert to authenticated
with check (
  bucket_id = 'ledger-photos' and (select public.is_horizon_member())
  and split_part(name, '/', 1) = (select auth.uid())::text
);
create policy ledger_photos_read on storage.objects for select to authenticated
using (
  bucket_id = 'ledger-photos' and (select public.is_horizon_member())
  and exists (select 1 from public.inventory_logs where photo = storage.objects.name)
);

create function public.apply_stock(operation_id uuid, lines jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor_id uuid := auth.uid();
  item_row public.inventory%rowtype;
  line record;
  available_next integer;
  held bigint;
  original jsonb;
  inserted integer;
begin
  if not public.is_horizon_member() then
    raise exception using errcode = '42501', message = 'Your Horizon account is inactive.';
  end if;
  if operation_id is null or jsonb_typeof(lines) is distinct from 'array' then
    raise exception 'A stock operation needs an ID and a list of parts.';
  end if;
  if jsonb_array_length(lines) not between 1 and 100 then
    raise exception 'Submit between 1 and 100 stock lines at a time.';
  end if;

  insert into public.stock_operations (id, actor, lines)
  values (operation_id, actor_id, lines) on conflict (actor, id) do nothing;
  get diagnostics inserted = row_count;
  if inserted = 0 then
    select o.lines into original from public.stock_operations o
    where o.actor = actor_id and o.id = operation_id;
    if original = lines then return; end if;
    raise exception 'This stock operation already succeeded. Reopen the form before making new changes.';
  end if;

  -- Lock all affected items in UUID order before checking either stock or holdings.
  perform i.id from public.inventory i
  where i.id in (select (value ->> 'item')::uuid from jsonb_array_elements(lines))
  order by i.id for update;

  for line in select * from jsonb_to_recordset(lines)
    as r(item uuid, action text, quantity integer, notes text, photo text)
  loop
    select * into item_row from public.inventory where id = line.item and not archived;
    if not found then raise exception 'A part in this operation is no longer available.'; end if;
    if line.quantity is null or line.quantity <= 0 then
      raise exception '%: quantity must be positive.', item_row.name;
    end if;

    case line.action
      when 'Checked Out', 'Damaged' then
        if line.quantity > item_row.available_quantity then
          raise exception '%: only % available.', item_row.name, item_row.available_quantity
            using detail = line.item::text;
        end if;
        available_next := item_row.available_quantity - line.quantity;
      when 'Returned', 'Returned Damaged' then
        select coalesce(sum(case when action = 'Checked Out' then quantity else -quantity end), 0)
        into held from public.inventory_logs
        where item = line.item and "user" = actor_id
          and action in ('Checked Out', 'Returned', 'Returned Damaged');
        if line.quantity > held then
          raise exception '%: you only have % checked out.', item_row.name, held
            using detail = line.item::text;
        end if;
        available_next := item_row.available_quantity;
        if line.action = 'Returned' then
          if line.quantity > item_row.total_quantity - available_next then
            raise exception '%: only % more fit.', item_row.name, item_row.total_quantity - available_next;
          end if;
          available_next := available_next + line.quantity;
        end if;
      when 'Restocked' then
        if not public.is_horizon_admin() then raise exception 'Only admins can restock.'; end if;
        if line.quantity > item_row.total_quantity - item_row.available_quantity
          - (select coalesce(sum(case when action = 'Checked Out' then quantity else -quantity end), 0)
             from public.inventory_logs where item = line.item
               and action in ('Checked Out', 'Returned', 'Returned Damaged')) then
          raise exception '%: restock would replace stock still held by members.', item_row.name;
        end if;
        available_next := item_row.available_quantity + line.quantity;
      else
        raise exception 'Unknown stock action.';
    end case;

    if line.photo is not null and (
      split_part(line.photo, '/', 1) <> actor_id::text
      or split_part(line.photo, '/', 2) <> operation_id::text
      or not exists (select 1 from storage.objects where bucket_id = 'ledger-photos' and name = line.photo)
    ) then
      raise exception 'The ledger photo is missing or belongs to a different operation.';
    end if;

    update public.inventory set available_quantity = available_next where id = line.item;
    insert into public.inventory_logs (item, "user", quantity, action, batch, notes, photo)
    values (line.item, actor_id, line.quantity, line.action, operation_id, coalesce(line.notes, ''), line.photo);
  end loop;
end;
$$;

create function public.edit_inventory(item_id uuid, item_name text, new_total integer)
returns void language plpgsql security definer set search_path = '' as $$
declare
  current_item public.inventory%rowtype;
  unavailable integer;
begin
  if not public.is_horizon_admin() then raise exception using errcode = '42501', message = 'Only admins can edit inventory.'; end if;
  select * into current_item from public.inventory where id = item_id and not archived for update;
  if not found then raise exception 'This part is no longer available.'; end if;
  unavailable := current_item.total_quantity - current_item.available_quantity;
  if new_total is null or new_total < unavailable then
    raise exception 'The total must be at least % because those units are unavailable.', unavailable;
  end if;
  update public.inventory
  set name = item_name, total_quantity = new_total, available_quantity = new_total - unavailable
  where id = item_id;
end;
$$;

create function public.archive_inventory(item_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_horizon_admin() then raise exception using errcode = '42501', message = 'Only admins can remove inventory.'; end if;
  perform id from public.inventory where id = item_id and not archived for update;
  if not found then return; end if;
  if exists (
    select 1 from public.inventory_logs where item = item_id
      and action in ('Checked Out', 'Returned', 'Returned Damaged')
    group by "user" having sum(case when action = 'Checked Out' then quantity else -quantity end) > 0
  ) then
    raise exception 'Return all checked-out units before removing this part.';
  end if;
  update public.inventory set archived = true where id = item_id;
end;
$$;

revoke execute on function public.create_horizon_profile(), public.mark_request_updated(),
  public.is_horizon_member(), public.is_horizon_admin(), public.apply_stock(uuid, jsonb),
  public.edit_inventory(uuid, text, integer), public.archive_inventory(uuid)
  from public, anon, authenticated;

grant execute on function public.is_horizon_member(), public.is_horizon_admin(),
  public.apply_stock(uuid, jsonb), public.edit_inventory(uuid, text, integer), public.archive_inventory(uuid)
  to authenticated;

commit;
