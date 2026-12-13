# GTG Hub

Aplikasi belajar untuk semua umur. Modul pertama: **English For GTG** —
belajar percakapan Bahasa Inggris sehari-hari yang seru dan interaktif,
gaya jalur belajar visual seperti Duolingo dengan konteks Indonesia/Bali.
Modul Bahasa Jepang menyusul. Gratis.

Platform versi pertama: Android (Flutter) + web. iOS menyusul.

## Fase 1 (saat ini)

- Layar Pembuka -> Daftar (nama, umur, target belajar, target harian)
- Beranda jalur belajar visual: streak, XP, target harian, node unit
  selesai / aktif / terkunci
- Detail unit + pelajaran interaktif Unit 1 "Sapaan & Perkenalan":
  pilih arti, susun kata, dengar-pilih (TTS), lengkapi dialog,
  umpan balik benar/salah + penjelasan, layar hasil XP
- Profil + ulang dari awal
- Progres tersimpan lokal di perangkat (shared_preferences).
  Login Supabase dan sinkron cloud menyusul fase berikut.

## Cara build (Windows)

Syarat: Flutter SDK + Android SDK terpasang.

```bat
cd C:\Users\DS\gtg-vibe-coding\english-for-gtg
flutter pub get
flutter analyze
flutter build apk --debug --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

APK hasil build: `build\app\outputs\flutter-apk\app-debug.apk`

Anon key diambil dari Supabase Dashboard -> Settings -> API ->
anon public key. Anon key adalah kunci publik klien; keamanan data
dijaga Row Level Security. JANGAN pernah memasukkan service role key
ke aplikasi atau repo ini.

## Supabase (sekali saja)

1. Buka Supabase Dashboard project GTG Hub.
2. Menu **SQL Editor** -> **New query**.
3. Salin seluruh isi `supabase/schema.sql`, tempel, klik **Run**.
4. Berhasil bila muncul pesan sukses tanpa error. Skrip idempoten,
   aman dijalankan ulang.

Skema membuat tabel `profiles`, `user_progress`, `daily_activity`
beserta Row Level Security (pengguna hanya bisa mengakses datanya
sendiri).

## Kurikulum

18 unit dalam 3 bagian (Fondasi Percakapan, Hidup Sehari-hari,
Kerja & Wisata), level A1-B1, penjelasan Bahasa Indonesia, kesalahan
umum orang Indonesia dibahas. Materi wajib lolos cek grammar,
kenaturalan, level CEFR, dan keakuratan arti sebelum masuk aplikasi.

Catatan repo: file biner (gradle-wrapper.jar, ikon launcher PNG) tidak ikut snapshot awal; jalankan `flutter create --platforms=android .` sekali untuk menghasilkannya ulang bila clone baru.
