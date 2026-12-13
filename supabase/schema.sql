-- GTG Hub - skema Supabase fase 1
-- Jalankan SEKALI di Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Skrip ini idempoten: aman dijalankan ulang.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',
  age int check (age between 5 and 100),
  age_group text check (age_group in ('Anak', 'Remaja', 'Dewasa')),
  goal text not null default 'Umum',
  daily_target_minutes int not null default 10,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_progress (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  module text not null default 'english',
  unit_id text not null,
  status text not null default 'active'
    check (status in ('locked', 'active', 'completed')),
  best_score int not null default 0,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (user_id, module, unit_id)
);

create table if not exists public.daily_activity (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  activity_date date not null default current_date,
  xp_earned int not null default 0,
  minutes_learned int not null default 0,
  unique (user_id, activity_date)
);

alter table public.profiles enable row level security;
alter table public.user_progress enable row level security;
alter table public.daily_activity enable row level security;

drop policy if exists "profiles: baca milik sendiri" on public.profiles;
create policy "profiles: baca milik sendiri"
  on public.profiles for select
  using (auth.uid() = id);

drop policy if exists "profiles: ubah milik sendiri" on public.profiles;
create policy "profiles: ubah milik sendiri"
  on public.profiles for all
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "user_progress: milik sendiri" on public.user_progress;
create policy "user_progress: milik sendiri"
  on public.user_progress for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "daily_activity: milik sendiri" on public.daily_activity;
create policy "daily_activity: milik sendiri"
  on public.daily_activity for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Akses tabel untuk pengguna yang sudah login. WAJIB: tanpa GRANT ini,
-- query dari aplikasi ditolak (42501 permission denied) walau RLS benar.
-- RLS di atas tetap membatasi setiap pengguna ke datanya sendiri.
-- Role anon sengaja tidak diberi akses (tamu tidak menyentuh tabel ini).
grant select, insert, update, delete
  on public.profiles, public.user_progress, public.daily_activity
  to authenticated;
