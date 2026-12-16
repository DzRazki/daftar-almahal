// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daftar_almahal/main.dart';
import 'package:daftar_almahal/screens/splash_screen.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the app opens without a PIN when none is configured', (tester) async {
    await tester.pumpWidget(const DaftarAlmahalApp());
    // Wait for the existing branded splash to finish.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('الخدمات الرئيسية'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('المخزون'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('المخزون'), findsOneWidget);
  });

  testWidgets('the root PIN gate covers pushed routes after backgrounding', (tester) async {
    const pin = '2580';
    final hash = sha256.convert(utf8.encode(pin)).toString();
    SharedPreferences.setMockInitialValues({'app_pin_hash': hash});

    await tester.pumpWidget(const DaftarAlmahalApp());
    // Show the splash first, then the global PIN screen.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), pin);
    await tester.pump();
    await tester.tap(find.text('فتح التطبيق'));
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsNothing);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Center(child: Text('فاتورة تجريبية'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('فاتورة تجريبية'), findsOneWidget);

    // Unfocus the input before simulating Android backgrounding.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);
    expect(find.text('فاتورة تجريبية'), findsNothing);
  });
}
