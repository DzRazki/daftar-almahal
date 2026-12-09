import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common/sqlite_api.dart' show databaseFactory;
import 'package:daftar_almahal/main.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('the app displays its Arabic title', (tester) async {
    await tester.pumpWidget(const DaftarAlmahalApp());
    await tester.pumpAndSettle();
    expect(find.text('دفتر المحل'), findsOneWidget);
  });
}
