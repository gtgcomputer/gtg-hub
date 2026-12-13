import 'package:flutter_test/flutter_test.dart';
import 'package:english_for_gtg/main.dart';

void main() {
  testWidgets('GTG Hub menampilkan layar pembuka atau beranda',
      (tester) async {
    await tester.pumpWidget(const GtgHubApp());
    await tester.pump();
    expect(find.text('GTG Hub'), findsWidgets);
  });
}
