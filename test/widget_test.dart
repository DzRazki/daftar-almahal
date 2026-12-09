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
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(AppBrand.nameArabic), findsNWidgets(2));
    expect(find.text(AppBrand.tagline), findsOneWidget);
  });

  testWidgets('the app asks for PIN again after returning from background', (tester) async {
    const pin = '2580';
    final hash = sha256.convert(utf8.encode(pin)).toString();
    SharedPreferences.setMockInitialValues({'app_pin_hash': hash});

    await tester.pumpWidget(const DaftarAlmahalApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);

    await tester.enterText(find.byType(TextField), pin);
    await tester.tap(find.text('فتح التطبيق'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsNothing);

    // Simulate Android's valid lifecycle sequence:
    // resumed -> inactive -> hidden -> paused -> hidden -> inactive -> resumed.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);
  });
}
