# GTG Hub

Aplikasi belajar untuk semua umur. Modul pertama: **English For GTG** —
belajar percakapan Bahasa Inggris sehari-hari yang seru dan interaktif,
gaya jalur belajar visual seperti Duolingo dengan konteks Indonesia/Bali.
Modul Bahasa Jepang menyusul. Gratis.

Platform versi pertama: Android (Flutter) + web. iOS menyusul.

## Fase 2 (saat ini)

- Layar Pembuka -> Daftar (nama, umur, target belajar, target harian)
- Beranda jalur belajar visual: streak, XP, target harian, node unit
  selesai / aktif / terkunci
- Detail unit + pelajaran interaktif Unit 1 "Sapaan & Perkenalan":
  pilih arti, susun kata, dengar-pilih (TTS), lengkapi dialog,
  umpan balik benar/salah + penjelasan, layar hasil XP
- Profil + ulang dari awal
- Login/daftar email + kata sandi (Supabase Auth), mode tamu tetap
  bisa belajar lokal. Sesi persisten, tombol Keluar di Profil.
- Sinkron progres ke Supabase: profil, XP, streak, unit selesai
  (gabung ambil nilai lebih besar agar tidak hilang). Offline tetap
  jalan lokal, status sinkron tampil jujur di Profil.

Catatan Confirm email: bila Supabase Auth mengaktifkan konfirmasi
email, pengguna baru harus mengklik tautan verifikasi di email
sebelum bisa masuk (aplikasi menampilkan petunjuknya). Untuk aplikasi
gratis semua umur disarankan mematikan Confirm email di Supabase
Dashboard -> Authentication -> Providers -> Email, agar daftar
langsung masuk; keputusan di pemilik project.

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

## Cek dari localhost (web)

1. Build web: `flutter build web --release --dart-define=SUPABASE_ANON_KEY=ANON_KEY`
2. Double-click `jalankan-localhost.bat` di folder proyek.
3. Browser membuka http://localhost:8080 (server Node tanpa dependensi,
   `server-localhost.js`, menyajikan `build/web`).
4. Berhenti: tutup jendela bat atau tekan Ctrl+C.

Catatan: ikon web PNG (favicon dan icons) tidak ikut snapshot teks;
jalankan `flutter create --platforms=web .` untuk menghasilkannya ulang.

## Update dari dalam aplikasi
Aplikasi mengecek `version.json` di repo ini saat dibuka dan lewat tombol
Cek Update di Profil. Bila `build` di version.json lebih besar dari build
terpasang, aplikasi menawarkan unduh APK dari `apk_url`.
Rilis baru: naikkan version di pubspec.yaml + kAppVersion/kAppBuild di
lib/main.dart, build APK arm64 release, unggah APK ke GitHub Releases
dengan tag v<versi> dan nama file GTG-Hub-arm64.apk, lalu perbarui
version.json (version, build, apk_url, notes) dan push.

## Keystore rilis (WAJIB dibackup, jangan hilang)
APK release ditandatangani keystore tetap di PC:
android/keystore/gtg-hub-release.jks dengan android/key.properties.
Keduanya TIDAK di-commit (.gitignore). Backup keduanya di tempat aman;
bila hilang, aplikasi terpasang tidak bisa ditimpa update dan pengguna
harus hapus aplikasi lalu install ulang. Jangan bagikan password-nya.

## Materi hibrida lokal + Supabase (1.2.4)
Materi tertanam di aplikasi sebagai cadangan offline. Saat online,
aplikasi mengunduh materi dari tabel Supabase `content_units` dan
`content_questions`, menyimpan cache lokal, dan memakainya; sumber
materi + versi konten tampil di Profil. Materi baru cukup diubah di
tabel itu (naikkan kolom `versi`), muncul tanpa update APK.
Sekali saja di Supabase SQL Editor, berurutan:
1. Jalankan `supabase/content-schema.sql`
2. Jalankan `supabase/content-seed.sql` (Unit 1-6, sama dengan bawaan)
Publik hanya bisa membaca konten aktif (RLS); menulis hanya dashboard.

## Bagian 2 + Hafalan Kosakata (1.3.0)
Unit 7-12 Bagian 2 "Hidup Sehari-hari" (Rumah & Rutinitas, Cuaca &
Basa-basi, Telepon & Chat, Kesehatan, Hobi & Rencana, Perasaan &
Pendapat) pola sama Unit 1-6: tujuan can-do, 6 kalimat kunci yang bisa
didengar, catatan kesalahan umum orang Indonesia, 8 soal campuran,
kunci berurutan lanjut dari Unit 6. Materi tertanam di aplikasi dan
juga seed cloud `supabase/content-seed-bagian2.sql`; unit tertanam dari
bagian yang belum ada di cloud tetap tampil, jadi Bagian 2 muncul
sebelum seed dijalankan.

Hafalan Kosakata: 120 kata Unit 1-12 (10 per unit, arti + contoh kalimat
+ audio TTS), mode flashcard (Lagi/Sulit/Bagus/Mudah) dan pilih arti,
Leitner 5 kotak jeda 1/3/7/14/30 hari, ulangan jatuh tempo didahulukan,
statistik dikuasai/sedang belajar/jatuh tempo/streak. Progres lokal
shared_preferences + sinkron cloud tabel `hafalan_progress`.

Sekali saja di Supabase SQL Editor, berurutan:
1. `supabase/fix-sync-grants.sql` (bila belum pernah)
2. `supabase/content-schema.sql` (bila belum pernah)
3. `supabase/content-seed.sql` (Unit 1-6, bila belum pernah)
4. `supabase/content-seed-bagian2.sql` (Unit 7-12)
5. `supabase/hafalan-schema.sql` (tabel hafalan + RLS + GRANT)
Semua idempoten, aman dijalankan ulang.
