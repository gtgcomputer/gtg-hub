import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:english_for_gtg/main.dart';

void main() {
  test('materi tertanam Unit 1-12 lengkap', () {
    expect(kEmbeddedUnits.length, 12);
    expect(kEmbeddedUnits.where((u) => u.bagian == 2).length, 6);
    for (final unit in kEmbeddedUnits) {
      final content = kEmbeddedContent[unit.id];
      expect(content, isNotNull, reason: unit.id);
      expect(content!.sentences.length, 6, reason: unit.id);
      expect(content.questions.length, 8, reason: unit.id);
      for (final q in content.questions) {
        if (q.type == QuestionType.wordBank) {
          expect(q.words!.length, q.answer.split(' ').length);
          expect(q.words!.toSet().length, q.words!.length);
        } else {
          expect(q.options, contains(q.answer));
        }
      }
    }
  });

  test('bank kosakata 120 kata unik, 10 per unit', () {
    expect(kVocabBank.length, 120);
    expect(kVocabBank.map((w) => w.id).toSet().length, 120);
    for (var n = 1; n <= 12; n++) {
      expect(kVocabBank.where((w) => w.unitNumber == n).length, 10);
    }
  });

  test('antrean hafalan: jatuh tempo didahulukan', () {
    HafalanStore.progress.clear();
    HafalanStore.progress['u5-bag'] = HafalanProgress(
      box: 2,
      dueDate: '2020-01-01',
    );
    final queue = HafalanStore.queue();
    expect(queue.first.id, 'u5-bag');
    expect(HafalanStore.dueToday, 1);
    HafalanStore.progress.clear();
  });

  testWidgets('GTG Hub menampilkan layar pembuka atau beranda', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const GtgHubApp());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('GTG Hub'), findsWidgets);
  });

  testWidgets('beranda: sudah ada progres -> tombol Lanjutkan Unit 2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'name': 'Diyan',
      'age': 30,
      'onboarded': true,
      'completedUnits': <String>['unit1'],
      'xp': 80,
      'streak': 1,
    });
    await tester.pumpWidget(const GtgHubApp());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.textContaining('Lanjutkan Unit 2'), findsWidgets);
    expect(find.text('Mulai Belajar'), findsNothing);
  });
}
