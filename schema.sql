-- BRT SMART LOST & FOUND | Supabase SQL
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null default 'station_staff' check (role in ('owner','station_staff')),
  station text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  ticket_no text unique not null default ('BRT-' || upper(substr(encode(gen_random_bytes(5),'hex'),1,8))),
  kind text not null check (kind in ('مفقود مني','عثرْت عليها')),
  station text not null,
  item text not null,
  color text not null,
  incident_date date not null,
  incident_time time,
  phone text not null,
  details text,
  status text not null default 'جديد' check (status in ('جديد','جاري البحث','تم العثور','تم التسليم')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

create or replace function public.is_active_staff()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active=true); $$;

create or replace function public.is_owner()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active=true and p.role='owner'); $$;

alter table public.profiles enable row level security;
alter table public.reports enable row level security;

drop policy if exists "staff read own profile" on public.profiles;
create policy "staff read own profile" on public.profiles for select to authenticated
using (id=auth.uid() or public.is_owner());

drop policy if exists "owner manage profiles" on public.profiles;
create policy "owner manage profiles" on public.profiles for all to authenticated
using (public.is_owner()) with check (public.is_owner());

drop policy if exists "public create report" on public.reports;
create policy "public create report" on public.reports for insert to anon, authenticated
with check (status='جديد' and updated_by is null);

drop policy if exists "staff read reports" on public.reports;
create policy "staff read reports" on public.reports for select to authenticated
using (public.is_active_staff() and (public.is_owner() or station=(select p.station from public.profiles p where p.id=auth.uid())));

drop policy if exists "staff update reports" on public.reports;
create policy "staff update reports" on public.reports for update to authenticated
using (public.is_active_staff() and (public.is_owner() or station=(select p.station from public.profiles p where p.id=auth.uid())))
with check (public.is_active_staff() and (public.is_owner() or station=(select p.station from public.profiles p where p.id=auth.uid())));

-- Only owner can export/select all stations. Station staff see only their assigned station.
grant usage on schema public to anon, authenticated;
grant insert on public.reports to anon, authenticated;
grant select, update on public.reports to authenticated;
grant select on public.profiles to authenticated;
grant insert, update, delete on public.profiles to authenticated;

-- Enable realtime for report changes.
alter publication supabase_realtime add table public.reports;

-- After creating the first Auth user in Supabase Dashboard, add it as owner:
-- replace UUID with that user's auth.users.id and use a strong unique password.
-- insert into public.profiles(id,full_name,role,station)
-- values ('AUTH-USER-UUID','مدير النظام','owner',null);

-- Add employees by creating Auth users, then inserting their profiles.
-- insert into public.profiles(id,full_name,role,station)
-- values ('EMPLOYEE-AUTH-UUID','اسم الموظف','station_staff','المعادي');

