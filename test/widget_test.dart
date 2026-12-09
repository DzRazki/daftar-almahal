import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daftar_almahal/main.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the app opens without a PIN when none is configured', (tester) async {
    await tester.pumpWidget(const DaftarAlmahalApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('دفتر المحل'), findsOneWidget);
  });
}
