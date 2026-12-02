create table if not exists public.songs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null,
  artist text not null default 'Unknown artist',
  storage_path text not null unique,
  created_at timestamptz not null default now()
);

alter table public.songs
  add column if not exists cover_art_path text;

create table if not exists public.shared_playlists (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  song_paths jsonb not null default '[]'::jsonb
    check (jsonb_typeof(song_paths) = 'array'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_id, name)
);

create table if not exists public.app_admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.user_access (
  user_id uuid primary key references auth.users (id) on delete cascade,
  email text not null default '',
  name text not null default '',
  nickname text not null default '',
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create or replace view public.user_access_cache
with (security_invoker = true)
as
select user_id, email, name, nickname, status, created_at, updated_at, reviewed_at
from public.user_access;

create table if not exists public.app_usage_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  recorded_at timestamptz not null default now()
);

create table if not exists public.user_library_state (
  user_id uuid primary key references auth.users (id) on delete cascade,
  state jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists app_usage_events_recorded_at_idx
  on public.app_usage_events (recorded_at);

create or replace function public.is_novafy_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.app_admins
    where user_id = auth.uid()
  );
$$;

create or replace function public.is_novafy_user_approved()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_novafy_admin()
    or exists (
      select 1
      from public.user_access
      where user_id = auth.uid()
        and status = 'approved'
    );
$$;

create or replace function public.create_pending_user_access()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.user_access (user_id, email, name, nickname, status)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data ->> 'name', ''),
    coalesce(new.raw_user_meta_data ->> 'nickname', ''),
    case
      when lower(coalesce(new.email, '')) = lower('sayankumarr02@gmail.com')
        then 'approved'
      else 'pending'
    end
  )
  on conflict (user_id) do nothing;

  if lower(coalesce(new.email, '')) = lower('sayankumarr02@gmail.com') then
    insert into public.app_admins (user_id)
    values (new.id)
    on conflict (user_id) do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists novafy_create_pending_access on auth.users;
create trigger novafy_create_pending_access
  after insert on auth.users
  for each row execute function public.create_pending_user_access();

create or replace function public.sync_user_access_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.user_access
  set email = coalesce(new.email, ''),
      name = coalesce(new.raw_user_meta_data ->> 'name', ''),
      nickname = coalesce(new.raw_user_meta_data ->> 'nickname', ''),
      updated_at = now()
  where user_id = new.id;
  return new;
end;
$$;

drop trigger if exists novafy_sync_access_profile on auth.users;
create trigger novafy_sync_access_profile
  after update of email, raw_user_meta_data on auth.users
  for each row execute function public.sync_user_access_profile();

create or replace function public.stamp_user_access_update()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  if old.status is distinct from new.status then
    new.reviewed_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists novafy_stamp_user_access_update on public.user_access;
create trigger novafy_stamp_user_access_update
  before update on public.user_access
  for each row execute function public.stamp_user_access_update();

insert into public.user_access (user_id, email, name, nickname, status)
select
  users.id,
  coalesce(users.email, ''),
  coalesce(users.raw_user_meta_data ->> 'name', ''),
  coalesce(users.raw_user_meta_data ->> 'nickname', ''),
  'pending'
from auth.users as users
on conflict (user_id) do nothing;

insert into public.app_admins (user_id)
select users.id
from auth.users as users
where lower(users.email) = lower('sayankumarr02@gmail.com')
on conflict (user_id) do nothing;

update public.user_access as access
set status = 'approved'
from auth.users as users
where access.user_id = users.id
  and lower(users.email) = lower('sayankumarr02@gmail.com');

create or replace function public.admin_daily_usage(p_days integer default 14)
returns table (usage_day date, active_users bigint, sessions bigint)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_novafy_admin() then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  if p_days is null or p_days < 1 or p_days > 90 then
    raise exception 'Days must be between 1 and 90' using errcode = '22023';
  end if;

  return query
  select
    dates.day::date,
    count(distinct events.user_id),
    count(events.id)
  from generate_series(
    (current_date - (p_days - 1))::timestamp,
    current_date::timestamp,
    interval '1 day'
  ) as dates(day)
  left join public.app_usage_events as events
    on events.recorded_at >= dates.day
    and events.recorded_at < dates.day + interval '1 day'
  group by dates.day
  order by dates.day;
end;
$$;

alter table public.app_admins enable row level security;
alter table public.user_access enable row level security;
alter table public.app_usage_events enable row level security;
alter table public.user_library_state enable row level security;
alter table public.shared_playlists enable row level security;

grant select on public.app_admins to authenticated;
grant select, update on public.user_access to authenticated;
grant select, update on public.user_access_cache to authenticated;
grant select, insert on public.app_usage_events to authenticated;
grant select, insert, update on public.user_library_state to authenticated;
grant select, insert, update, delete on public.shared_playlists to authenticated;
grant execute on function public.is_novafy_admin() to authenticated;
grant execute on function public.is_novafy_user_approved() to authenticated;
revoke all on function public.admin_daily_usage(integer) from public;
grant execute on function public.admin_daily_usage(integer) to authenticated;

drop policy if exists "Users and admins can read admin assignments"
  on public.app_admins;
create policy "Users and admins can read admin assignments"
  on public.app_admins for select
  using (user_id = auth.uid() or public.is_novafy_admin());

drop policy if exists "Users and admins can read access profiles"
  on public.user_access;
create policy "Users and admins can read access profiles"
  on public.user_access for select
  using (user_id = auth.uid() or public.is_novafy_admin());

drop policy if exists "Admins can review access profiles"
  on public.user_access;
create policy "Admins can review access profiles"
  on public.user_access for update
  using (public.is_novafy_admin())
  with check (public.is_novafy_admin());

drop policy if exists "Approved users can record their app usage"
  on public.app_usage_events;
create policy "Approved users can record their app usage"
  on public.app_usage_events for insert
  with check (user_id = auth.uid() and public.is_novafy_user_approved());

drop policy if exists "Admins can read app usage"
  on public.app_usage_events;
create policy "Admins can read app usage"
  on public.app_usage_events for select
  using (public.is_novafy_admin());

drop policy if exists "Users can read their cloud library state"
  on public.user_library_state;
create policy "Users can read their cloud library state"
  on public.user_library_state for select
  using (user_id = auth.uid() and public.is_novafy_user_approved());

drop policy if exists "Users can create their cloud library state"
  on public.user_library_state;
create policy "Users can create their cloud library state"
  on public.user_library_state for insert
  with check (user_id = auth.uid() and public.is_novafy_user_approved());

drop policy if exists "Users can update their cloud library state"
  on public.user_library_state;
create policy "Users can update their cloud library state"
  on public.user_library_state for update
  using (user_id = auth.uid() and public.is_novafy_user_approved())
  with check (user_id = auth.uid() and public.is_novafy_user_approved());

alter table public.songs enable row level security;
grant select, insert, update, delete on public.songs to authenticated;

drop policy if exists "Users can read their songs" on public.songs;
create policy "Users can read their songs"
  on public.songs for select
  using (public.is_novafy_user_approved());

drop policy if exists "Users can add their songs" on public.songs;
create policy "Users can add their songs"
  on public.songs for insert
  with check (auth.uid() = user_id and public.is_novafy_user_approved());

drop policy if exists "Users can edit their songs" on public.songs;
create policy "Users can edit their songs"
  on public.songs for update
  using (
    (auth.uid() = user_id or public.is_novafy_admin())
    and public.is_novafy_user_approved()
  )
  with check (
    (auth.uid() = user_id or public.is_novafy_admin())
    and public.is_novafy_user_approved()
  );

drop policy if exists "Users can remove their songs" on public.songs;
create policy "Users can remove their songs"
  on public.songs for delete
  using (public.is_novafy_admin());

drop policy if exists "Approved users can read shared playlists"
  on public.shared_playlists;
create policy "Approved users can read shared playlists"
  on public.shared_playlists for select
  using (public.is_novafy_user_approved());

drop policy if exists "Users can create their shared playlists"
  on public.shared_playlists;
create policy "Users can create their shared playlists"
  on public.shared_playlists for insert
  with check (
    owner_id = auth.uid()
    and public.is_novafy_user_approved()
  );

drop policy if exists "Owners can update their shared playlists"
  on public.shared_playlists;
create policy "Owners can update their shared playlists"
  on public.shared_playlists for update
  using (owner_id = auth.uid() and public.is_novafy_user_approved())
  with check (owner_id = auth.uid() and public.is_novafy_user_approved());

drop policy if exists "Owners can delete their shared playlists"
  on public.shared_playlists;
create policy "Owners can delete their shared playlists"
  on public.shared_playlists for delete
  using (owner_id = auth.uid() and public.is_novafy_user_approved());

insert into storage.buckets (id, name, public)
values ('novafy-music', 'novafy-music', false)
on conflict (id) do update set public = false;

drop policy if exists "Users can read their music files" on storage.objects;
create policy "Users can read their music files"
  on storage.objects for select
  using (
    bucket_id = 'novafy-music'
    and public.is_novafy_user_approved()
  );

drop policy if exists "Users can upload their music files" on storage.objects;
create policy "Users can upload their music files"
  on storage.objects for insert
  with check (
    bucket_id = 'novafy-music'
    and (storage.foldername(name))[1] = auth.uid()::text
    and public.is_novafy_user_approved()
  );

drop policy if exists "Users can update their music files" on storage.objects;
create policy "Users can update their music files"
  on storage.objects for update
  using (
    bucket_id = 'novafy-music'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or public.is_novafy_admin()
    )
    and public.is_novafy_user_approved()
  )
  with check (
    bucket_id = 'novafy-music'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or public.is_novafy_admin()
    )
    and public.is_novafy_user_approved()
  );

drop policy if exists "Users can delete their music files" on storage.objects;
create policy "Users can delete their music files"
  on storage.objects for delete
  using (
    bucket_id = 'novafy-music'
    and public.is_novafy_admin()
    and public.is_novafy_user_approved()
  );

notify pgrst, 'reload schema';
