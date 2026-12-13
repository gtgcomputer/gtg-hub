import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      cloudReady = true;
    } catch (_) {
      cloudReady = false;
    }
  }
  runApp(const GtgHubApp());
}

bool cloudReady = false;

SupabaseClient? get supabaseClient =>
    cloudReady ? Supabase.instance.client : null;

User? get cloudUser => supabaseClient?.auth.currentUser;

const Color kGreen = Color(0xFF00A86B);
const Color kTeal = Color(0xFF0B6E8C);

/// Versi aplikasi ini; naikkan bersama pubspec.yaml tiap rilis.
const String kAppVersion = '1.3.0';
const int kAppBuild = 8;

/// Penunjuk versi terbaru di repo publik GTG Hub.
const String kVersionUrl =
    'https://raw.githubusercontent.com/gtgcomputer/gtg-hub/main/version.json';

class AppUpdate {
  const AppUpdate(this.version, this.build, this.apkUrl, this.notes);
  final String version;
  final int build;
  final String apkUrl;
  final String notes;
}

/// Cek update dari version.json repo publik. Null bila sudah terbaru/gagal.
Future<AppUpdate?> checkForUpdate() async {
  try {
    final res = await http
        .get(
          Uri.parse('$kVersionUrl?t=${DateTime.now().millisecondsSinceEpoch}'),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final build = (data['build'] as num?)?.toInt() ?? 0;
    final apkUrl = data['apk_url'] as String? ?? '';
    if (build <= kAppBuild || apkUrl.isEmpty) return null;
    return AppUpdate(
      data['version'] as String? ?? '',
      build,
      apkUrl,
      data['notes'] as String? ?? '',
    );
  } catch (_) {
    return null;
  }
}

Future<void> showUpdateDialog(BuildContext context, AppUpdate update) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Update GTG Hub ${update.version} tersedia'),
      content: Text(
        '${update.notes}\n\nKetuk Update untuk mengunduh APK versi baru. '
        'Setelah unduhan selesai, ketuk file-nya dan izinkan install dari '
        'browser/aplikasi ini bila Android meminta. Data belajarmu tetap aman.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Nanti'),
        ),
        FilledButton.icon(
          onPressed: () async {
            Navigator.of(dialogContext).pop();
            await launchUrl(
              Uri.parse(update.apkUrl),
              mode: LaunchMode.externalApplication,
            );
          },
          icon: const Icon(Icons.system_update),
          label: const Text('Update'),
        ),
      ],
    ),
  );
}

class GtgHubApp extends StatelessWidget {
  const GtgHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GTG Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kGreen),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF3FAF6),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: kGreen.withValues(alpha: 0.18)),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF3FAF6),
          surfaceTintColor: Colors.transparent,
        ),
      ),
      home: const RootPage(),
    );
  }
}

/// Data pengguna lokal (fase 1: tersimpan di perangkat).
class UserData {
  String name = '';
  int age = 0;
  String goal = 'Umum';
  int dailyTarget = 10;
  int xp = 0;
  int streak = 0;
  Set<String> completedUnits = <String>{};
  bool onboarded = false;
  int xpToday = 0;
  String xpDate = '';
  Map<String, int> bestScores = <String, int>{};
  String syncStatus = 'Belum sinkron ke cloud.';

  String get ageGroup {
    if (age <= 12) return 'Anak';
    if (age <= 17) return 'Remaja';
    return 'Dewasa';
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    name = prefs.getString('name') ?? '';
    age = prefs.getInt('age') ?? 0;
    goal = prefs.getString('goal') ?? 'Umum';
    dailyTarget = prefs.getInt('dailyTarget') ?? 10;
    xp = prefs.getInt('xp') ?? 0;
    streak = prefs.getInt('streak') ?? 0;
    completedUnits = (prefs.getStringList('completedUnits') ?? <String>[])
        .toSet();
    onboarded = prefs.getBool('onboarded') ?? false;
    xpToday = prefs.getInt('xpToday') ?? 0;
    xpDate = prefs.getString('xpDate') ?? '';
    bestScores = <String, int>{};
    for (final unit in ContentStore.units) {
      final v = prefs.getInt('bestScore_${unit.id}') ?? 0;
      if (v > 0) bestScores[unit.id] = v;
    }
    final legacyUnit1 = prefs.getInt('bestScoreUnit1') ?? 0;
    if (legacyUnit1 > (bestScores['unit1'] ?? 0)) {
      bestScores['unit1'] = legacyUnit1;
    }
    syncStatus = prefs.getString('syncStatus') ?? 'Belum sinkron ke cloud.';
    final today = CloudSync.todayKey();
    if (xpDate != today) {
      xpDate = today;
      xpToday = 0;
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('name', name);
    await prefs.setInt('age', age);
    await prefs.setString('goal', goal);
    await prefs.setInt('dailyTarget', dailyTarget);
    await prefs.setInt('xp', xp);
    await prefs.setInt('streak', streak);
    await prefs.setStringList('completedUnits', completedUnits.toList());
    await prefs.setBool('onboarded', onboarded);
    await prefs.setInt('xpToday', xpToday);
    await prefs.setString('xpDate', xpDate);
    for (final e in bestScores.entries) {
      await prefs.setInt('bestScore_${e.key}', e.value);
    }
    await prefs.setInt('bestScoreUnit1', bestScores['unit1'] ?? 0);
    await prefs.setString('syncStatus', syncStatus);
  }

  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    name = '';
    age = 0;
    goal = 'Umum';
    dailyTarget = 10;
    xp = 0;
    streak = 0;
    completedUnits = <String>{};
    onboarded = false;
    xpToday = 0;
    xpDate = CloudSync.todayKey();
    bestScores = <String, int>{};
    syncStatus = 'Belum sinkron ke cloud.';
  }
}

/// Sinkronisasi progres GTG Hub ke Supabase.
/// Prinsip gabung: ambil nilai lebih besar (XP, skor, streak) dan gabungan
/// unit selesai, supaya progres tidak hilang saat ganti perangkat.
class CloudSync {
  static String todayKey() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  static Future<void> _setStatus(String status) async {
    user.syncStatus = status;
    await user.save();
  }

  /// Penyebab gagal sinkron yang sebenarnya, ringkas untuk ditampilkan.
  /// Dulu semua kegagalan ditelan jadi "(offline?)", sehingga error
  /// izin database (42501 permission denied) tidak pernah terlihat.
  static String describeError(Object e) {
    if (e is PostgrestException) {
      final code = (e.code == null || e.code!.isEmpty) ? '' : ' (${e.code})';
      return '${e.message}$code';
    }
    if (e is AuthException) return e.message;
    final text = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length > 140 ? '${text.substring(0, 140)}...' : text;
  }

  static Future<void> _setFailure(Object e) => _setStatus(
    'Sinkron gagal: ${describeError(e)}. '
    'Progres aman tersimpan lokal, coba lagi nanti.',
  );

  /// Tarik data cloud, gabung dengan lokal, lalu dorong hasil gabungan.
  /// Mengembalikan true bila berhasil.
  static Future<bool> syncNow() async {
    final client = supabaseClient;
    final authUser = cloudUser;
    if (client == null) {
      await _setStatus('Cloud belum terkonfigurasi di build ini.');
      return false;
    }
    if (authUser == null) {
      await _setStatus('Mode tamu: progres tersimpan di perangkat ini saja.');
      return false;
    }
    try {
      // Profil cloud -> lokal bila lokal belum lengkap.
      final profile = await client
          .from('profiles')
          .select()
          .eq('id', authUser.id)
          .maybeSingle();
      if (profile != null) {
        if (user.name.isEmpty) {
          user.name = (profile['display_name'] as String?) ?? '';
        }
        if (user.age == 0) user.age = (profile['age'] as int?) ?? 0;
        if (!user.onboarded && user.name.isNotEmpty && user.age > 0) {
          user.goal = (profile['goal'] as String?) ?? user.goal;
          user.dailyTarget =
              (profile['daily_target_minutes'] as int?) ?? user.dailyTarget;
          user.onboarded = true;
        }
      }

      // Progres unit cloud -> gabung.
      final progressRows = await client
          .from('user_progress')
          .select()
          .eq('user_id', authUser.id)
          .eq('module', 'english');
      for (final row in progressRows) {
        final unitId = row['unit_id'] as String?;
        final status = row['status'] as String?;
        final best = (row['best_score'] as int?) ?? 0;
        if (unitId != null && status == 'completed') {
          user.completedUnits.add(unitId);
        }
        if (unitId != null && best > (user.bestScores[unitId] ?? 0)) {
          user.bestScores[unitId] = best;
        }
      }

      // Aktivitas harian cloud -> total XP & streak ambil lebih besar.
      final activityRows = await client
          .from('daily_activity')
          .select()
          .eq('user_id', authUser.id);
      var cloudXp = 0;
      final activeDays = <String>{};
      for (final row in activityRows) {
        final xp = (row['xp_earned'] as int?) ?? 0;
        cloudXp += xp;
        final date = row['activity_date'] as String?;
        if (date != null && xp > 0) activeDays.add(date);
        if (date == todayKey() && xp > user.xpToday) user.xpToday = xp;
      }
      if (cloudXp > user.xp) user.xp = cloudXp;
      var cloudStreak = 0;
      var cursor = DateTime.now();
      if (!activeDays.contains(todayKey())) {
        cursor = cursor.subtract(const Duration(days: 1));
      }
      while (true) {
        final key =
            '${cursor.year}-${cursor.month.toString().padLeft(2, '0')}-${cursor.day.toString().padLeft(2, '0')}';
        if (!activeDays.contains(key)) break;
        cloudStreak++;
        cursor = cursor.subtract(const Duration(days: 1));
      }
      if (cloudStreak > user.streak) user.streak = cloudStreak;

      await user.save();
      await HafalanStore.sync();
      // Hasil dorong menentukan hasil sinkron: jangan laporkan berhasil
      // bila pushProgress gagal (status errornya sudah ditulis di sana).
      return await pushProgress();
    } catch (e) {
      await _setFailure(e);
      return false;
    }
  }

  /// Dorong profil + progres lokal ke cloud.
  static Future<bool> pushProgress() async {
    final client = supabaseClient;
    final authUser = cloudUser;
    if (client == null || authUser == null) return false;
    try {
      if (user.onboarded) {
        await client.from('profiles').upsert({
          'id': authUser.id,
          'display_name': user.name,
          'age': user.age,
          'age_group': user.ageGroup,
          'goal': user.goal,
          'daily_target_minutes': user.dailyTarget,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      for (final unitId in user.completedUnits) {
        await client.from('user_progress').upsert({
          'user_id': authUser.id,
          'module': 'english',
          'unit_id': unitId,
          'status': 'completed',
          'best_score': user.bestScores[unitId] ?? 0,
          'completed_at': DateTime.now().toUtc().toIso8601String(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'user_id,module,unit_id');
      }
      if (user.xpToday > 0) {
        await client.from('daily_activity').upsert({
          'user_id': authUser.id,
          'activity_date': todayKey(),
          'xp_earned': user.xpToday,
          'minutes_learned': user.dailyTarget,
        }, onConflict: 'user_id,activity_date');
      }
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      await _setStatus('Tersinkron ke cloud pukul $hh:$mm.');
      return true;
    } catch (e) {
      await _setFailure(e);
      return false;
    }
  }
}

final UserData user = UserData();

class RootPage extends StatefulWidget {
  const RootPage({super.key});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.wait([user.load(), ContentStore.load(), HafalanStore.load()]).then((_) async {
      if (cloudUser != null) {
        await CloudSync.syncNow();
      }
      if (mounted) setState(() => _loading = false);
      final update = await checkForUpdate();
      if (update != null && mounted) {
        await showUpdateDialog(context, update);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!user.onboarded) {
      return WelcomePage(
        onStart: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage()));
          if (mounted) setState(() {});
        },
      );
    }
    return const HomeShell();
  }
}

/// Lebar konten nyaman di desktop/tablet (mockup browser GTG Hub).
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 860});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class GtgLogo extends StatelessWidget {
  const GtgLogo({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [kGreen, kTeal]),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(Icons.hub, color: Colors.white, size: size * 0.62),
    );
  }
}

/// Landing page publik versi web/desktop (lebar >= 700).
class LandingPage extends StatelessWidget {
  const LandingPage({super.key, required this.onStart, required this.onLogin});

  final VoidCallback onStart;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1100;
    final heroText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Chip(
          avatar: const Icon(Icons.language, size: 18, color: kTeal),
          label: const Text('Modul pertama: English For GTG'),
          backgroundColor: kGreen.withValues(alpha: 0.12),
          side: BorderSide.none,
        ),
        const SizedBox(height: 20),
        const Text(
          'Belajar percakapan Bahasa Inggris, seru untuk semua umur.',
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.bold,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Pelajaran pendek 5 menit, latihan interaktif, dengar dan '
          'ucapkan langsung, hafalan yang muncul lagi sebelum kamu lupa. '
          'Materi menyesuaikan umurmu: Anak, Remaja, atau Dewasa.',
          style: TextStyle(fontSize: 18, height: 1.5),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: kGreen,
                minimumSize: const Size(200, 56),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Text('Mulai Gratis'),
            ),
            OutlinedButton(
              onPressed: onLogin,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(160, 56),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Text('Masuk'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Gratis. Tanpa kartu kredit. Progres tersimpan di cloud.'),
      ],
    );
    final heroCard = Card(
      color: kTeal,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                GtgLogo(size: 52),
                SizedBox(width: 14),
                Text(
                  'Jalur Belajar',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < 4; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: i == 0 ? kGreen : Colors.white24,
                  child: Icon(
                    i == 0 ? Icons.play_arrow : Icons.lock,
                    color: Colors.white,
                  ),
                ),
                title: Text(
                  'Unit ${i + 1}: ${ContentStore.units[i].title}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  ContentStore.units[i].subtitle,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            const SizedBox(height: 12),
            const Wrap(
              spacing: 8,
              children: [
                Chip(
                  avatar: Icon(Icons.local_fire_department, size: 18),
                  label: Text('Streak harian'),
                ),
                Chip(
                  avatar: Icon(Icons.star, size: 18),
                  label: Text('XP & lencana'),
                ),
                Chip(
                  avatar: Icon(Icons.mic, size: 18),
                  label: Text('Latihan bicara'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: desktop ? 56 : 28,
            vertical: 20,
          ),
          children: [
            Row(
              children: [
                const GtgLogo(),
                const SizedBox(width: 12),
                const Text(
                  'GTG Hub',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                TextButton(onPressed: onLogin, child: const Text('Masuk')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onStart,
                  child: const Text('Mulai Gratis'),
                ),
              ],
            ),
            const SizedBox(height: 40),
            if (desktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 6, child: heroText),
                  const SizedBox(width: 48),
                  Expanded(flex: 5, child: heroCard),
                ],
              )
            else ...[
              heroText,
              const SizedBox(height: 32),
              heroCard,
            ],
            const SizedBox(height: 56),
            const Text(
              'Kenapa belajar di GTG Hub?',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 1000 ? 4 : 2;
                final features = <(IconData, String, String)>[
                  (
                    Icons.route,
                    'Jalur visual',
                    'Tinggal lanjut node berikutnya, tidak perlu bingung memilih materi.',
                  ),
                  (
                    Icons.record_voice_over,
                    'Berani bicara',
                    'Dengar contohnya, tirukan, lalu pakai di percakapan sejak unit pertama.',
                  ),
                  (
                    Icons.psychology,
                    'Hafalan cerdas',
                    'Kalimat muncul lagi tepat sebelum kamu melupakannya.',
                  ),
                  (
                    Icons.family_restroom,
                    'Semua umur',
                    'Contoh dan gaya bahasa menyesuaikan Anak, Remaja, dan Dewasa.',
                  ),
                ];
                return GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: desktop ? 1.15 : 0.95,
                  children: [
                    for (final f in features)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(f.$1, size: 36, color: kGreen),
                              const SizedBox(height: 12),
                              Text(
                                f.$2,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(f.$3),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 48),
            const Text(
              'Tema percakapan Bagian 1 & 2',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final unit in ContentStore.units)
                  Chip(
                    avatar: Icon(unit.icon, size: 20, color: kTeal),
                    label: Text(
                      unit.title,
                      style: const TextStyle(fontSize: 16),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 48),
            Card(
              color: kGreen,
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    const Text(
                      'Siap mulai percakapan pertamamu?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: onStart,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: kTeal,
                        minimumSize: const Size(220, 56),
                        textStyle: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      child: const Text('Mulai Gratis'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'GTG Hub — belajar bahasa untuk semua umur. Modul Bahasa Jepang menyusul.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.onStart});

  final VoidCallback onStart;

  Future<void> _login(BuildContext context) async {
    final done = await Navigator.of(context)
        .push<bool>(MaterialPageRoute<bool>(builder: (_) => const AuthPage()));
    if (done == true && context.mounted) onStart();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 700) {
      return LandingPage(onStart: onStart, onLogin: () => _login(context));
    }
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [kGreen, kTeal],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.hub, size: 88, color: Colors.white),
                const SizedBox(height: 24),
                const Text(
                  'GTG Hub',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Selamat datang di GTG Hub! Modul pertama: '
                  'English For GTG, belajar percakapan Bahasa Inggris '
                  'sehari-hari yang seru dan interaktif untuk semua umur. '
                  'Modul Bahasa Jepang menyusul.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, color: Colors.white),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: onStart,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: kTeal,
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: const Text('Mulai Gratis'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _login(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('Sudah punya akun? Masuk'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _ageCtrl = TextEditingController();
  String _goal = 'Umum';
  int _dailyTarget = 10;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final age = int.tryParse(_ageCtrl.text.trim()) ?? 0;
    if (name.isEmpty) {
      setState(() => _error = 'Isi nama dulu ya.');
      return;
    }
    if (age < 5 || age > 100) {
      setState(() => _error = 'Umur harus antara 5 dan 100 tahun.');
      return;
    }
    user.name = name;
    user.age = age;
    user.goal = _goal;
    user.dailyTarget = _dailyTarget;
    user.onboarded = true;
    if (user.streak == 0) user.streak = 1;
    await user.save();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Akun GTG Hub')),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Kenalan dulu yuk!',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Umurmu menentukan materi dan gaya bahasa yang cocok '
                'untukmu: Anak, Remaja, atau Dewasa.',
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama',
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _ageCtrl,
                decoration: const InputDecoration(
                  labelText: 'Umur (tahun)',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 24),
              const Text(
                'Target belajar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final g in ['Sekolah', 'Kerja', 'Wisata', 'Umum'])
                    ChoiceChip(
                      label: Text(g),
                      selected: _goal == g,
                      onSelected: (_) => setState(() => _goal = g),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Target harian',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in [5, 10, 15, 20])
                    ChoiceChip(
                      label: Text('$t menit'),
                      selected: _dailyTarget == t,
                      onSelected: (_) => setState(() => _dailyTarget = t),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                child: const Text('Buat Akun'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UnitInfo {
  const UnitInfo(
    this.id,
    this.title,
    this.subtitle,
    this.icon, {
    this.bagian = 1,
    this.urutan = 0,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final int bagian;
  final int urutan;
}

const List<UnitInfo> kEmbeddedUnits = [
  UnitInfo(
    'unit1',
    'Sapaan & Perkenalan',
    'Halo, nama, asal',
    Icons.waving_hand,
  ),
  UnitInfo('unit2', 'Angka, Waktu, Harga', 'Jam dan belanja', Icons.schedule),
  UnitInfo(
    'unit3',
    'Keluarga & Teman',
    'Orang-orang terdekat',
    Icons.family_restroom,
  ),
  UnitInfo(
    'unit4',
    'Makanan & Minuman',
    'Pesan di warung/kafe',
    Icons.restaurant,
  ),
  UnitInfo('unit5', 'Belanja', 'Tanya harga dan ukuran', Icons.shopping_bag),
  UnitInfo(
    'unit6',
    'Arah & Transportasi',
    'Jalan dan kendaraan',
    Icons.directions,
  ),
  UnitInfo(
    'unit7',
    'Rumah & Rutinitas',
    'Di rumah dan kegiatan harian',
    Icons.home,
    bagian: 2,
    urutan: 7,
  ),
  UnitInfo(
    'unit8',
    'Cuaca & Basa-basi',
    'Obrolan ringan soal cuaca',
    Icons.wb_sunny,
    bagian: 2,
    urutan: 8,
  ),
  UnitInfo(
    'unit9',
    'Telepon & Chat',
    'Menelpon dan berkirim pesan',
    Icons.phone_in_talk,
    bagian: 2,
    urutan: 9,
  ),
  UnitInfo(
    'unit10',
    'Kesehatan',
    'Di dokter dan apotek',
    Icons.health_and_safety,
    bagian: 2,
    urutan: 10,
  ),
  UnitInfo(
    'unit11',
    'Hobi & Rencana',
    'Kesukaan dan rencana akhir pekan',
    Icons.sports_soccer,
    bagian: 2,
    urutan: 11,
  ),
  UnitInfo(
    'unit12',
    'Perasaan & Pendapat',
    'Menyampaikan rasa dan pendapat',
    Icons.mood,
    bagian: 2,
    urutan: 12,
  ),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _destinations = <(IconData, String)>[
    (Icons.home, 'Beranda'),
    (Icons.map, 'Jalur'),
    (Icons.psychology, 'Hafalan'),
    (Icons.person, 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1100;
    List<Widget> buildPages(VoidCallback? onMenu) => <Widget>[
      HomePage(onMenu: onMenu),
      UnitsPage(onMenu: onMenu),
      HafalanPage(onMenu: onMenu),
      ProfilePage(
        onMenu: onMenu,
        onReset: () async {
          await user.reset();
          await HafalanStore.resetLocal();
          if (!context.mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const RootPage()),
            (route) => false,
          );
        },
      ),
    ];
    final pages = buildPages(null);
    final content = width >= 700
        ? ContentWidth(maxWidth: 920, child: pages[_index])
        : pages[_index];
    if (width < 700) {
      return Scaffold(
        drawer: Drawer(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Row(
                  children: [
                    GtgLogo(),
                    SizedBox(width: 12),
                    Text(
                      'GTG Hub',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Halo, ${user.name} • Kelompok ${user.ageGroup}'),
                const SizedBox(height: 16),
                for (var i = 0; i < _destinations.length; i++)
                  ListTile(
                    leading: Icon(_destinations[i].$1, color: kTeal),
                    title: Text(_destinations[i].$2),
                    selected: _index == i,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onTap: () {
                      setState(() => _index = i);
                      Navigator.of(context).pop();
                    },
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(
                    Icons.local_fire_department,
                    color: kTeal,
                  ),
                  title: Text('Streak ${user.streak} hari • ${user.xp} XP'),
                ),
              ],
            ),
          ),
        ),
        body: Builder(
          builder: (innerContext) =>
              buildPages(() => Scaffold.of(innerContext).openDrawer())[_index],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            for (final d in _destinations)
              NavigationDestination(icon: Icon(d.$1), label: d.$2),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: desktop,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: desktop
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GtgLogo(),
                        SizedBox(width: 10),
                        Text(
                          'GTG Hub',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    )
                  : const GtgLogo(),
            ),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(icon: Icon(d.$1), label: Text(d.$2)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: content),
          if (desktop) ...[const VerticalDivider(width: 1), const StatsPanel()],
        ],
      ),
    );
  }
}

/// Panel statistik kanan khusus desktop (lebar >= 1100).
class StatsPanel extends StatelessWidget {
  const StatsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final done = user.completedUnits.length;
    return SizedBox(
      width: 300,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Halo, ${user.name}!',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text('Kelompok ${user.ageGroup} • Target ${user.goal}'),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Statistikmu',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.local_fire_department,
                      color: kGreen,
                    ),
                    title: const Text('Streak'),
                    trailing: Text('${user.streak} hari'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.star, color: kGreen),
                    title: const Text('Total XP'),
                    trailing: Text('${user.xp} XP'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timer, color: kGreen),
                    title: const Text('Target harian'),
                    trailing: Text('${user.dailyTarget} menit'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.check_circle, color: kGreen),
                    title: const Text('Unit selesai'),
                    trailing: Text('$done dari ${ContentStore.units.length}'),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: ContentStore.units.isEmpty ? 0 : done / ContentStore.units.length,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: Icon(
                cloudUser != null ? Icons.cloud_done : Icons.cloud_off,
                color: kTeal,
              ),
              title: Text(cloudUser != null ? 'Tersambung cloud' : 'Mode tamu'),
              subtitle: Text(user.syncStatus),
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            color: kTeal,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Tips hari ini: ucapkan kalimat kunci keras-keras '
                'tiga kali. Berani bunyi dulu, rapi kemudian.',
                style: TextStyle(color: Colors.white, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatChip extends StatelessWidget {
  const StatChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.onMenu});

  final VoidCallback? onMenu;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  Widget build(BuildContext context) {
    final nextIndex = ContentStore.units.indexWhere(
      (u) => !user.completedUnits.contains(u.id),
    );
    final allDone = nextIndex < 0;
    final nextUnit = allDone ? ContentStore.units.last : ContentStore.units[nextIndex];
    // CTA: "Mulai Belajar" hanya untuk yang belum menyelesaikan unit
    // apa pun; yang sudah punya progres langsung "Lanjutkan Unit X".
    // Progres lokal + sinkron cloud sudah selesai dimuat di RootPage
    // sebelum Beranda tampil, jadi CTA tidak salah sesaat.
    final hasProgress = user.completedUnits.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: widget.onMenu == null
            ? null
            : IconButton(
                icon: const Icon(Icons.menu),
                onPressed: widget.onMenu,
              ),
        title: const Text('GTG Hub'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Halo, ${user.name}!',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Kelompok ${user.ageGroup} • Target ${user.goal} • '
            'Modul English For GTG',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatChip(
                icon: Icons.local_fire_department,
                label: 'Streak ${user.streak} hari',
              ),
              StatChip(icon: Icons.star, label: '${user.xp} XP'),
              StatChip(
                icon: Icons.timer,
                label: 'Target ${user.dailyTarget} menit/hari',
              ),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            color: kGreen,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    allDone
                        ? 'Semua unit selesai. Kerja bagus!'
                        : hasProgress
                        ? 'Lanjutkan: Unit ${nextIndex + 1} ${nextUnit.title}'
                        : 'Mulai: Unit ${nextIndex + 1} ${nextUnit.title}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    allDone
                        ? 'Kamu sudah menamatkan '
                              '${ContentStore.units.length} unit Bagian 1 & 2. '
                              'Ulangi unit mana pun atau lanjutkan hafalan '
                              'kosakatamu.'
                        : '${nextUnit.subtitle}. Pelajaran interaktif '
                              'sekitar 5 menit.',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UnitDetailPage(unit: nextUnit),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: kTeal,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(
                      allDone
                          ? 'Ulangi Unit Terakhir'
                          : hasProgress
                          ? 'Lanjutkan Unit ${nextIndex + 1}: '
                                '${nextUnit.title}'
                          : 'Mulai Belajar',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.psychology, color: kTeal, size: 32),
              title: const Text(
                'Hafalan Kosakata',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                HafalanStore.dueToday > 0
                    ? '${HafalanStore.dueToday} kata jatuh tempo hari ini, '
                          '${HafalanStore.newCount} kata baru menunggu.'
                    : '${HafalanStore.mastered} kata dikuasai, '
                          '${HafalanStore.newCount} kata baru menunggu.',
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HafalanPage(),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Jalur Belajar',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          LearningPath(
            onReturn: () {
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }
}

class LearningPath extends StatelessWidget {
  const LearningPath({super.key, this.onReturn});

  /// Dipanggil setelah kembali dari detail/pelajaran unit, supaya
  /// Beranda/Jalur membaca ulang progres (CTA, kunci unit) terbaru.
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < ContentStore.units.length; i++) ...[
          if (i == 0 ||
              ContentStore.units[i].bagian !=
                  ContentStore.units[i - 1].bagian)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(
                  ContentStore.units[i].bagian <= 1
                      ? 'Bagian 1: Fondasi Percakapan (A1)'
                      : 'Bagian ${ContentStore.units[i].bagian}: '
                            'Hidup Sehari-hari (A1-A2)',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: kTeal,
                  ),
                ),
              ),
            ),
          _PathNode(unit: ContentStore.units[i], index: i, onReturn: onReturn),
        ],
      ],
    );
  }
}

class _PathNode extends StatelessWidget {
  const _PathNode({required this.unit, required this.index, this.onReturn});

  final UnitInfo unit;
  final int index;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final done = user.completedUnits.contains(unit.id);
    final unlocked =
        index == 0 || user.completedUnits.contains(ContentStore.units[index - 1].id);
    final active = unlocked && !done;
    final locked = !unlocked;
    final align = index.isEven ? Alignment.centerLeft : Alignment.centerRight;
    return Align(
      alignment: align,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
        child: Column(
          children: [
            Material(
              color: done
                  ? kGreen
                  : active
                  ? kTeal
                  : Colors.grey.shade300,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: locked
                    ? null
                    : () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => UnitDetailPage(unit: unit),
                          ),
                        );
                        onReturn?.call();
                      },
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: Icon(
                    done
                        ? Icons.check
                        : locked
                        ? Icons.lock
                        : unit.icon,
                    color: locked ? Colors.grey.shade600 : Colors.white,
                    size: 34,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Unit ${index + 1}: ${unit.title}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              done
                  ? 'Selesai'
                  : active
                  ? 'Sedang jalan'
                  : 'Terkunci — selesaikan unit sebelumnya',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class UnitsPage extends StatefulWidget {
  const UnitsPage({super.key, this.onMenu});

  final VoidCallback? onMenu;

  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: widget.onMenu == null
            ? null
            : IconButton(
                icon: const Icon(Icons.menu),
                onPressed: widget.onMenu,
              ),
        title: const Text('Jalur Belajar'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Selesaikan unit berurutan untuk membuka unit berikutnya.',
          ),
          const SizedBox(height: 12),
          LearningPath(
            onReturn: () {
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }
}

class UnitDetailPage extends StatelessWidget {
  const UnitDetailPage({super.key, required this.unit});

  final UnitInfo unit;

  @override
  Widget build(BuildContext context) {
    final done = user.completedUnits.contains(unit.id);
    return Scaffold(
      appBar: AppBar(title: Text(unit.title)),
      body: ContentWidth(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(unit.icon, size: 64, color: kGreen),
            const SizedBox(height: 16),
            Text(
              unit.title,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Bagian ${unit.bagian} • ${unit.subtitle}',
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Text(ContentStore.contentFor(unit.id).goal),
            const SizedBox(height: 20),
            const Text(
              'Kalimat kunci',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final sentence in ContentStore.contentFor(unit.id).sentences)
              _KeySentence(sentence.$1, sentence.$2),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(ContentStore.contentFor(unit.id).note),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LessonPage(unit: unit),
                  ),
                );
                if (context.mounted) Navigator.of(context).pop();
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: Text(done ? 'Ulangi Pelajaran' : 'Mulai Pelajaran'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeySentence extends StatelessWidget {
  const _KeySentence(this.english, this.indonesian);

  final String english;
  final String indonesian;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.chat_bubble_outline, color: kTeal),
      title: Text(english, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(indonesian),
      trailing: IconButton(
        icon: const Icon(Icons.volume_up, color: kTeal),
        onPressed: () => speakEnglish(english),
      ),
    );
  }
}

enum QuestionType { chooseMeaning, wordBank, listenChoose, completeDialog }

class Question {
  const Question({
    required this.type,
    required this.prompt,
    required this.options,
    required this.answer,
    required this.explanation,
    this.speakText,
    this.words,
  });

  final QuestionType type;
  final String prompt;
  final List<String> options;
  final String answer;
  final String explanation;
  final String? speakText;
  final List<String>? words;
}

const List<Question> kUnit1Questions = [
  Question(
    type: QuestionType.chooseMeaning,
    prompt: 'Apa arti "Good morning"?',
    options: ['Selamat pagi', 'Selamat malam', 'Sampai jumpa', 'Terima kasih'],
    answer: 'Selamat pagi',
    explanation:
        '"Good morning" dipakai menyapa dari pagi sampai '
        'menjelang siang.',
  ),
  Question(
    type: QuestionType.chooseMeaning,
    prompt: 'Apa arti "Nice to meet you"?',
    options: [
      'Senang bertemu denganmu',
      'Sampai bertemu lagi',
      'Apa kabar?',
      'Siapa namamu?',
    ],
    answer: 'Senang bertemu denganmu',
    explanation: 'Kalimat ini diucapkan setelah berkenalan dengan orang baru.',
  ),
  Question(
    type: QuestionType.wordBank,
    prompt: 'Susun kalimat: "Nama saya Diyan."',
    options: [],
    answer: 'My name is Diyan',
    explanation: 'Pola perkenalan: "My name is ..." lalu nama kamu.',
    words: ['is', 'Diyan', 'My', 'name'],
  ),
  Question(
    type: QuestionType.listenChoose,
    prompt: 'Dengarkan, lalu pilih artinya.',
    options: [
      'Apa kabar?',
      'Dari mana asalmu?',
      'Siapa namamu?',
      'Selamat pagi',
    ],
    answer: 'Apa kabar?',
    explanation: 'Yang kamu dengar: "How are you?" artinya "Apa kabar?".',
    speakText: 'How are you?',
  ),
  Question(
    type: QuestionType.completeDialog,
    prompt: 'A: Where are you from?\nB: I ___ from Bali.',
    options: ['am', 'is', 'are', 'be'],
    answer: 'am',
    explanation: 'Subjek "I" selalu berpasangan dengan "am": "I am from Bali."',
  ),
  Question(
    type: QuestionType.chooseMeaning,
    prompt:
        'Seseorang bertanya "What is your name?" '
        'Jawaban yang benar adalah...',
    options: [
      'My name is Sari.',
      'I am from Bali.',
      'I am fine, thank you.',
      'Nice to meet you.',
    ],
    answer: 'My name is Sari.',
    explanation:
        '"What is your name?" menanyakan nama, jawab dengan '
        '"My name is ..."',
  ),
  Question(
    type: QuestionType.wordBank,
    prompt: 'Susun kalimat: "Saya dari Indonesia."',
    options: [],
    answer: 'I am from Indonesia',
    explanation: 'Ingat kata "am" setelah "I": "I am from Indonesia."',
    words: ['from', 'Indonesia', 'am', 'I'],
  ),
  Question(
    type: QuestionType.listenChoose,
    prompt: 'Dengarkan, lalu pilih artinya.',
    options: [
      'Terima kasih banyak',
      'Selamat datang',
      'Sampai jumpa',
      'Mohon maaf',
    ],
    answer: 'Terima kasih banyak',
    explanation:
        'Yang kamu dengar: "Thank you very much" artinya '
        '"Terima kasih banyak".',
    speakText: 'Thank you very much',
  ),
];

class UnitContent {
  const UnitContent({
    required this.goal,
    required this.sentences,
    required this.note,
    required this.questions,
  });

  final String goal;
  final List<(String, String)> sentences;
  final String note;
  final List<Question> questions;
}

const Map<String, UnitContent> kEmbeddedContent = {
  'unit1': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: menyapa orang, memperkenalkan '
        'nama dan asal, dan menutup perkenalan dengan sopan.',
    sentences: [
      ('Good morning.', 'Selamat pagi.'),
      ('Hello, my name is Diyan.', 'Halo, nama saya Diyan.'),
      ('I am from Bali.', 'Saya dari Bali.'),
      ('Nice to meet you.', 'Senang bertemu denganmu.'),
      ('How are you?', 'Apa kabar?'),
      ('I am fine, thank you.', 'Saya baik, terima kasih.'),
    ],
    note:
        'Catatan untuk orang Indonesia: dalam Bahasa Inggris, '
        'kalimat "Saya dari Bali" wajib memakai kata kerja "am": '
        '"I am from Bali", bukan "I from Bali".',
    questions: kUnit1Questions,
  ),
  'unit2': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: menyebut angka, menanyakan jam, '
        'dan menanyakan harga dalam Bahasa Inggris.',
    sentences: [
      ('What time is it?', 'Jam berapa sekarang?'),
      ('It is seven o\'clock.', 'Sekarang jam tujuh.'),
      ('How much is it?', 'Berapa harganya?'),
      ('It is fifty thousand rupiah.', 'Harganya lima puluh ribu rupiah.'),
      ('I have two brothers.', 'Saya punya dua saudara laki-laki.'),
      ('See you at eight.', 'Sampai jumpa jam delapan.'),
    ],
    note:
        'Catatan untuk orang Indonesia: angka belasan dan puluhan '
        'sering tertukar. "Thirteen" artinya 13, "thirty" artinya 30. '
        'Dengarkan akhirannya: -teen untuk belasan, -ty untuk puluhan.',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "What time is it?"',
        options: [
          'Jam berapa sekarang?',
          'Hari apa sekarang?',
          'Berapa harganya?',
          'Di mana kamu?',
        ],
        answer: 'Jam berapa sekarang?',
        explanation: '"What time is it?" dipakai menanyakan jam saat ini.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Angka "fifteen" artinya...',
        options: ['Lima belas', 'Lima puluh', 'Lima', 'Lima ratus'],
        answer: 'Lima belas',
        explanation:
            '"Fifteen" = 15. Hati-hati, "fifty" = 50. Akhiran -teen '
            'menandakan belasan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Berapa harganya?"',
        options: [],
        answer: 'How much is it',
        explanation: 'Pola menanyakan harga: "How much is it?"',
        words: ['is', 'much', 'it', 'How'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Sekarang jam tujuh.',
          'Sekarang jam sebelas.',
          'Saya berumur tujuh tahun.',
          'Harganya tujuh ribu.',
        ],
        answer: 'Sekarang jam tujuh.',
        explanation:
            'Yang kamu dengar: "It is seven o\'clock" artinya '
            '"Sekarang jam tujuh."',
        speakText: 'It is seven o\'clock.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt:
            'A: How much is this bag?\nB: It ___ one hundred thousand rupiah.',
        options: ['is', 'am', 'are', 'be'],
        answer: 'is',
        explanation:
            'Subjek "it" berpasangan dengan "is": "It is one hundred '
            'thousand rupiah."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Seseorang berkata "See you at eight." Artinya...',
        options: [
          'Sampai jumpa jam delapan.',
          'Saya melihat delapan orang.',
          'Sampai jumpa delapan hari lagi.',
          'Jam delapan saya tidur.',
        ],
        answer: 'Sampai jumpa jam delapan.',
        explanation: 'Kata "at" dipakai sebelum jam: "at eight" = jam delapan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Saya punya tiga buku."',
        options: [],
        answer: 'I have three books',
        explanation:
            'Pola kepemilikan: "I have ..." lalu jumlah dan benda. '
            'Benda lebih dari satu ditambah -s: "books".',
        words: ['books', 'three', 'have', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Harganya lima puluh ribu rupiah.',
          'Harganya lima belas ribu rupiah.',
          'Saya punya lima puluh ribu rupiah.',
          'Berapa harganya?',
        ],
        answer: 'Harganya lima puluh ribu rupiah.',
        explanation:
            'Yang kamu dengar: "It is fifty thousand rupiah" artinya '
            '"Harganya lima puluh ribu rupiah."',
        speakText: 'It is fifty thousand rupiah.',
      ),
    ],
  ),
  'unit3': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: memperkenalkan keluarga dan teman, '
        'menyebut hubungan keluarga, dan bertanya tentang keluarga orang lain.',
    sentences: [
      ('This is my mother.', 'Ini ibu saya.'),
      ('My father is a teacher.', 'Ayah saya seorang guru.'),
      ('I have one sister.', 'Saya punya satu saudara perempuan.'),
      ('She is my friend.', 'Dia (perempuan) teman saya.'),
      ('Do you have any brothers?', 'Apakah kamu punya saudara laki-laki?'),
      ('We live in Denpasar.', 'Kami tinggal di Denpasar.'),
    ],
    note:
        'Catatan untuk orang Indonesia: Bahasa Inggris membedakan '
        '"he" (dia laki-laki) dan "she" (dia perempuan), sedangkan '
        '"dia" dalam Bahasa Indonesia netral. Perhatikan siapa yang dibicarakan.',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "This is my mother"?',
        options: [
          'Ini ibu saya.',
          'Ini ibu kamu.',
          'Ibu saya di rumah.',
          'Saya seorang ibu.',
        ],
        answer: 'Ini ibu saya.',
        explanation: '"My" artinya "saya/punya saya": "my mother" = ibu saya.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "sister" artinya...',
        options: [
          'Saudara perempuan',
          'Saudara laki-laki',
          'Teman perempuan',
          'Anak perempuan',
        ],
        answer: 'Saudara perempuan',
        explanation:
            '"Sister" = saudara perempuan, "brother" = saudara laki-laki.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Ayah saya seorang guru."',
        options: [],
        answer: 'My father is a teacher',
        explanation:
            'Pola: "My father is a ..." Kata "a" dipakai sebelum '
            'pekerjaan tunggal.',
        words: ['teacher', 'a', 'is', 'father', 'My'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Dia teman saya.',
          'Dia kakak saya.',
          'Saya teman dia.',
          'Teman saya di sini.',
        ],
        answer: 'Dia teman saya.',
        explanation:
            'Yang kamu dengar: "She is my friend" artinya '
            '"Dia (perempuan) teman saya."',
        speakText: 'She is my friend.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: Do you have any brothers?\nB: Yes, I ___ one brother.',
        options: ['have', 'has', 'am', 'is'],
        answer: 'have',
        explanation: 'Subjek "I" memakai "have": "I have one brother."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "We live in Denpasar" artinya...',
        options: [
          'Kami tinggal di Denpasar.',
          'Kami pergi ke Denpasar.',
          'Kami dari Denpasar.',
          'Rumah kami besar.',
        ],
        answer: 'Kami tinggal di Denpasar.',
        explanation: '"Live" artinya tinggal, "we" artinya kami/kita.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Ini teman saya."',
        options: [],
        answer: 'This is my friend',
        explanation: 'Pola memperkenalkan orang: "This is my ..."',
        words: ['friend', 'my', 'is', 'This'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Saya punya satu saudara perempuan.',
          'Saya punya satu saudara laki-laki.',
          'Saudara perempuan saya satu tahun.',
          'Apakah kamu punya saudara?',
        ],
        answer: 'Saya punya satu saudara perempuan.',
        explanation:
            'Yang kamu dengar: "I have one sister" artinya '
            '"Saya punya satu saudara perempuan."',
        speakText: 'I have one sister.',
      ),
    ],
  ),
  'unit4': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: memesan makanan dan minuman di '
        'warung atau kafe, menyebut rasa, dan meminta bon.',
    sentences: [
      ('I would like fried rice, please.', 'Saya mau nasi goreng, tolong.'),
      ('Can I have some water?', 'Boleh minta air?'),
      ('It is delicious.', 'Ini enak.'),
      ('I like spicy food.', 'Saya suka makanan pedas.'),
      ('No sugar, please.', 'Tanpa gula, tolong.'),
      ('The bill, please.', 'Minta bonnya, tolong.'),
    ],
    note:
        'Catatan untuk orang Indonesia: "I want" terdengar kasar saat '
        'memesan. Pakai "I would like ..." atau "Can I have ...?" '
        'agar sopan, dan tambahkan "please".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "I would like fried rice, please"?',
        options: [
          'Saya mau nasi goreng, tolong.',
          'Saya suka nasi goreng.',
          'Nasi gorengnya enak.',
          'Di mana nasi gorengnya?',
        ],
        answer: 'Saya mau nasi goreng, tolong.',
        explanation: '"I would like ..." adalah cara sopan memesan makanan.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "delicious" artinya...',
        options: ['Enak/lezat', 'Pedas', 'Mahal', 'Panas'],
        answer: 'Enak/lezat',
        explanation: '"It is delicious" artinya "Ini enak."',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Boleh minta air?"',
        options: [],
        answer: 'Can I have some water',
        explanation: 'Pola meminta dengan sopan: "Can I have some ...?"',
        words: ['water', 'some', 'have', 'I', 'Can'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Tanpa gula, tolong.',
          'Dengan gula, tolong.',
          'Gulanya habis.',
          'Tehnya manis.',
        ],
        answer: 'Tanpa gula, tolong.',
        explanation:
            'Yang kamu dengar: "No sugar, please" artinya '
            '"Tanpa gula, tolong."',
        speakText: 'No sugar, please.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt:
            'A: What would you like to drink?\nB: I ___ like iced tea, please.',
        options: ['would', 'am', 'is', 'do'],
        answer: 'would',
        explanation: 'Pola memesan: "I would like ..." selalu memakai "would".',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "I like spicy food" artinya...',
        options: [
          'Saya suka makanan pedas.',
          'Makanannya pedas sekali.',
          'Saya mau makanan pedas.',
          'Makanan ini tidak pedas.',
        ],
        answer: 'Saya suka makanan pedas.',
        explanation: '"Like" artinya suka, "spicy" artinya pedas.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Minta bonnya, tolong."',
        options: [],
        answer: 'The bill please',
        explanation: 'Di restoran, "The bill, please" dipakai meminta bon.',
        words: ['please', 'bill', 'The'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Ini enak.', 'Ini pedas.', 'Ini mahal.', 'Saya lapar.'],
        answer: 'Ini enak.',
        explanation: 'Yang kamu dengar: "It is delicious" artinya "Ini enak."',
        speakText: 'It is delicious.',
      ),
    ],
  ),
  'unit5': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: bertanya harga dan ukuran, '
        'mencoba pakaian, dan menawar dengan sopan saat belanja.',
    sentences: [
      ('How much is this shirt?', 'Berapa harga kemeja ini?'),
      ('Do you have a smaller size?', 'Ada ukuran yang lebih kecil?'),
      ('Can I try it on?', 'Boleh saya coba?'),
      ('It is too expensive.', 'Ini terlalu mahal.'),
      ('I will take it.', 'Saya ambil ini.'),
      ('Thank you, that is all.', 'Terima kasih, itu saja.'),
    ],
    note:
        'Catatan untuk orang Indonesia: "cheap" artinya murah, tetapi '
        'untuk barang bisa terdengar "murahan". Lebih aman bilang '
        '"It is a good price" untuk harga yang bagus.',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "How much is this shirt?"',
        options: [
          'Berapa harga kemeja ini?',
          'Kemeja ini ukuran apa?',
          'Di mana kemejanya?',
          'Kemeja ini bagus?',
        ],
        answer: 'Berapa harga kemeja ini?',
        explanation: '"How much is ...?" menanyakan harga suatu barang.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "expensive" artinya...',
        options: ['Mahal', 'Murah', 'Besar', 'Baru'],
        answer: 'Mahal',
        explanation: '"Expensive" = mahal, lawannya "cheap" = murah.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Boleh saya coba?"',
        options: [],
        answer: 'Can I try it on',
        explanation:
            'Untuk mencoba pakaian dipakai frasa "try it on": '
            '"Can I try it on?"',
        words: ['on', 'it', 'try', 'I', 'Can'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Ini terlalu mahal.',
          'Ini sangat murah.',
          'Ini terlalu besar.',
          'Saya mau yang ini.',
        ],
        answer: 'Ini terlalu mahal.',
        explanation:
            'Yang kamu dengar: "It is too expensive" artinya '
            '"Ini terlalu mahal."',
        speakText: 'It is too expensive.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: Do you have a smaller size?\nB: Yes, we ___ one here.',
        options: ['have', 'has', 'am', 'is'],
        answer: 'have',
        explanation: 'Subjek "we" memakai "have": "We have one here."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "I will take it" saat belanja artinya...',
        options: [
          'Saya ambil ini. (jadi beli)',
          'Saya bawa pulang gratis.',
          'Saya lihat-lihat dulu.',
          'Saya kembalikan ini.',
        ],
        answer: 'Saya ambil ini. (jadi beli)',
        explanation: '"I will take it" artinya kamu jadi membeli barang itu.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Ada ukuran yang lebih kecil?"',
        options: [],
        answer: 'Do you have a smaller size',
        explanation:
            'Pola bertanya ketersediaan: "Do you have a ...?" '
            '"Smaller" artinya lebih kecil.',
        words: ['size', 'smaller', 'a', 'have', 'you', 'Do'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Terima kasih, itu saja.',
          'Terima kasih banyak.',
          'Sama-sama.',
          'Saya mau lagi.',
        ],
        answer: 'Terima kasih, itu saja.',
        explanation:
            'Yang kamu dengar: "Thank you, that is all" artinya '
            '"Terima kasih, itu saja."',
        speakText: 'Thank you, that is all.',
      ),
    ],
  ),
  'unit6': UnitContent(
    goal:
        'Setelah unit ini kamu bisa: menanyakan arah, memahami petunjuk '
        'jalan sederhana, dan memakai transportasi umum.',
    sentences: [
      ('Excuse me, where is the bus stop?', 'Permisi, di mana halte bus?'),
      ('Go straight, then turn left.', 'Jalan lurus, lalu belok kiri.'),
      ('It is near the market.', 'Itu dekat pasar.'),
      ('How do I get to the airport?', 'Bagaimana cara ke bandara?'),
      ('The bus is coming.', 'Busnya datang.'),
      ('Please stop here.', 'Tolong berhenti di sini.'),
    ],
    note:
        'Catatan untuk orang Indonesia: "left" artinya kiri dan '
        '"right" artinya kanan, tetapi "right" juga berarti "benar". '
        'Saat memberi arah, pastikan tidak tertukar.',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "Where is the bus stop?"',
        options: [
          'Di mana halte bus?',
          'Kapan busnya datang?',
          'Bus ini ke mana?',
          'Berapa ongkos bus?',
        ],
        answer: 'Di mana halte bus?',
        explanation: '"Where is ...?" menanyakan letak suatu tempat.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Frasa "turn left" artinya...',
        options: ['Belok kiri', 'Belok kanan', 'Jalan lurus', 'Putar balik'],
        answer: 'Belok kiri',
        explanation: '"Left" = kiri, "right" = kanan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Tolong berhenti di sini."',
        options: [],
        answer: 'Please stop here',
        explanation: 'Kalimat perintah sopan diawali "Please ...".',
        words: ['here', 'stop', 'Please'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Jalan lurus, lalu belok kiri.',
          'Belok kiri, lalu jalan lurus.',
          'Jalan lurus, lalu belok kanan.',
          'Berhenti di sini.',
        ],
        answer: 'Jalan lurus, lalu belok kiri.',
        explanation:
            'Yang kamu dengar: "Go straight, then turn left" artinya '
            '"Jalan lurus, lalu belok kiri."',
        speakText: 'Go straight, then turn left.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: Where is the market?\nB: It ___ near the bus stop.',
        options: ['is', 'am', 'are', 'be'],
        answer: 'is',
        explanation: 'Subjek "it" memakai "is": "It is near the bus stop."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "How do I get to the airport?" artinya...',
        options: [
          'Bagaimana cara ke bandara?',
          'Di mana bandaranya?',
          'Kapan pesawatnya berangkat?',
          'Berapa jauh bandaranya?',
        ],
        answer: 'Bagaimana cara ke bandara?',
        explanation:
            '"How do I get to ...?" menanyakan cara menuju suatu tempat.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Itu dekat pasar."',
        options: [],
        answer: 'It is near the market',
        explanation: 'Pola letak: "It is near the ..." artinya dekat dengan.',
        words: ['market', 'the', 'near', 'is', 'It'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: [
          'Busnya datang.',
          'Busnya pergi.',
          'Saya naik bus.',
          'Halte busnya jauh.',
        ],
        answer: 'Busnya datang.',
        explanation:
            'Yang kamu dengar: "The bus is coming" artinya '
            '"Busnya datang."',
        speakText: 'The bus is coming.',
      ),
    ],
  ),
  'unit7': UnitContent(
    goal: 'Setelah unit ini kamu bisa: menceritakan rutinitas harian, menyebut ruangan di rumah, dan meminta tolong di rumah.',
    sentences: [
      ('I wake up at six every day.', 'Saya bangun jam enam setiap hari.'),
      ('I take a shower in the morning.', 'Saya mandi di pagi hari.'),
      ('My house is small but clean.', 'Rumah saya kecil tapi bersih.'),
      ('The kitchen is next to the living room.', 'Dapurnya di sebelah ruang tamu.'),
      ('I cook rice every evening.', 'Saya memasak nasi setiap sore.'),
      ('Please turn off the light.', 'Tolong matikan lampunya.'),
    ],
    note: 'Catatan untuk orang Indonesia: rutinitas memakai present simple. Untuk "he/she" kata kerjanya ditambah -s: "She wakes up at six", bukan "She wake up". Mandi = "take a shower".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "I wake up at six every day"?',
        options: ['Saya bangun jam enam setiap hari.', 'Saya tidur jam enam.', 'Saya bangun jam enam besok.', 'Saya bekerja jam enam.'],
        answer: 'Saya bangun jam enam setiap hari.',
        explanation: '"Wake up" artinya bangun tidur, "every day" artinya setiap hari.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "kitchen" artinya...',
        options: ['Dapur', 'Kamar tidur', 'Ruang tamu', 'Kamar mandi'],
        answer: 'Dapur',
        explanation: '"Kitchen" = dapur, "bedroom" = kamar tidur, "bathroom" = kamar mandi.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Saya mandi di pagi hari."',
        options: [],
        answer: 'I take a shower in the morning',
        explanation: 'Mandi = "take a shower". Pola: "I take a shower in the morning."',
        words: ['morning', 'the', 'in', 'shower', 'a', 'take', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Rumah saya kecil tapi bersih.', 'Rumah saya besar dan bersih.', 'Kamar saya kecil tapi kotor.', 'Rumah dia kecil tapi bersih.'],
        answer: 'Rumah saya kecil tapi bersih.',
        explanation: 'Yang kamu dengar: "My house is small but clean" artinya "Rumah saya kecil tapi bersih."',
        speakText: 'My house is small but clean.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: What time do you wake up?\nB: I ___ up at six.',
        options: ['wake', 'wakes', 'waking', 'woke'],
        answer: 'wake',
        explanation: 'Subjek "I" memakai kata kerja dasar: "I wake up at six."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "Please turn off the light" artinya...',
        options: ['Tolong matikan lampunya.', 'Tolong nyalakan lampunya.', 'Tolong buka jendelanya.', 'Tolong tutup pintunya.'],
        answer: 'Tolong matikan lampunya.',
        explanation: '"Turn off" = mematikan, lawannya "turn on" = menyalakan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Dapurnya di sebelah ruang tamu."',
        options: [],
        answer: 'The kitchen is next to the living room',
        explanation: '"Next to" artinya di sebelah: "The kitchen is next to the living room."',
        words: ['room', 'living', 'the', 'to', 'next', 'is', 'kitchen', 'The'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Saya memasak nasi setiap sore.', 'Saya makan nasi setiap sore.', 'Saya memasak nasi besok.', 'Ibu memasak nasi setiap sore.'],
        answer: 'Saya memasak nasi setiap sore.',
        explanation: 'Yang kamu dengar: "I cook rice every evening" artinya "Saya memasak nasi setiap sore."',
        speakText: 'I cook rice every evening.',
      ),
    ],
  ),
  'unit8': UnitContent(
    goal: 'Setelah unit ini kamu bisa: membicarakan cuaca, memberi saran sederhana, dan basa-basi tentang akhir pekan.',
    sentences: [
      ('It is sunny today.', 'Hari ini cerah.'),
      ('It is raining now.', 'Sekarang sedang hujan.'),
      ('The weather is hot in Bali.', 'Cuacanya panas di Bali.'),
      ('Take an umbrella, just in case.', 'Bawa payung, untuk berjaga-jaga.'),
      ('How was your weekend?', 'Bagaimana akhir pekanmu?'),
      ('See you tomorrow.', 'Sampai jumpa besok.'),
    ],
    note: 'Catatan untuk orang Indonesia: cuaca yang sedang terjadi memakai "It is raining", bukan "It is rain". "Rain" di situ kata kerja, jadi perlu bentuk -ing setelah "is".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "It is sunny today"?',
        options: ['Hari ini cerah.', 'Hari ini hujan.', 'Hari ini dingin.', 'Besok cerah.'],
        answer: 'Hari ini cerah.',
        explanation: '"Sunny" artinya cerah/bermatahari, "today" artinya hari ini.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "umbrella" artinya...',
        options: ['Payung', 'Topi', 'Jaket', 'Tas'],
        answer: 'Payung',
        explanation: '"Umbrella" = payung. "Take an umbrella" = bawa payung.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Sekarang sedang hujan."',
        options: [],
        answer: 'It is raining now',
        explanation: 'Cuaca sedang terjadi: "It is raining now."',
        words: ['now', 'raining', 'is', 'It'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Bawa payung, untuk berjaga-jaga.', 'Bawa jaket, untuk berjaga-jaga.', 'Payungnya tertinggal.', 'Hujannya sudah berhenti.'],
        answer: 'Bawa payung, untuk berjaga-jaga.',
        explanation: 'Yang kamu dengar: "Take an umbrella, just in case" artinya "Bawa payung, untuk berjaga-jaga."',
        speakText: 'Take an umbrella, just in case.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: How ___ the weather today?\nB: It is hot.',
        options: ['is', 'are', 'am', 'be'],
        answer: 'is',
        explanation: 'Subjek "the weather" tunggal, memakai "is": "How is the weather today?"',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "How was your weekend?" artinya...',
        options: ['Bagaimana akhir pekanmu?', 'Ke mana akhir pekan ini?', 'Kapan akhir pekannya?', 'Akhir pekanmu menyenangkan?'],
        answer: 'Bagaimana akhir pekanmu?',
        explanation: '"Was" dipakai untuk waktu lampau: akhir pekan yang sudah lewat.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Cuacanya panas di Bali."',
        options: [],
        answer: 'The weather is hot in Bali',
        explanation: 'Pola: "The weather is ..." lalu kata sifat cuaca.',
        words: ['Bali', 'in', 'hot', 'is', 'weather', 'The'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Sampai jumpa besok.', 'Sampai jumpa nanti malam.', 'Sampai jumpa minggu depan.', 'Selamat pagi.'],
        answer: 'Sampai jumpa besok.',
        explanation: 'Yang kamu dengar: "See you tomorrow" artinya "Sampai jumpa besok."',
        speakText: 'See you tomorrow.',
      ),
    ],
  ),
  'unit9': UnitContent(
    goal: 'Setelah unit ini kamu bisa: menelpon dan berkirim pesan, meminta lawan bicara pelan-pelan, dan menanyakan nomor telepon.',
    sentences: [
      ('Can I call you later?', 'Bolehkah saya menelponmu nanti?'),
      ('I will send you a message.', 'Saya akan mengirimimu pesan.'),
      ('Sorry, I cannot hear you.', 'Maaf, saya tidak bisa mendengarmu.'),
      ('Please speak slowly.', 'Tolong bicara pelan-pelan.'),
      ('What is your phone number?', 'Apa nomor teleponmu?'),
      ('I am busy right now.', 'Saya sedang sibuk sekarang.'),
    ],
    note: 'Catatan untuk orang Indonesia: "call" langsung diikuti orang tanpa "to": "I will call you", bukan "I will call to you". Untuk pesan chat pakai "send a message".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "Can I call you later?"',
        options: ['Bolehkah saya menelponmu nanti?', 'Bolehkah saya datang nanti?', 'Kamu menelpon saya nanti?', 'Nomor teleponmu berapa?'],
        answer: 'Bolehkah saya menelponmu nanti?',
        explanation: '"Call" = menelpon, "later" = nanti.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "message" artinya...',
        options: ['Pesan', 'Telepon', 'Nomor', 'Sinyal'],
        answer: 'Pesan',
        explanation: '"Message" = pesan. "Send a message" = mengirim pesan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Saya akan mengirimimu pesan."',
        options: [],
        answer: 'I will send you a message',
        explanation: '"Will" menandakan akan: "I will send you a message."',
        words: ['message', 'a', 'you', 'send', 'will', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Maaf, saya tidak bisa mendengarmu.', 'Maaf, saya sedang sibuk.', 'Maaf, nomornya salah.', 'Tolong bicara lebih keras.'],
        answer: 'Maaf, saya tidak bisa mendengarmu.',
        explanation: 'Yang kamu dengar: "Sorry, I cannot hear you" artinya "Maaf, saya tidak bisa mendengarmu."',
        speakText: 'Sorry, I cannot hear you.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: Can you hear me?\nB: No, I ___ hear you.',
        options: ['cannot', 'can', 'am', 'is'],
        answer: 'cannot',
        explanation: '"Cannot" artinya tidak bisa: "I cannot hear you."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "Please speak slowly" artinya...',
        options: ['Tolong bicara pelan-pelan.', 'Tolong bicara lebih keras.', 'Tolong ulangi lagi.', 'Tolong tunggu sebentar.'],
        answer: 'Tolong bicara pelan-pelan.',
        explanation: '"Slowly" artinya pelan-pelan, berguna saat belajar mendengar.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Apa nomor teleponmu?"',
        options: [],
        answer: 'What is your phone number',
        explanation: 'Pola bertanya: "What is your ...?" lalu benda yang ditanyakan.',
        words: ['number', 'phone', 'your', 'is', 'What'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Saya sedang sibuk sekarang.', 'Saya bebas sekarang.', 'Saya menelpon sekarang.', 'Saya menunggu sekarang.'],
        answer: 'Saya sedang sibuk sekarang.',
        explanation: 'Yang kamu dengar: "I am busy right now" artinya "Saya sedang sibuk sekarang."',
        speakText: 'I am busy right now.',
      ),
    ],
  ),
  'unit10': UnitContent(
    goal: 'Setelah unit ini kamu bisa: menyampaikan keluhan sakit, pergi ke dokter, dan memahami aturan minum obat sederhana.',
    sentences: [
      ('I feel sick today.', 'Saya merasa sakit hari ini.'),
      ('I have a headache.', 'Saya sakit kepala.'),
      ('I need to see a doctor.', 'Saya perlu ke dokter.'),
      ('Take this medicine twice a day.', 'Minum obat ini dua kali sehari.'),
      ('Drink a lot of water.', 'Minum banyak air.'),
      ('I hope you feel better soon.', 'Semoga kamu cepat sembuh.'),
    ],
    note: 'Catatan untuk orang Indonesia: sakit kepala = "I have a headache" (pakai "a"), bukan "my head is sick". Obat dalam Bahasa Inggris "diambil", bukan "diminum": "take medicine".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "I have a headache"?',
        options: ['Saya sakit kepala.', 'Saya sakit perut.', 'Kepala saya besar.', 'Saya pusing karena lapar.'],
        answer: 'Saya sakit kepala.',
        explanation: '"Headache" = sakit kepala. Polanya "I have a ..." untuk keluhan.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "doctor" artinya...',
        options: ['Dokter', 'Perawat', 'Apotek', 'Obat'],
        answer: 'Dokter',
        explanation: '"Doctor" = dokter, "medicine" = obat, "pharmacy" = apotek.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Saya perlu ke dokter."',
        options: [],
        answer: 'I need to see a doctor',
        explanation: '"Need to" artinya perlu: "I need to see a doctor."',
        words: ['doctor', 'a', 'see', 'to', 'need', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Minum obat ini dua kali sehari.', 'Minum obat ini sekali sehari.', 'Beli obat ini dua kali.', 'Obat ini untuk dua hari.'],
        answer: 'Minum obat ini dua kali sehari.',
        explanation: 'Yang kamu dengar: "Take this medicine twice a day" artinya "Minum obat ini dua kali sehari."',
        speakText: 'Take this medicine twice a day.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: How do you feel?\nB: I ___ sick today.',
        options: ['feel', 'feels', 'feeling', 'felt'],
        answer: 'feel',
        explanation: 'Subjek "I" memakai "feel": "I feel sick today."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "I hope you feel better soon" artinya...',
        options: ['Semoga kamu cepat sembuh.', 'Semoga kamu senang.', 'Saya harap bertemu lagi.', 'Kamu terlihat lebih baik.'],
        answer: 'Semoga kamu cepat sembuh.',
        explanation: 'Ucapan untuk orang sakit: "I hope you feel better soon."',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Minum banyak air."',
        options: [],
        answer: 'Drink a lot of water',
        explanation: '"A lot of" artinya banyak: "Drink a lot of water."',
        words: ['water', 'of', 'lot', 'a', 'Drink'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Kamu sebaiknya istirahat di rumah.', 'Kamu sebaiknya bekerja di rumah.', 'Kamu harus pergi ke rumah sakit.', 'Istirahatnya di rumah saya.'],
        answer: 'Kamu sebaiknya istirahat di rumah.',
        explanation: 'Yang kamu dengar: "You should rest at home" artinya "Kamu sebaiknya istirahat di rumah."',
        speakText: 'You should rest at home.',
      ),
    ],
  ),
  'unit11': UnitContent(
    goal: 'Setelah unit ini kamu bisa: menceritakan hobi, bertanya kegiatan waktu luang, dan membuat rencana bersama teman.',
    sentences: [
      ('I like playing football.', 'Saya suka bermain sepak bola.'),
      ('My hobby is reading books.', 'Hobi saya membaca buku.'),
      ('What do you do in your free time?', 'Apa yang kamu lakukan di waktu luangmu?'),
      ('We are going to the beach tomorrow.', 'Kami akan pergi ke pantai besok.'),
      ('Would you like to join us?', 'Mau ikut dengan kami?'),
      ('Let us meet at seven.', 'Ayo bertemu jam tujuh.'),
    ],
    note: 'Catatan untuk orang Indonesia: setelah "like" kata kerja memakai bentuk -ing: "I like playing football", bukan "I like play football". Rencana dekat memakai "going to".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "My hobby is reading books"?',
        options: ['Hobi saya membaca buku.', 'Saya punya banyak buku.', 'Buku ini hobi saya.', 'Saya membaca buku besok.'],
        answer: 'Hobi saya membaca buku.',
        explanation: '"Hobby" = hobi, "reading books" = membaca buku.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "beach" artinya...',
        options: ['Pantai', 'Gunung', 'Sungai', 'Danau'],
        answer: 'Pantai',
        explanation: '"Beach" = pantai, tempat favorit akhir pekan di Bali.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Saya suka bermain sepak bola."',
        options: [],
        answer: 'I like playing football',
        explanation: 'Setelah "like" pakai -ing: "I like playing football."',
        words: ['football', 'playing', 'like', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Kami akan pergi ke pantai besok.', 'Kami pergi ke pantai kemarin.', 'Kami akan pergi ke gunung besok.', 'Pantai itu jauh dari sini.'],
        answer: 'Kami akan pergi ke pantai besok.',
        explanation: 'Yang kamu dengar: "We are going to the beach tomorrow" artinya "Kami akan pergi ke pantai besok."',
        speakText: 'We are going to the beach tomorrow.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: What do you do in your free time?\nB: I ___ playing guitar.',
        options: ['like', 'likes', 'liking', 'liked'],
        answer: 'like',
        explanation: 'Subjek "I" memakai "like": "I like playing guitar."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "Would you like to join us?" artinya...',
        options: ['Mau ikut dengan kami?', 'Kamu mau pergi sendiri?', 'Boleh saya ikut?', 'Kami menunggu kamu.'],
        answer: 'Mau ikut dengan kami?',
        explanation: '"Would you like to ...?" adalah ajakan yang sopan.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Ayo bertemu jam tujuh."',
        options: [],
        answer: 'Let us meet at seven',
        explanation: '"Let us ..." artinya ayo: "Let us meet at seven."',
        words: ['seven', 'at', 'meet', 'us', 'Let'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Apa yang kamu lakukan di waktu luangmu?', 'Apa hobimu di sekolah?', 'Kapan waktu luangmu?', 'Kamu suka waktu luang?'],
        answer: 'Apa yang kamu lakukan di waktu luangmu?',
        explanation: 'Yang kamu dengar: "What do you do in your free time?" artinya "Apa yang kamu lakukan di waktu luangmu?"',
        speakText: 'What do you do in your free time?',
      ),
    ],
  ),
  'unit12': UnitContent(
    goal: 'Setelah unit ini kamu bisa: menyampaikan perasaan, memberi pendapat sederhana, dan menyatakan setuju atau tidak setuju.',
    sentences: [
      ('I am happy today.', 'Saya senang hari ini.'),
      ('I am a little tired.', 'Saya sedikit lelah.'),
      ('I think Bali is beautiful.', 'Menurut saya Bali itu indah.'),
      ('In my opinion, learning English is fun.', 'Menurut pendapat saya, belajar Bahasa Inggris itu menyenangkan.'),
      ('I agree with you.', 'Saya setuju denganmu.'),
      ('That is a good idea.', 'Itu ide yang bagus.'),
    ],
    note: 'Catatan untuk orang Indonesia: perasaan memakai "am/is/are" + kata sifat: "I am tired", bukan "I tired" dan bukan "I am feel tired". Pendapat diawali "I think ..." atau "In my opinion, ...".',
    questions: [
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Apa arti "I am a little tired"?',
        options: ['Saya sedikit lelah.', 'Saya sangat lelah.', 'Saya sedikit lapar.', 'Dia sedikit lelah.'],
        answer: 'Saya sedikit lelah.',
        explanation: '"Tired" = lelah, "a little" = sedikit.',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kata "opinion" artinya...',
        options: ['Pendapat', 'Perasaan', 'Ide', 'Alasan'],
        answer: 'Pendapat',
        explanation: '"In my opinion" artinya "menurut pendapat saya".',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Menurut saya Bali itu indah."',
        options: [],
        answer: 'I think Bali is beautiful',
        explanation: 'Pendapat sederhana diawali "I think ...": "I think Bali is beautiful."',
        words: ['beautiful', 'is', 'Bali', 'think', 'I'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Saya setuju denganmu.', 'Saya tidak setuju denganmu.', 'Saya pergi denganmu.', 'Saya menunggu kamu.'],
        answer: 'Saya setuju denganmu.',
        explanation: 'Yang kamu dengar: "I agree with you" artinya "Saya setuju denganmu."',
        speakText: 'I agree with you.',
      ),
      Question(
        type: QuestionType.completeDialog,
        prompt: 'A: Are you happy?\nB: Yes, I ___ very happy.',
        options: ['am', 'is', 'are', 'be'],
        answer: 'am',
        explanation: 'Subjek "I" selalu berpasangan dengan "am": "I am very happy."',
      ),
      Question(
        type: QuestionType.chooseMeaning,
        prompt: 'Kalimat "That is a good idea" artinya...',
        options: ['Itu ide yang bagus.', 'Itu ide yang buruk.', 'Idenya sudah bagus.', 'Saya punya ide.'],
        answer: 'Itu ide yang bagus.',
        explanation: '"Good idea" = ide bagus, ucapan menyetujui usulan teman.',
      ),
      Question(
        type: QuestionType.wordBank,
        prompt: 'Susun kalimat: "Belajar Bahasa Inggris itu menyenangkan."',
        options: [],
        answer: 'Learning English is fun',
        explanation: 'Kegiatan sebagai subjek memakai -ing: "Learning English is fun."',
        words: ['fun', 'is', 'English', 'Learning'],
      ),
      Question(
        type: QuestionType.listenChoose,
        prompt: 'Dengarkan, lalu pilih artinya.',
        options: ['Saya senang hari ini.', 'Saya sedih hari ini.', 'Dia senang hari ini.', 'Saya senang besok.'],
        answer: 'Saya senang hari ini.',
        explanation: 'Yang kamu dengar: "I am happy today" artinya "Saya senang hari ini."',
        speakText: 'I am happy today.',
      ),
    ],
  ),
};


/// Materi hibrida: unduh dari Supabase saat online, simpan cache lokal,
/// pakai cache itu; bila offline/gagal/kosong pakai materi tertanam.
/// Materi baru di tabel content_units/content_questions muncul tanpa
/// update APK. Skema+seed: supabase/content-schema.sql, content-seed.sql.
class ContentStore {
  static List<UnitInfo> units = kEmbeddedUnits;
  static Map<String, UnitContent> _content = kEmbeddedContent;
  static String sourceLabel = 'Lokal bawaan';
  static int contentVersion = 1;

  static UnitContent contentFor(String unitId) =>
      _content[unitId] ?? kEmbeddedContent[unitId]!;

  static IconData _icon(String? name) => switch (name) {
    'waving_hand' => Icons.waving_hand,
    'schedule' => Icons.schedule,
    'family_restroom' => Icons.family_restroom,
    'restaurant' => Icons.restaurant,
    'shopping_bag' => Icons.shopping_bag,
    'directions' => Icons.directions,
    'home' => Icons.home,
    'wb_sunny' => Icons.wb_sunny,
    'phone_in_talk' => Icons.phone_in_talk,
    'health_and_safety' => Icons.health_and_safety,
    'sports_soccer' => Icons.sports_soccer,
    'mood' => Icons.mood,
    _ => Icons.school,
  };

  static QuestionType _type(String? name) => switch (name) {
    'wordBank' => QuestionType.wordBank,
    'listenChoose' => QuestionType.listenChoose,
    'completeDialog' => QuestionType.completeDialog,
    _ => QuestionType.chooseMeaning,
  };

  static List<String> _strings(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

  /// Terapkan data mentah (dari cloud atau cache). False bila tidak valid.
  /// Unit tertanam dari bagian yang belum ada di cloud tetap ditampilkan,
  /// jadi materi baru (mis. Bagian 2) muncul sebelum seed SQL dijalankan;
  /// begitu seed masuk, cloud menjadi sumber penuh bagian itu.
  static bool _apply(List<dynamic> unitRows, List<dynamic> questionRows) {
    if (unitRows.isEmpty || questionRows.isEmpty) return false;
    final byUnit = <String, List<Question>>{};
    for (final row in questionRows) {
      final r = Map<String, dynamic>.from(row as Map);
      byUnit.putIfAbsent(r['unit_id'].toString(), () => []).add(
        Question(
          type: _type(r['jenis'] as String?),
          prompt: r['soal']?.toString() ?? '',
          options: _strings(r['pilihan']),
          answer: r['jawaban']?.toString() ?? '',
          explanation: r['penjelasan']?.toString() ?? '',
          speakText: r['audio_text'] as String?,
          words: r['kata'] == null ? null : _strings(r['kata']),
        ),
      );
    }
    final newUnits = <UnitInfo>[];
    final newContent = <String, UnitContent>{};
    var version = 1;
    var cloudMaxBagian = 0;
    for (final row in unitRows) {
      final r = Map<String, dynamic>.from(row as Map);
      final id = r['id'].toString();
      final questions = byUnit[id] ?? const <Question>[];
      if (questions.isEmpty) return false;
      final bagian = (r['bagian'] as num?)?.toInt() ?? 1;
      if (bagian > cloudMaxBagian) cloudMaxBagian = bagian;
      version = version > ((r['versi'] as num?)?.toInt() ?? 1)
          ? version
          : ((r['versi'] as num?)?.toInt() ?? 1);
      newUnits.add(
        UnitInfo(
          id,
          r['judul']?.toString() ?? id,
          r['subjudul']?.toString() ?? '',
          _icon(r['ikon'] as String?),
          bagian: bagian,
          urutan: (r['urutan'] as num?)?.toInt() ?? 0,
        ),
      );
      final sentences = <(String, String)>[];
      if (r['kalimat_kunci'] is List) {
        for (final item in r['kalimat_kunci'] as List) {
          if (item is Map) {
            sentences.add((
              item['en']?.toString() ?? '',
              item['id']?.toString() ?? '',
            ));
          }
        }
      }
      newContent[id] = UnitContent(
        goal: r['tujuan']?.toString() ?? '',
        sentences: sentences,
        note: r['catatan_kesalahan']?.toString() ?? '',
        questions: questions,
      );
    }
    for (final embedded in kEmbeddedUnits) {
      if (embedded.bagian > cloudMaxBagian &&
          !newContent.containsKey(embedded.id)) {
        newUnits.add(embedded);
        newContent[embedded.id] = kEmbeddedContent[embedded.id]!;
      }
    }
    newUnits.sort((a, b) {
      final byBagian = a.bagian.compareTo(b.bagian);
      return byBagian != 0 ? byBagian : a.urutan.compareTo(b.urutan);
    });
    units = newUnits;
    _content = newContent;
    contentVersion = version;
    return true;
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    // 1) Cache lokal hasil unduhan cloud terakhir.
    try {
      final cached = prefs.getString('contentCacheJson');
      if (cached != null) {
        final data = jsonDecode(cached) as Map<String, dynamic>;
        if (_apply(
          data['units'] as List<dynamic>,
          data['questions'] as List<dynamic>,
        )) {
          sourceLabel = 'Cache lokal (cloud terakhir)';
        }
      }
    } catch (_) {
      // Cache rusak: tetap pakai materi tertanam.
    }
    // 2) Segarkan dari Supabase bila online dan tabel konten sudah ada.
    final client = supabaseClient;
    if (client == null) return;
    try {
      final unitRows = await client
          .from('content_units')
          .select()
          .eq('aktif', true)
          .order('bagian')
          .order('urutan')
          .timeout(const Duration(seconds: 8));
      final questionRows = await client
          .from('content_questions')
          .select()
          .eq('aktif', true)
          .order('urutan')
          .timeout(const Duration(seconds: 8));
      if (_apply(unitRows, questionRows)) {
        sourceLabel = 'Cloud Supabase';
        await prefs.setString(
          'contentCacheJson',
          jsonEncode({'units': unitRows, 'questions': questionRows}),
        );
      }
    } catch (_) {
      // Offline / tabel belum dibuat: cache atau materi bawaan tetap dipakai.
    }
  }
}

class LessonPage extends StatefulWidget {
  const LessonPage({super.key, required this.unit});

  final UnitInfo unit;

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  final FlutterTts _tts = FlutterTts();
  int _index = 0;
  int _correct = 0;
  String? _selected;
  List<String> _built = <String>[];
  bool _checked = false;
  bool _lastCorrect = false;

  List<Question> get _questions => ContentStore.contentFor(widget.unit.id).questions;

  Question get _q => _questions[_index];

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.45);
    } catch (_) {
      // TTS tidak tersedia di perangkat ini; pelajaran tetap jalan.
    }
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Suara tidak tersedia di perangkat ini.'),
          ),
        );
      }
    }
  }

  bool get _canCheck {
    if (_q.type == QuestionType.wordBank) {
      return _built.length == (_q.words?.length ?? 0);
    }
    return _selected != null;
  }

  void _check() {
    final given = _q.type == QuestionType.wordBank
        ? _built.join(' ')
        : (_selected ?? '');
    _lastCorrect = given == _q.answer;
    if (_lastCorrect) _correct++;
    setState(() => _checked = true);
  }

  Future<void> _next() async {
    if (_index + 1 >= _questions.length) {
      final earnedXp = _correct * 10;
      user.xp += earnedXp;
      final today = CloudSync.todayKey();
      if (user.xpDate != today) {
        user.xpDate = today;
        user.xpToday = 0;
      }
      user.xpToday += earnedXp;
      final percent = (_correct * 100 / _questions.length).round();
      if (percent > (user.bestScores[widget.unit.id] ?? 0)) {
        user.bestScores[widget.unit.id] = percent;
      }
      user.completedUnits.add(widget.unit.id);
      await user.save();
      unawaited(CloudSync.pushProgress());
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ResultPage(
            unit: widget.unit,
            correct: _correct,
            total: _questions.length,
            earnedXp: earnedXp,
          ),
        ),
      );
      return;
    }
    setState(() {
      _index++;
      _selected = null;
      _built = <String>[];
      _checked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_index + (_checked ? 1 : 0)) / _questions.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Unit ${ContentStore.units.indexWhere((u) => u.id == widget.unit.id) + 1}: '
          '${widget.unit.title}',
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(6),
          child: LinearProgressIndicator(value: progress),
        ),
      ),
      body: ContentWidth(
        maxWidth: 760,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      'Soal ${_index + 1} dari ${_questions.length}',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _q.prompt,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_q.type == QuestionType.listenChoose) ...[
                      Center(
                        child: FilledButton.icon(
                          onPressed: () => _speak(_q.speakText ?? ''),
                          icon: const Icon(Icons.volume_up),
                          label: const Text('Dengarkan'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(200, 56),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (_q.type == QuestionType.wordBank) ...[
                      Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade400),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final w in _built)
                              Chip(
                                label: Text(w),
                                onDeleted: _checked
                                    ? null
                                    : () => setState(() => _built.remove(w)),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final w in _q.words ?? const <String>[])
                            if (!_built.contains(w))
                              ActionChip(
                                label: Text(w),
                                onPressed: _checked
                                    ? null
                                    : () => setState(() => _built.add(w)),
                              ),
                        ],
                      ),
                    ] else
                      for (final option in _q.options)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: OutlinedButton(
                            onPressed: _checked
                                ? null
                                : () => setState(() => _selected = option),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                              alignment: Alignment.centerLeft,
                              backgroundColor: _selected == option
                                  ? kGreen.withValues(alpha: 0.15)
                                  : null,
                              side: BorderSide(
                                color: _selected == option
                                    ? kGreen
                                    : Colors.grey.shade400,
                                width: _selected == option ? 2 : 1,
                              ),
                            ),
                            child: Text(
                              option,
                              style: const TextStyle(fontSize: 17),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
              if (_checked)
                Container(
                  width: double.infinity,
                  color: _lastCorrect
                      ? kGreen.withValues(alpha: 0.15)
                      : Colors.red.withValues(alpha: 0.12),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _lastCorrect ? 'Benar! Kerja bagus.' : 'Belum tepat.',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: _lastCorrect ? kGreen : Colors.red.shade800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(_q.explanation),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton(
                  onPressed: _checked ? _next : (_canCheck ? _check : null),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: Text(_checked ? 'Lanjut' : 'Periksa'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ResultPage extends StatelessWidget {
  const ResultPage({
    super.key,
    required this.unit,
    required this.correct,
    required this.total,
    required this.earnedXp,
  });

  final UnitInfo unit;
  final int correct;
  final int total;
  final int earnedXp;

  @override
  Widget build(BuildContext context) {
    final percent = total == 0 ? 0 : (correct * 100 / total).round();
    final unitIndex = ContentStore.units.indexWhere((u) => u.id == unit.id);
    final nextUnit = unitIndex >= 0 && unitIndex + 1 < ContentStore.units.length
        ? ContentStore.units[unitIndex + 1]
        : null;
    return Scaffold(
      body: ContentWidth(
        maxWidth: 640,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.emoji_events, size: 88, color: kGreen),
                const SizedBox(height: 20),
                const Text(
                  'Pelajaran Selesai!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  'Kamu menjawab benar $correct dari $total soal ($percent%).\n'
                  'Kamu mendapat +$earnedXp XP. Total XP sekarang ${user.xp}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17),
                ),
                const SizedBox(height: 16),
                Text(
                  nextUnit != null
                      ? 'Unit berikutnya sudah terbuka: '
                            'Unit ${unitIndex + 2} ${nextUnit.title}.'
                      : 'Bagian ${unit.bagian} selesai! Kamu sudah '
                            'menamatkan semua unit yang tersedia. '
                            'Lanjutkan Hafalan Kosakata agar tetap ingat.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: kGreen,
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton.icon(
                  onPressed: () {
                    if (nextUnit != null) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute<void>(
                          builder: (_) => UnitDetailPage(unit: nextUnit),
                        ),
                        (route) => route.isFirst,
                      );
                    } else {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    }
                  },
                  icon: Icon(
                    nextUnit != null ? Icons.arrow_forward : Icons.map,
                  ),
                  label: Text(
                    nextUnit != null
                        ? 'Lanjut ke Unit Berikutnya'
                        : 'Kembali ke Jalur Belajar',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => LessonPage(unit: unit),
                      ),
                    );
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Ulangi Pelajaran'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  icon: const Icon(Icons.home),
                  label: const Text('Ke Beranda'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Suara contoh Bahasa Inggris (TTS en-US) dipakai bersama detail unit
/// dan Hafalan Kosakata. Gagal diam-diam bila TTS tidak tersedia.
final FlutterTts _sharedTts = FlutterTts();
bool _sharedTtsReady = false;

Future<void> speakEnglish(String text) async {
  try {
    if (!_sharedTtsReady) {
      await _sharedTts.setLanguage('en-US');
      await _sharedTts.setSpeechRate(0.45);
      _sharedTtsReady = true;
    }
    await _sharedTts.stop();
    await _sharedTts.speak(text);
  } catch (_) {
    // TTS tidak tersedia di perangkat ini; belajar tetap jalan.
  }
}

/// Satu kata dalam bank Hafalan Kosakata (Unit 1-12).
class VocabWord {
  const VocabWord(
    this.id,
    this.unitId,
    this.unitNumber,
    this.word,
    this.meaning,
    this.exampleEn,
    this.exampleId,
  );

  final String id;
  final String unitId;
  final int unitNumber;
  final String word;
  final String meaning;
  final String exampleEn;
  final String exampleId;
}

/// Bank kosakata GTG Hub: 10 kata per unit, 120 kata Unit 1-12.
const List<VocabWord> kVocabBank = [
  VocabWord('u1-hello', 'unit1', 1, 'hello', 'halo', 'Hello, how are you?', 'Halo, apa kabar?'),
  VocabWord('u1-morning', 'unit1', 1, 'morning', 'pagi', 'Good morning, teacher.', 'Selamat pagi, guru.'),
  VocabWord('u1-name', 'unit1', 1, 'name', 'nama', 'My name is Sari.', 'Nama saya Sari.'),
  VocabWord('u1-thank-you', 'unit1', 1, 'thank you', 'terima kasih', 'Thank you very much.', 'Terima kasih banyak.'),
  VocabWord('u1-welcome', 'unit1', 1, 'welcome', 'selamat datang', 'Welcome to Bali.', 'Selamat datang di Bali.'),
  VocabWord('u1-goodbye', 'unit1', 1, 'goodbye', 'selamat tinggal', 'Goodbye, see you tomorrow.', 'Selamat tinggal, sampai jumpa besok.'),
  VocabWord('u1-fine', 'unit1', 1, 'fine', 'baik-baik saja', 'I am fine, thank you.', 'Saya baik-baik saja, terima kasih.'),
  VocabWord('u1-nice', 'unit1', 1, 'nice', 'menyenangkan', 'Nice to meet you.', 'Senang bertemu denganmu.'),
  VocabWord('u1-meet', 'unit1', 1, 'meet', 'bertemu', 'Let us meet at school.', 'Ayo bertemu di sekolah.'),
  VocabWord('u1-sorry', 'unit1', 1, 'sorry', 'maaf', 'Sorry, I am late.', 'Maaf, saya terlambat.'),
  VocabWord('u2-time', 'unit2', 2, 'time', 'waktu / jam', 'What time is it?', 'Jam berapa sekarang?'),
  VocabWord('u2-number', 'unit2', 2, 'number', 'nomor / angka', 'My number is five.', 'Nomor saya lima.'),
  VocabWord('u2-price', 'unit2', 2, 'price', 'harga', 'The price is good.', 'Harganya bagus.'),
  VocabWord('u2-money', 'unit2', 2, 'money', 'uang', 'I have some money.', 'Saya punya sedikit uang.'),
  VocabWord('u2-thousand', 'unit2', 2, 'thousand', 'ribu', 'It is ten thousand rupiah.', 'Harganya sepuluh ribu rupiah.'),
  VocabWord('u2-hundred', 'unit2', 2, 'hundred', 'ratus', 'One hundred people are here.', 'Seratus orang ada di sini.'),
  VocabWord('u2-evening', 'unit2', 2, 'evening', 'sore / petang', 'Good evening, everyone.', 'Selamat sore, semuanya.'),
  VocabWord('u2-night', 'unit2', 2, 'night', 'malam', 'Good night, sleep well.', 'Selamat malam, tidur yang nyenyak.'),
  VocabWord('u2-week', 'unit2', 2, 'week', 'minggu', 'See you next week.', 'Sampai jumpa minggu depan.'),
  VocabWord('u2-month', 'unit2', 2, 'month', 'bulan', 'This month is busy.', 'Bulan ini sibuk.'),
  VocabWord('u3-mother', 'unit3', 3, 'mother', 'ibu', 'This is my mother.', 'Ini ibu saya.'),
  VocabWord('u3-father', 'unit3', 3, 'father', 'ayah', 'My father is a teacher.', 'Ayah saya seorang guru.'),
  VocabWord('u3-sister', 'unit3', 3, 'sister', 'saudara perempuan', 'I have one sister.', 'Saya punya satu saudara perempuan.'),
  VocabWord('u3-brother', 'unit3', 3, 'brother', 'saudara laki-laki', 'My brother lives in Denpasar.', 'Saudara laki-laki saya tinggal di Denpasar.'),
  VocabWord('u3-family', 'unit3', 3, 'family', 'keluarga', 'My family is small.', 'Keluarga saya kecil.'),
  VocabWord('u3-friend', 'unit3', 3, 'friend', 'teman', 'She is my friend.', 'Dia teman saya.'),
  VocabWord('u3-teacher', 'unit3', 3, 'teacher', 'guru', 'The teacher is kind.', 'Gurunya baik.'),
  VocabWord('u3-husband', 'unit3', 3, 'husband', 'suami', 'Her husband works in a hotel.', 'Suaminya bekerja di hotel.'),
  VocabWord('u3-wife', 'unit3', 3, 'wife', 'istri', 'His wife is a nurse.', 'Istrinya seorang perawat.'),
  VocabWord('u3-child', 'unit3', 3, 'child', 'anak', 'The child is happy.', 'Anak itu senang.'),
  VocabWord('u4-rice', 'unit4', 4, 'rice', 'nasi / beras', 'I eat rice every day.', 'Saya makan nasi setiap hari.'),
  VocabWord('u4-water', 'unit4', 4, 'water', 'air', 'Can I have some water?', 'Boleh minta air?'),
  VocabWord('u4-tea', 'unit4', 4, 'tea', 'teh', 'I would like iced tea.', 'Saya mau es teh.'),
  VocabWord('u4-coffee', 'unit4', 4, 'coffee', 'kopi', 'Coffee with no sugar, please.', 'Kopi tanpa gula, tolong.'),
  VocabWord('u4-spicy', 'unit4', 4, 'spicy', 'pedas', 'I like spicy food.', 'Saya suka makanan pedas.'),
  VocabWord('u4-delicious', 'unit4', 4, 'delicious', 'enak / lezat', 'The soup is delicious.', 'Supnya enak.'),
  VocabWord('u4-sugar', 'unit4', 4, 'sugar', 'gula', 'No sugar, please.', 'Tanpa gula, tolong.'),
  VocabWord('u4-hungry', 'unit4', 4, 'hungry', 'lapar', 'I am hungry now.', 'Saya lapar sekarang.'),
  VocabWord('u4-thirsty', 'unit4', 4, 'thirsty', 'haus', 'Are you thirsty?', 'Apakah kamu haus?'),
  VocabWord('u4-bill', 'unit4', 4, 'bill', 'bon / tagihan', 'The bill, please.', 'Minta bonnya, tolong.'),
  VocabWord('u5-shirt', 'unit5', 5, 'shirt', 'kemeja', 'How much is this shirt?', 'Berapa harga kemeja ini?'),
  VocabWord('u5-size', 'unit5', 5, 'size', 'ukuran', 'Do you have a smaller size?', 'Ada ukuran yang lebih kecil?'),
  VocabWord('u5-small', 'unit5', 5, 'small', 'kecil', 'The bag is too small.', 'Tasnya terlalu kecil.'),
  VocabWord('u5-big', 'unit5', 5, 'big', 'besar', 'That house is big.', 'Rumah itu besar.'),
  VocabWord('u5-expensive', 'unit5', 5, 'expensive', 'mahal', 'It is too expensive.', 'Ini terlalu mahal.'),
  VocabWord('u5-cheap', 'unit5', 5, 'cheap', 'murah', 'This one is cheap.', 'Yang ini murah.'),
  VocabWord('u5-shop', 'unit5', 5, 'shop', 'toko', 'The shop opens at nine.', 'Tokonya buka jam sembilan.'),
  VocabWord('u5-buy', 'unit5', 5, 'buy', 'membeli', 'I want to buy a book.', 'Saya mau membeli buku.'),
  VocabWord('u5-try', 'unit5', 5, 'try', 'mencoba', 'Can I try it on?', 'Boleh saya coba?'),
  VocabWord('u5-bag', 'unit5', 5, 'bag', 'tas', 'This bag is new.', 'Tas ini baru.'),
  VocabWord('u6-left', 'unit6', 6, 'left', 'kiri', 'Turn left here.', 'Belok kiri di sini.'),
  VocabWord('u6-right', 'unit6', 6, 'right', 'kanan', 'The market is on the right.', 'Pasarnya di sebelah kanan.'),
  VocabWord('u6-straight', 'unit6', 6, 'straight', 'lurus', 'Go straight, please.', 'Jalan lurus, tolong.'),
  VocabWord('u6-near', 'unit6', 6, 'near', 'dekat', 'It is near the market.', 'Itu dekat pasar.'),
  VocabWord('u6-far', 'unit6', 6, 'far', 'jauh', 'The airport is far.', 'Bandaranya jauh.'),
  VocabWord('u6-bus', 'unit6', 6, 'bus', 'bus', 'The bus is coming.', 'Busnya datang.'),
  VocabWord('u6-stop', 'unit6', 6, 'stop', 'berhenti', 'Please stop here.', 'Tolong berhenti di sini.'),
  VocabWord('u6-market', 'unit6', 6, 'market', 'pasar', 'The market is busy today.', 'Pasarnya ramai hari ini.'),
  VocabWord('u6-airport', 'unit6', 6, 'airport', 'bandara', 'How do I get to the airport?', 'Bagaimana cara ke bandara?'),
  VocabWord('u6-road', 'unit6', 6, 'road', 'jalan', 'This road is quiet.', 'Jalan ini sepi.'),
  VocabWord('u7-house', 'unit7', 7, 'house', 'rumah', 'My house is clean.', 'Rumah saya bersih.'),
  VocabWord('u7-kitchen', 'unit7', 7, 'kitchen', 'dapur', 'The kitchen is small.', 'Dapurnya kecil.'),
  VocabWord('u7-bedroom', 'unit7', 7, 'bedroom', 'kamar tidur', 'My bedroom is upstairs.', 'Kamar tidur saya di lantai atas.'),
  VocabWord('u7-bathroom', 'unit7', 7, 'bathroom', 'kamar mandi', 'Where is the bathroom?', 'Di mana kamar mandinya?'),
  VocabWord('u7-wake-up', 'unit7', 7, 'wake up', 'bangun tidur', 'I wake up at six.', 'Saya bangun jam enam.'),
  VocabWord('u7-shower', 'unit7', 7, 'shower', 'mandi (pancuran)', 'I take a shower in the morning.', 'Saya mandi di pagi hari.'),
  VocabWord('u7-cook', 'unit7', 7, 'cook', 'memasak', 'I cook rice every evening.', 'Saya memasak nasi setiap sore.'),
  VocabWord('u7-clean', 'unit7', 7, 'clean', 'bersih', 'The room is clean.', 'Kamarnya bersih.'),
  VocabWord('u7-light', 'unit7', 7, 'light', 'lampu / cahaya', 'Please turn off the light.', 'Tolong matikan lampunya.'),
  VocabWord('u7-door', 'unit7', 7, 'door', 'pintu', 'Please close the door.', 'Tolong tutup pintunya.'),
  VocabWord('u8-sunny', 'unit8', 8, 'sunny', 'cerah', 'It is sunny today.', 'Hari ini cerah.'),
  VocabWord('u8-rain', 'unit8', 8, 'rain', 'hujan', 'It is raining now.', 'Sekarang sedang hujan.'),
  VocabWord('u8-hot', 'unit8', 8, 'hot', 'panas', 'The weather is hot in Bali.', 'Cuacanya panas di Bali.'),
  VocabWord('u8-cold', 'unit8', 8, 'cold', 'dingin', 'The water is cold.', 'Airnya dingin.'),
  VocabWord('u8-umbrella', 'unit8', 8, 'umbrella', 'payung', 'Take an umbrella.', 'Bawa payung.'),
  VocabWord('u8-weather', 'unit8', 8, 'weather', 'cuaca', 'How is the weather today?', 'Bagaimana cuaca hari ini?'),
  VocabWord('u8-weekend', 'unit8', 8, 'weekend', 'akhir pekan', 'How was your weekend?', 'Bagaimana akhir pekanmu?'),
  VocabWord('u8-cloudy', 'unit8', 8, 'cloudy', 'berawan', 'It is cloudy this morning.', 'Pagi ini berawan.'),
  VocabWord('u8-wind', 'unit8', 8, 'wind', 'angin', 'The wind is strong today.', 'Anginnya kencang hari ini.'),
  VocabWord('u8-dry', 'unit8', 8, 'dry', 'kering', 'The road is dry now.', 'Jalannya kering sekarang.'),
  VocabWord('u9-call', 'unit9', 9, 'call', 'menelpon', 'Can I call you later?', 'Bolehkah saya menelponmu nanti?'),
  VocabWord('u9-message', 'unit9', 9, 'message', 'pesan', 'I will send you a message.', 'Saya akan mengirimimu pesan.'),
  VocabWord('u9-phone', 'unit9', 9, 'phone', 'telepon / HP', 'My phone is new.', 'HP saya baru.'),
  VocabWord('u9-busy', 'unit9', 9, 'busy', 'sibuk', 'I am busy right now.', 'Saya sedang sibuk sekarang.'),
  VocabWord('u9-slowly', 'unit9', 9, 'slowly', 'pelan-pelan', 'Please speak slowly.', 'Tolong bicara pelan-pelan.'),
  VocabWord('u9-hear', 'unit9', 9, 'hear', 'mendengar', 'I cannot hear you.', 'Saya tidak bisa mendengarmu.'),
  VocabWord('u9-later', 'unit9', 9, 'later', 'nanti', 'See you later.', 'Sampai jumpa nanti.'),
  VocabWord('u9-send', 'unit9', 9, 'send', 'mengirim', 'Please send the photo.', 'Tolong kirim fotonya.'),
  VocabWord('u9-signal', 'unit9', 9, 'signal', 'sinyal', 'The signal is weak here.', 'Sinyalnya lemah di sini.'),
  VocabWord('u9-chat', 'unit9', 9, 'chat', 'mengobrol / chat', 'Let us chat tonight.', 'Ayo chat malam ini.'),
  VocabWord('u10-sick', 'unit10', 10, 'sick', 'sakit', 'I feel sick today.', 'Saya merasa sakit hari ini.'),
  VocabWord('u10-headache', 'unit10', 10, 'headache', 'sakit kepala', 'I have a headache.', 'Saya sakit kepala.'),
  VocabWord('u10-doctor', 'unit10', 10, 'doctor', 'dokter', 'I need to see a doctor.', 'Saya perlu ke dokter.'),
  VocabWord('u10-medicine', 'unit10', 10, 'medicine', 'obat', 'Take this medicine twice a day.', 'Minum obat ini dua kali sehari.'),
  VocabWord('u10-rest', 'unit10', 10, 'rest', 'istirahat', 'You should rest at home.', 'Kamu sebaiknya istirahat di rumah.'),
  VocabWord('u10-fever', 'unit10', 10, 'fever', 'demam', 'The child has a fever.', 'Anak itu demam.'),
  VocabWord('u10-cough', 'unit10', 10, 'cough', 'batuk', 'I have a cough.', 'Saya batuk.'),
  VocabWord('u10-healthy', 'unit10', 10, 'healthy', 'sehat', 'Drink water to stay healthy.', 'Minum air agar tetap sehat.'),
  VocabWord('u10-hospital', 'unit10', 10, 'hospital', 'rumah sakit', 'The hospital is near here.', 'Rumah sakitnya dekat sini.'),
  VocabWord('u10-pharmacy', 'unit10', 10, 'pharmacy', 'apotek', 'The pharmacy is open.', 'Apoteknya buka.'),
  VocabWord('u11-hobby', 'unit11', 11, 'hobby', 'hobi', 'My hobby is reading books.', 'Hobi saya membaca buku.'),
  VocabWord('u11-football', 'unit11', 11, 'football', 'sepak bola', 'I like playing football.', 'Saya suka bermain sepak bola.'),
  VocabWord('u11-beach', 'unit11', 11, 'beach', 'pantai', 'We are going to the beach tomorrow.', 'Kami akan pergi ke pantai besok.'),
  VocabWord('u11-join', 'unit11', 11, 'join', 'ikut bergabung', 'Would you like to join us?', 'Mau ikut dengan kami?'),
  VocabWord('u11-plan', 'unit11', 11, 'plan', 'rencana', 'What is your plan today?', 'Apa rencanamu hari ini?'),
  VocabWord('u11-music', 'unit11', 11, 'music', 'musik', 'I listen to music every day.', 'Saya mendengarkan musik setiap hari.'),
  VocabWord('u11-guitar', 'unit11', 11, 'guitar', 'gitar', 'He plays the guitar well.', 'Dia bermain gitar dengan baik.'),
  VocabWord('u11-travel', 'unit11', 11, 'travel', 'bepergian', 'I like to travel in Bali.', 'Saya suka bepergian di Bali.'),
  VocabWord('u11-reading', 'unit11', 11, 'reading', 'membaca', 'Reading is fun.', 'Membaca itu menyenangkan.'),
  VocabWord('u11-swim', 'unit11', 11, 'swim', 'berenang', 'Can you swim?', 'Bisakah kamu berenang?'),
  VocabWord('u12-happy', 'unit12', 12, 'happy', 'senang', 'I am happy today.', 'Saya senang hari ini.'),
  VocabWord('u12-tired', 'unit12', 12, 'tired', 'lelah', 'I am a little tired.', 'Saya sedikit lelah.'),
  VocabWord('u12-opinion', 'unit12', 12, 'opinion', 'pendapat', 'In my opinion, it is good.', 'Menurut pendapat saya, itu bagus.'),
  VocabWord('u12-agree', 'unit12', 12, 'agree', 'setuju', 'I agree with you.', 'Saya setuju denganmu.'),
  VocabWord('u12-idea', 'unit12', 12, 'idea', 'ide / gagasan', 'That is a good idea.', 'Itu ide yang bagus.'),
  VocabWord('u12-beautiful', 'unit12', 12, 'beautiful', 'indah / cantik', 'Bali is beautiful.', 'Bali itu indah.'),
  VocabWord('u12-fun', 'unit12', 12, 'fun', 'menyenangkan', 'Learning English is fun.', 'Belajar Bahasa Inggris itu menyenangkan.'),
  VocabWord('u12-sad', 'unit12', 12, 'sad', 'sedih', 'She is sad today.', 'Dia sedih hari ini.'),
  VocabWord('u12-angry', 'unit12', 12, 'angry', 'marah', 'Please do not be angry.', 'Tolong jangan marah.'),
  VocabWord('u12-think', 'unit12', 12, 'think', 'berpikir / menurut', 'I think it is true.', 'Menurut saya itu benar.'),
];

/// Progres hafalan satu kata (sistem Leitner 5 kotak).
class HafalanProgress {
  HafalanProgress({
    this.box = 1,
    required this.dueDate,
    this.correct = 0,
    this.wrong = 0,
    this.updatedAt = '',
  });

  int box;
  String dueDate;
  int correct;
  int wrong;
  String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'box': box,
    'dueDate': dueDate,
    'correct': correct,
    'wrong': wrong,
    'updatedAt': updatedAt,
  };

  static HafalanProgress fromJson(Map<String, dynamic> json) =>
      HafalanProgress(
        box: (json['box'] as num?)?.toInt() ?? 1,
        dueDate: json['dueDate']?.toString() ?? '',
        correct: (json['correct'] as num?)?.toInt() ?? 0,
        wrong: (json['wrong'] as num?)?.toInt() ?? 0,
        updatedAt: json['updatedAt']?.toString() ?? '',
      );
}

/// Hafalan Kosakata Leitner 5 kotak, jeda 1/3/7/14/30 hari.
/// Progres lokal di shared_preferences; sinkron cloud ke tabel
/// hafalan_progress (supabase/hafalan-schema.sql) bila sudah masuk.
/// Kegagalan sinkron hafalan tidak menggagalkan sinkron progres utama.
class HafalanStore {
  static final Map<String, HafalanProgress> progress =
      <String, HafalanProgress>{};
  static int studyStreak = 0;
  static String lastStudyDate = '';
  static String syncStatus = 'Hafalan tersimpan di perangkat ini.';

  /// Jeda hari per kotak 1..5.
  static const List<int> intervals = [1, 3, 7, 14, 30];

  static String _dateKey(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  static int get mastered =>
      progress.values.where((p) => p.box >= 5).length;

  static int get learning =>
      progress.values.where((p) => p.box < 5).length;

  static int get dueToday {
    final today = CloudSync.todayKey();
    return progress.values.where((p) => p.dueDate.compareTo(today) <= 0).length;
  }

  static int get newCount {
    final count = kVocabBank.length - progress.length;
    return count < 0 ? 0 : count;
  }

  /// Antrean sesi: yang jatuh tempo dulu (paling lama menunggu),
  /// lalu kata baru urut unit, lalu yang jadwalnya paling dekat.
  static List<VocabWord> queue({int limit = 10}) {
    final today = CloudSync.todayKey();
    final due = <VocabWord>[];
    final fresh = <VocabWord>[];
    final future = <VocabWord>[];
    for (final word in kVocabBank) {
      final p = progress[word.id];
      if (p == null) {
        fresh.add(word);
      } else if (p.dueDate.compareTo(today) <= 0) {
        due.add(word);
      } else {
        future.add(word);
      }
    }
    int byDue(VocabWord a, VocabWord b) =>
        progress[a.id]!.dueDate.compareTo(progress[b.id]!.dueDate);
    due.sort(byDue);
    future.sort(byDue);
    return <VocabWord>[...due, ...fresh, ...future].take(limit).toList();
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    progress.clear();
    try {
      final raw = prefs.getString('hafalanProgressJson');
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        for (final entry in data.entries) {
          progress[entry.key] = HafalanProgress.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    } catch (_) {
      // Data hafalan lokal rusak: mulai dari kosong, unit tetap aman.
    }
    studyStreak = prefs.getInt('hafalanStreak') ?? 0;
    lastStudyDate = prefs.getString('hafalanLastStudyDate') ?? '';
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'hafalanProgressJson',
      jsonEncode(<String, dynamic>{
        for (final e in progress.entries) e.key: e.value.toJson(),
      }),
    );
    await prefs.setInt('hafalanStreak', studyStreak);
    await prefs.setString('hafalanLastStudyDate', lastStudyDate);
  }

  static Future<void> resetLocal() async {
    progress.clear();
    studyStreak = 0;
    lastStudyDate = '';
    syncStatus = 'Hafalan tersimpan di perangkat ini.';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('hafalanProgressJson');
    await prefs.remove('hafalanStreak');
    await prefs.remove('hafalanLastStudyDate');
  }

  /// Nilai satu kata. rating: 0 Lagi, 1 Sulit, 2 Bagus, 3 Mudah.
  /// Lagi kembali ke kotak 1; Sulit tetap; Bagus naik 1; Mudah naik 2.
  /// Jadwal berikutnya = hari ini + jeda kotak hasil.
  static Future<void> rate(VocabWord word, int rating) async {
    final today = CloudSync.todayKey();
    final p =
        progress[word.id] ?? HafalanProgress(box: 1, dueDate: today);
    switch (rating) {
      case 0:
        p.box = 1;
        p.wrong++;
      case 1:
        p.correct++;
      case 2:
        p.box = min(5, p.box + 1);
        p.correct++;
      default:
        p.box = min(5, p.box + 2);
        p.correct++;
    }
    p.dueDate = _dateKey(
      DateTime.now().add(Duration(days: intervals[p.box - 1])),
    );
    p.updatedAt = DateTime.now().toUtc().toIso8601String();
    progress[word.id] = p;
    if (lastStudyDate != today) {
      final yesterday = _dateKey(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      studyStreak = lastStudyDate == yesterday ? studyStreak + 1 : 1;
      lastStudyDate = today;
    }
    await _save();
  }

  /// Tarik progres hafalan cloud, gabung (yang terbaru menang per kata),
  /// lalu dorong hasil gabungan. Aman dipanggil kapan saja.
  static Future<bool> sync() async {
    final client = supabaseClient;
    final authUser = cloudUser;
    if (client == null) {
      syncStatus = 'Cloud belum terkonfigurasi di build ini.';
      return false;
    }
    if (authUser == null) {
      syncStatus = 'Mode tamu: hafalan tersimpan di perangkat ini saja.';
      return false;
    }
    try {
      final rows = await client
          .from('hafalan_progress')
          .select()
          .eq('user_id', authUser.id);
      for (final row in rows) {
        final wordId = row['word_id']?.toString();
        if (wordId == null) continue;
        final cloudUpdated = row['updated_at']?.toString() ?? '';
        final local = progress[wordId];
        final cloudTime = DateTime.tryParse(cloudUpdated);
        final localTime =
            local == null ? null : DateTime.tryParse(local.updatedAt);
        if (local == null ||
            (cloudTime != null &&
                (localTime == null || cloudTime.isAfter(localTime)))) {
          progress[wordId] = HafalanProgress(
            box: (row['box'] as num?)?.toInt() ?? 1,
            dueDate: row['due_date']?.toString() ?? CloudSync.todayKey(),
            correct: (row['correct_count'] as num?)?.toInt() ?? 0,
            wrong: (row['wrong_count'] as num?)?.toInt() ?? 0,
            updatedAt: cloudUpdated,
          );
        }
      }
      await _save();
      if (progress.isNotEmpty) {
        await client.from('hafalan_progress').upsert(
          <Map<String, dynamic>>[
            for (final e in progress.entries)
              <String, dynamic>{
                'user_id': authUser.id,
                'word_id': e.key,
                'box': e.value.box,
                'due_date': e.value.dueDate,
                'correct_count': e.value.correct,
                'wrong_count': e.value.wrong,
                'last_reviewed_at': e.value.updatedAt.isEmpty
                    ? null
                    : e.value.updatedAt,
                'updated_at': e.value.updatedAt.isEmpty
                    ? DateTime.now().toUtc().toIso8601String()
                    : e.value.updatedAt,
              },
          ],
          onConflict: 'user_id,word_id',
        );
      }
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      syncStatus = 'Hafalan tersinkron ke cloud pukul $hh:$mm.';
      return true;
    } catch (e) {
      syncStatus =
          'Sinkron hafalan gagal: ${CloudSync.describeError(e)}. '
          'Progres aman tersimpan lokal.';
      return false;
    }
  }
}

/// Layar Hafalan Kosakata: statistik, flashcard, dan pilih arti.
class HafalanPage extends StatefulWidget {
  const HafalanPage({super.key, this.onMenu});

  final VoidCallback? onMenu;

  @override
  State<HafalanPage> createState() => _HafalanPageState();
}

class _HafalanPageState extends State<HafalanPage> {
  int _mode = 0; // 0 flashcard, 1 pilih arti
  List<VocabWord> _queue = const <VocabWord>[];
  int _index = 0;
  bool _flipped = false;
  bool _answered = false;
  bool _lastCorrect = false;
  String? _selected;
  List<String> _options = const <String>[];
  int _sessionCorrect = 0;
  int _sessionXp = 0;
  bool _finished = false;
  bool _syncing = false;

  bool get _inSession => _queue.isNotEmpty && !_finished;
  VocabWord get _word => _queue[_index];

  void _start() {
    final queue = HafalanStore.queue();
    if (queue.isEmpty) return;
    setState(() {
      _queue = queue;
      _index = 0;
      _flipped = false;
      _answered = false;
      _selected = null;
      _sessionCorrect = 0;
      _sessionXp = 0;
      _finished = false;
      _prepareOptions();
    });
  }

  void _prepareOptions() {
    if (_mode != 1 || _queue.isEmpty) {
      _options = const <String>[];
      return;
    }
    final distractors =
        kVocabBank.where((w) => w.id != _word.id).toList()..shuffle();
    _options = <String>[
      _word.meaning,
      for (final w in distractors.take(3)) w.meaning,
    ]..shuffle();
  }

  Future<void> _advance() async {
    if (_index + 1 >= _queue.length) {
      if (_sessionXp > 0) {
        user.xp += _sessionXp;
        final today = CloudSync.todayKey();
        if (user.xpDate != today) {
          user.xpDate = today;
          user.xpToday = 0;
        }
        user.xpToday += _sessionXp;
        await user.save();
        unawaited(CloudSync.pushProgress());
      }
      unawaited(HafalanStore.sync());
      if (mounted) setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _flipped = false;
      _answered = false;
      _selected = null;
      _prepareOptions();
    });
  }

  Future<void> _rateFlashcard(int rating) async {
    await HafalanStore.rate(_word, rating);
    if (rating >= 2) {
      _sessionCorrect++;
      _sessionXp += 2;
    }
    await _advance();
  }

  Future<void> _answerChoice(String option) async {
    if (_answered) return;
    final correct = option == _word.meaning;
    setState(() {
      _selected = option;
      _answered = true;
      _lastCorrect = correct;
    });
    await HafalanStore.rate(_word, correct ? 2 : 0);
    if (correct) {
      _sessionCorrect++;
      _sessionXp += 2;
    }
  }

  Widget _statCard(IconData icon, String label, String value) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: kTeal),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHome() {
    final sessionSize = HafalanStore.queue().length;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Hafalan Kosakata',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          '${kVocabBank.length} kata dari Unit 1-12. Kata yang jatuh tempo '
          'muncul duluan; yang sudah hafal muncul lagi lebih jarang '
          '(jeda 1, 3, 7, 14, lalu 30 hari).',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _statCard(
              Icons.emoji_events,
              'Dikuasai (kotak 5)',
              '${HafalanStore.mastered}',
            ),
            _statCard(
              Icons.school,
              'Sedang belajar',
              '${HafalanStore.learning}',
            ),
            _statCard(
              Icons.schedule,
              'Jatuh tempo hari ini',
              '${HafalanStore.dueToday}',
            ),
            _statCard(
              Icons.fiber_new,
              'Kata baru',
              '${HafalanStore.newCount}',
            ),
            _statCard(
              Icons.local_fire_department,
              'Streak hafalan',
              '${HafalanStore.studyStreak} hari',
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Pilih mode',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              avatar: const Icon(Icons.style, size: 18),
              label: const Text('Flashcard'),
              selected: _mode == 0,
              onSelected: (_) => setState(() => _mode = 0),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.checklist, size: 18),
              label: const Text('Pilih Arti'),
              selected: _mode == 1,
              onSelected: (_) => setState(() => _mode = 1),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: sessionSize == 0 ? null : _start,
          icon: const Icon(Icons.play_arrow),
          label: Text('Mulai Ulang ($sessionSize kata)'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            cloudUser != null ? Icons.cloud_done : Icons.cloud_off,
            color: kTeal,
          ),
          title: Text(HafalanStore.syncStatus),
          trailing: cloudUser == null
              ? null
              : IconButton(
                  icon: _syncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  onPressed: _syncing
                      ? null
                      : () async {
                          setState(() => _syncing = true);
                          await HafalanStore.sync();
                          if (mounted) setState(() => _syncing = false);
                        },
                ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Bank kata per unit',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        for (var n = 1; n <= 12; n++)
          ExpansionTile(
            title: Text(
              'Unit $n: ${ContentStore.units.where((u) => u.id == 'unit$n').map((u) => u.title).firstOrNull ?? ''}',
            ),
            children: [
              for (final word in kVocabBank.where((w) => w.unitNumber == n))
                ListTile(
                  dense: true,
                  title: Text(
                    word.word,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('${word.meaning} • ${word.exampleEn}'),
                  trailing: Chip(
                    label: Text(
                      HafalanStore.progress[word.id] == null
                          ? 'Baru'
                          : 'Kotak ${HafalanStore.progress[word.id]!.box}',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onTap: () => speakEnglish(word.word),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildFlashcard() {
    final word = _word;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Kartu ${_index + 1} dari ${_queue.length} • Unit ${word.unitNumber}',
          style: TextStyle(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: _index / _queue.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 20),
        Card(
          color: _flipped ? kTeal : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _flipped = !_flipped),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  Text(
                    word.word,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: _flipped ? Colors.white : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  IconButton(
                    icon: Icon(
                      Icons.volume_up,
                      color: _flipped ? Colors.white : kTeal,
                      size: 32,
                    ),
                    onPressed: () => speakEnglish(word.word),
                  ),
                  if (_flipped) ...[
                    const SizedBox(height: 8),
                    Text(
                      word.meaning,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      word.exampleEn,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      word.exampleId,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    TextButton.icon(
                      onPressed: () => speakEnglish(word.exampleEn),
                      icon: const Icon(Icons.volume_up, color: Colors.white),
                      label: const Text(
                        'Dengarkan contoh',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ] else
                    const Text(
                      'Ingat artinya, lalu ketuk kartu untuk membaliknya.',
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (!_flipped)
          const Text(
            'Balik kartu dulu, lalu nilai ingatanmu.',
            textAlign: TextAlign.center,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton(
                onPressed: () => _rateFlashcard(0),
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Lagi'),
              ),
              FilledButton(
                onPressed: () => _rateFlashcard(1),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange.shade800,
                ),
                child: const Text('Sulit'),
              ),
              FilledButton(
                onPressed: () => _rateFlashcard(2),
                style: FilledButton.styleFrom(backgroundColor: kGreen),
                child: const Text('Bagus'),
              ),
              FilledButton(
                onPressed: () => _rateFlashcard(3),
                style: FilledButton.styleFrom(backgroundColor: kTeal),
                child: const Text('Mudah'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildChoice() {
    final word = _word;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Soal ${_index + 1} dari ${_queue.length} • Unit ${word.unitNumber}',
          style: TextStyle(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: _index / _queue.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                word.word,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.volume_up, color: kTeal, size: 30),
              onPressed: () => speakEnglish(word.word),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('Apa artinya?', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        for (final option in _options)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OutlinedButton(
              onPressed: _answered ? null : () => _answerChoice(option),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                alignment: Alignment.centerLeft,
                backgroundColor: !_answered
                    ? null
                    : option == word.meaning
                    ? kGreen.withValues(alpha: 0.18)
                    : option == _selected
                    ? Colors.red.withValues(alpha: 0.14)
                    : null,
                side: BorderSide(
                  color: _answered && option == word.meaning
                      ? kGreen
                      : Colors.grey.shade400,
                  width: _answered && option == word.meaning ? 2 : 1,
                ),
              ),
              child: Text(option, style: const TextStyle(fontSize: 17)),
            ),
          ),
        if (_answered) ...[
          Card(
            color: _lastCorrect
                ? kGreen.withValues(alpha: 0.12)
                : Colors.red.withValues(alpha: 0.10),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _lastCorrect
                        ? 'Benar! "${word.word}" artinya "${word.meaning}".'
                        : 'Belum tepat. "${word.word}" artinya '
                              '"${word.meaning}".',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('${word.exampleEn} — ${word.exampleId}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _advance,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: const Text('Lanjut'),
          ),
        ],
      ],
    );
  }

  Widget _buildFinished() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.emoji_events, size: 80, color: kGreen),
          const SizedBox(height: 16),
          const Text(
            'Sesi Hafalan Selesai!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'Kamu mengingat $_sessionCorrect dari ${_queue.length} kata '
            'dan mendapat +$_sessionXp XP.\n'
            'Jatuh tempo hari ini sekarang: ${HafalanStore.dueToday} kata.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.refresh),
            label: const Text('Sesi Berikutnya'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => setState(() {
              _queue = const <VocabWord>[];
              _finished = false;
            }),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Ke Statistik Hafalan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: widget.onMenu == null
            ? null
            : IconButton(
                icon: const Icon(Icons.menu),
                onPressed: widget.onMenu,
              ),
        title: const Text('Hafalan'),
      ),
      body: ContentWidth(
        maxWidth: 860,
        child: _finished
            ? _buildFinished()
            : _inSession
            ? (_mode == 0 ? _buildFlashcard() : _buildChoice())
            : _buildHome(),
      ),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _ageCtrl = TextEditingController();
  bool _isSignUp = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  bool _messageIsError = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  String _friendlyError(Object e) {
    final text = e.toString();
    if (text.contains('Invalid login credentials')) {
      return 'Email atau kata sandi salah. Coba lagi ya.';
    }
    if (text.contains('User already registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk saja.';
    }
    if (text.contains('Password should be')) {
      return 'Kata sandi minimal 6 karakter.';
    }
    if (text.contains('Email not confirmed')) {
      return 'Email belum diverifikasi. Buka kotak masuk emailmu, '
          'klik tautan verifikasi dari Supabase, lalu masuk lagi.';
    }
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('ClientException')) {
      return 'Tidak ada koneksi internet. Kamu tetap bisa belajar '
          'sebagai tamu, progres tersimpan di perangkat.';
    }
    return 'Ada kendala: $text';
  }

  Future<void> _submit() async {
    final client = supabaseClient;
    if (client == null) {
      setState(() {
        _message =
            'Cloud belum terkonfigurasi di build ini. '
            'Kamu tetap bisa belajar sebagai tamu.';
        _messageIsError = true;
      });
      return;
    }
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (!email.contains('@') || password.length < 6) {
      setState(() {
        _message = 'Isi email yang benar dan kata sandi minimal 6 karakter.';
        _messageIsError = true;
      });
      return;
    }
    if (_isSignUp && !user.onboarded) {
      final name = _nameCtrl.text.trim();
      final age = int.tryParse(_ageCtrl.text.trim()) ?? 0;
      if (name.isEmpty || age < 5 || age > 100) {
        setState(() {
          _message =
              'Isi nama dan umur (5-100 tahun) dulu ya, '
              'supaya materi sesuai umurmu.';
          _messageIsError = true;
        });
        return;
      }
      user.name = name;
      user.age = age;
      user.onboarded = true;
      if (user.streak == 0) user.streak = 1;
      await user.save();
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_isSignUp) {
        final res = await client.auth.signUp(email: email, password: password);
        if (res.session == null) {
          setState(() {
            _message =
                'Akun dibuat! Supabase mengirim email verifikasi '
                'ke $email. Buka email itu, klik tautan verifikasinya, '
                'lalu kembali ke sini dan Masuk. Sambil menunggu, kamu '
                'bisa belajar sebagai tamu dulu.';
            _messageIsError = false;
            _isSignUp = false;
          });
          return;
        }
      } else {
        await client.auth.signInWithPassword(email: email, password: password);
      }
      await CloudSync.syncNow();
      if (!mounted) return;
      if (!user.onboarded) {
        // Akun cloud belum punya profil: lengkapi data lokal dulu.
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage()));
        await CloudSync.syncNow();
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() {
        _message = _friendlyError(e);
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isSignUp ? 'Daftar GTG Hub' : 'Masuk GTG Hub'),
      ),
      body: ContentWidth(
        maxWidth: 640,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.cloud_done, size: 64, color: kGreen),
              const SizedBox(height: 16),
              Text(
                _isSignUp
                    ? 'Buat akun supaya progresmu aman di cloud dan bisa '
                          'lanjut di perangkat lain.'
                    : 'Masuk untuk melanjutkan progres belajarmu.',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 24),
              if (_isSignUp && !user.onboarded) ...[
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _ageCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Umur (tahun)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordCtrl,
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
                obscureText: !_showPassword,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _busy ? null : _submit(),
              ),
              if (_message != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _messageIsError
                        ? Colors.red.withValues(alpha: 0.10)
                        : kGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_message!),
                ),
              ],
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      )
                    : Text(_isSignUp ? 'Daftar' : 'Masuk'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _isSignUp = !_isSignUp;
                        _message = null;
                      }),
                child: Text(
                  _isSignUp
                      ? 'Sudah punya akun? Masuk'
                      : 'Belum punya akun? Daftar',
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('Lanjut sebagai tamu'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.onReset, this.onMenu});

  final VoidCallback onReset;
  final VoidCallback? onMenu;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _syncing = false;
  bool _checkingUpdate = false;

  Future<void> _sync() async {
    setState(() => _syncing = true);
    await CloudSync.syncNow();
    if (mounted) setState(() => _syncing = false);
  }

  Future<void> _signOut() async {
    await supabaseClient?.auth.signOut();
    user.syncStatus = 'Sudah keluar. Progres lokal tetap di perangkat ini.';
    await user.save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final authUser = cloudUser;
    return Scaffold(
      appBar: AppBar(
        leading: widget.onMenu == null
            ? null
            : IconButton(
                icon: const Icon(Icons.menu),
                onPressed: widget.onMenu,
              ),
        title: const Text('Profil'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const CircleAvatar(
            radius: 40,
            backgroundColor: kGreen,
            child: Icon(Icons.person, size: 44, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text(
            user.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          Text(
            'Kelompok ${user.ageGroup} • Umur ${user.age} tahun',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ListTile(
            leading: const Icon(Icons.flag, color: kTeal),
            title: const Text('Target belajar'),
            subtitle: Text(user.goal),
          ),
          ListTile(
            leading: const Icon(Icons.timer, color: kTeal),
            title: const Text('Target harian'),
            subtitle: Text('${user.dailyTarget} menit per hari'),
          ),
          ListTile(
            leading: const Icon(Icons.local_fire_department, color: kTeal),
            title: const Text('Streak'),
            subtitle: Text('${user.streak} hari'),
          ),
          ListTile(
            leading: const Icon(Icons.star, color: kTeal),
            title: const Text('Total XP'),
            subtitle: Text('${user.xp} XP'),
          ),
          ListTile(
            leading: const Icon(Icons.check_circle, color: kTeal),
            title: const Text('Unit selesai'),
            subtitle: Text('${user.completedUnits.length} unit'),
          ),
          ListTile(
            leading: const Icon(Icons.psychology, color: kTeal),
            title: const Text('Hafalan kosakata'),
            subtitle: Text(
              '${HafalanStore.mastered} dikuasai • '
              '${HafalanStore.learning} sedang belajar • '
              '${HafalanStore.dueToday} jatuh tempo hari ini',
            ),
          ),
          ListTile(
            leading: Icon(
              authUser != null ? Icons.cloud_done : Icons.cloud_off,
              color: kTeal,
            ),
            title: Text(
              authUser != null
                  ? 'Masuk sebagai ${authUser.email ?? ''}'
                  : 'Mode tamu (belum masuk)',
            ),
            subtitle: Text(
              SupabaseConfig.isConfigured
                  ? user.syncStatus
                  : 'Cloud belum terkonfigurasi di build ini.',
            ),
          ),
          const SizedBox(height: 16),
          if (authUser == null)
            FilledButton.icon(
              onPressed: () async {
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(builder: (_) => const AuthPage()),
                );
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.login),
              label: const Text('Masuk / Daftar Akun Cloud'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            )
          else ...[
            FilledButton.icon(
              onPressed: _syncing ? null : _sync,
              icon: const Icon(Icons.sync),
              label: Text(
                _syncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Keluar'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ],
          const SizedBox(height: 24),
          ListTile(
            leading: const Icon(Icons.info_outline, color: kTeal),
            title: const Text('Versi aplikasi'),
            subtitle: const Text('$kAppVersion (build $kAppBuild)'),
          ),
          ListTile(
            leading: const Icon(Icons.menu_book, color: kTeal),
            title: const Text('Sumber materi'),
            subtitle: Text(
              '${ContentStore.sourceLabel} • versi konten '
              '${ContentStore.contentVersion} • '
              '${ContentStore.units.length} unit',
            ),
          ),
          OutlinedButton.icon(
            onPressed: _checkingUpdate
                ? null
                : () async {
                    setState(() => _checkingUpdate = true);
                    final messenger = ScaffoldMessenger.of(context);
                    final update = await checkForUpdate();
                    if (!context.mounted) return;
                    setState(() => _checkingUpdate = false);
                    if (update != null) {
                      await showUpdateDialog(context, update);
                    } else {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'GTG Hub sudah versi terbaru, atau '
                            'pengecekan gagal (cek koneksi internet).',
                          ),
                        ),
                      );
                    }
                  },
            icon: const Icon(Icons.system_update),
            label: Text(_checkingUpdate ? 'Mengecek...' : 'Cek Update'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final sure = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Ulang dari awal?'),
                  content: const Text(
                    'Nama, umur, dan progres lokal di perangkat ini '
                    'akan dihapus.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('Ya, ulang'),
                    ),
                  ],
                ),
              );
              if (sure == true) widget.onReset();
            },
            icon: const Icon(Icons.restart_alt),
            label: const Text('Ulang dari Awal'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }
}
