// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daftar_almahal/app_brand.dart';
import 'package:daftar_almahal/main.dart';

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
    // The branded splash is intentionally shown before the PIN gate/home.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text(AppBrand.nameArabic), findsOneWidget);
    // Dashboard sections are below the hero and built lazily as the user scrolls.
    // Scroll them into the viewport before asserting that they are rendered.
    await tester.scrollUntilVisible(
      find.text('الخدمات الرئيسية'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('الخدمات الرئيسية'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('المخزون'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('المخزون'), findsOneWidget);
  });

  testWidgets('the app asks for PIN again after returning from background', (tester) async {
    const pin = '2580';
    final hash = sha256.convert(utf8.encode(pin)).toString();
    SharedPreferences.setMockInitialValues({'app_pin_hash': hash});

    await tester.pumpWidget(const DaftarAlmahalApp());
    // Wait for the splash screen to hand off to the PIN gate.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);

    await tester.enterText(find.byType(TextField), pin);
    await tester.tap(find.text('فتح التطبيق'));
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsNothing);

    // Simulate Android's valid lifecycle sequence:
    // resumed -> inactive -> hidden -> paused -> hidden -> inactive -> resumed.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);
  });
}
