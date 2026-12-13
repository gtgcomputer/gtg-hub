-- GTG Hub - perbaikan sinkron cloud (GRANT tabel)
-- Jalankan SEKALI di Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Skrip ini idempoten: aman dijalankan ulang.
--
-- Penyebab sinkron gagal: tabel profiles/user_progress/daily_activity
-- dibuat tanpa GRANT untuk role authenticated, sehingga semua query dari
-- aplikasi yang sudah login ditolak PostgreSQL (42501 permission denied),
-- walau kebijakan Row Level Security-nya sudah benar.
-- GRANT di bawah hanya membuka akses tabel untuk pengguna yang sudah
-- login; RLS tetap membatasi setiap pengguna ke datanya sendiri.
-- Role anon sengaja TIDAK diberi akses: tamu tidak menyentuh tabel ini.

grant select, insert, update, delete
  on public.profiles, public.user_progress, public.daily_activity
  to authenticated;
