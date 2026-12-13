-- GTG Hub: skema konten hibrida lokal + Supabase.
-- Jalankan SEKALI di Supabase Dashboard -> SQL Editor -> Run,
-- LALU jalankan content-seed.sql. Idempoten: aman dijalankan ulang.
-- Publik hanya boleh membaca konten aktif; penulisan hanya lewat
-- dashboard/service role (tidak ada policy tulis untuk anon/authenticated).

create table if not exists public.content_units (
  id text primary key,
  bagian integer not null default 1,
  urutan integer not null,
  judul text not null,
  subjudul text not null default '',
  ikon text not null default 'school',
  tujuan text not null default '',
  kalimat_kunci jsonb not null default '[]'::jsonb,
  catatan_kesalahan text not null default '',
  versi integer not null default 1,
  aktif boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.content_questions (
  id text primary key,
  unit_id text not null references public.content_units(id) on delete cascade,
  urutan integer not null,
  jenis text not null,
  soal text not null,
  pilihan jsonb not null default '[]'::jsonb,
  jawaban text not null,
  penjelasan text not null default '',
  audio_text text,
  kata jsonb,
  aktif boolean not null default true,
  updated_at timestamptz not null default now()
);

create index if not exists content_units_urutan_idx
  on public.content_units (bagian, urutan) where aktif;
create index if not exists content_questions_unit_idx
  on public.content_questions (unit_id, urutan) where aktif;

alter table public.content_units enable row level security;
alter table public.content_questions enable row level security;

drop policy if exists "konten unit aktif publik" on public.content_units;
create policy "konten unit aktif publik"
  on public.content_units for select
  to anon, authenticated
  using (aktif);

drop policy if exists "soal aktif publik" on public.content_questions;
create policy "soal aktif publik"
  on public.content_questions for select
  to anon, authenticated
  using (aktif);

grant select on public.content_units to anon, authenticated;
grant select on public.content_questions to anon, authenticated;
