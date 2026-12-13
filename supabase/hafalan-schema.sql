-- GTG Hub: skema Hafalan Kosakata (Leitner 5 kotak, jeda 1/3/7/14/30 hari).
-- Jalankan SEKALI di Supabase Dashboard -> SQL Editor -> Run.
-- Idempoten: aman dijalankan ulang.
-- Setiap pengguna hanya bisa mengakses progres hafalannya sendiri (RLS).
-- Tanpa file ini aplikasi tetap jalan: hafalan tersimpan lokal saja dan
-- status sinkron hafalan menampilkan penyebab gagalnya dengan jujur.

create table if not exists public.hafalan_progress (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  word_id text not null,
  box integer not null default 1 check (box between 1 and 5),
  due_date date not null default current_date,
  correct_count integer not null default 0,
  wrong_count integer not null default 0,
  last_reviewed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (user_id, word_id)
);

create index if not exists hafalan_progress_user_due_idx
  on public.hafalan_progress (user_id, due_date);

alter table public.hafalan_progress enable row level security;

drop policy if exists "hafalan_progress: milik sendiri"
  on public.hafalan_progress;
create policy "hafalan_progress: milik sendiri"
  on public.hafalan_progress for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Akses tabel untuk pengguna yang sudah login. WAJIB: tanpa GRANT ini,
-- query dari aplikasi ditolak (42501 permission denied) walau RLS benar.
-- RLS di atas tetap membatasi setiap pengguna ke datanya sendiri.
-- Role anon sengaja tidak diberi akses (tamu tidak menyentuh tabel ini).
grant select, insert, update, delete
  on public.hafalan_progress
  to authenticated;
