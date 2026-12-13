-- Alternatif hosting APK update di Supabase Storage.
-- Jalankan SEKALI di Supabase Dashboard -> SQL Editor -> Run.
-- Membuat bucket publik "app-releases" (APK bisa diunduh siapa saja,
-- unggah hanya lewat Dashboard/service role oleh pemilik project).
insert into storage.buckets (id, name, public)
values ('app-releases', 'app-releases', true)
on conflict (id) do update set public = true;
-- Setelah bucket ada: Dashboard -> Storage -> app-releases -> Upload APK,
-- lalu ganti apk_url di version.json ke URL publik file tersebut:
-- https://ezihzrmnbponmstgzjvo.supabase.co/storage/v1/object/public/app-releases/GTG-Hub-arm64.apk
