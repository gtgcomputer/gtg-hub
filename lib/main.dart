import 'dart:async';
import 'dart:convert';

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
const String kAppVersion = '1.2.3';
const int kAppBuild = 6;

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
    Future.wait([user.load(), ContentStore.load()]).then((_) async {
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
              'Tema percakapan Bagian 1',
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
  const UnitInfo(this.id, this.title, this.subtitle, this.icon);

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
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
    (Icons.person, 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1100;
    List<Widget> buildPages(VoidCallback? onMenu) => <Widget>[
      HomePage(onMenu: onMenu),
      UnitsPage(onMenu: onMenu),
      ProfilePage(
        onMenu: onMenu,
        onReset: () async {
          await user.reset();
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
                        ? 'Bagian 1 selesai semua. Kerja bagus!'
                        : 'Lanjutkan: Unit ${nextIndex + 1} ${nextUnit.title}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    allDone
                        ? 'Kamu sudah menamatkan 6 unit Fondasi '
                              'Percakapan. Ulangi unit mana pun untuk '
                              'mengasah ingatan.'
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
                    child: Text(allDone ? 'Ulangi Unit 6' : 'Mulai Belajar'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Jalur Belajar — Bagian 1: Fondasi Percakapan',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const LearningPath(),
        ],
      ),
    );
  }
}

class LearningPath extends StatelessWidget {
  const LearningPath({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < ContentStore.units.length; i++)
          _PathNode(unit: ContentStore.units[i], index: i),
      ],
    );
  }
}

class _PathNode extends StatelessWidget {
  const _PathNode({required this.unit, required this.index});

  final UnitInfo unit;
  final int index;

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
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => UnitDetailPage(unit: unit),
                          ),
                        );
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

class UnitsPage extends StatelessWidget {
  const UnitsPage({super.key, this.onMenu});

  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: onMenu == null
            ? null
            : IconButton(icon: const Icon(Icons.menu), onPressed: onMenu),
        title: const Text('Jalur Belajar'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          Text(
            'Bagian 1: Fondasi Percakapan (A1)',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          LearningPath(),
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
            const _KeySentence('I am from Bali.', 'Saya dari Bali.'),
            const _KeySentence('Nice to meet you.', 'Senang bertemu denganmu.'),
            const _KeySentence('How are you?', 'Apa kabar?'),
            const _KeySentence(
              'I am fine, thank you.',
              'Saya baik, terima kasih.',
            ),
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
    for (final row in unitRows) {
      final r = Map<String, dynamic>.from(row as Map);
      final id = r['id'].toString();
      final questions = byUnit[id] ?? const <Question>[];
      if (questions.isEmpty) return false;
      version = version > ((r['versi'] as num?)?.toInt() ?? 1)
          ? version
          : ((r['versi'] as num?)?.toInt() ?? 1);
      newUnits.add(
        UnitInfo(
          id,
          r['judul']?.toString() ?? id,
          r['subjudul']?.toString() ?? '',
          _icon(r['ikon'] as String?),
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
                      : 'Bagian 1 selesai! Kamu sudah menamatkan '
                            'semua unit di bagian ini.',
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
