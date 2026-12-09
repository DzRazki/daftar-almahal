import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/main.dart';

void main() {
  testWidgets('the app displays its Arabic title', (tester) async {
    await tester.pumpWidget(const DaftarAlmahalApp());
    expect(find.text('دفتر المحل'), findsOneWidget);
  });
}
