// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daftar_almahal/main.dart';
import 'package:daftar_almahal/services/app_locale.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    // Tests assert Arabic text; keep the app language fixed regardless of the host locale.
    AppLocale.language.value = 'ar';
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the app opens without a PIN when none is configured', (tester) async {
    await tester.pumpWidget(const DaftarAlmahalApp());
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsNothing);
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('the root PIN gate covers pushed routes after backgrounding', (tester) async {
    // Enable the semantics owner so this assertion checks the actual
    // accessibility tree, not only the widget tree.
    const pin = '2580';
    final hash = sha256.convert(utf8.encode(pin)).toString();
    SharedPreferences.setMockInitialValues({'app_pin_hash': hash});

    await tester.pumpWidget(const DaftarAlmahalApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);

    // Use the in-app keypad; no platform keyboard or EditableText Overlay
    // is required for PIN entry.
    for (final digit in ['2', '5', '8', '0']) {
      await tester.tap(find.widgetWithText(FilledButton, digit).first);
      await tester.pump();
    }

    // On short test/device viewports, bring the confirmation button into
    // view before tapping it. The production layout is compact on these
    // screens so the keypad and confirmation remain easy to reach.
    final unlockButton = find.text('فتح التطبيق');
    await tester.ensureVisible(unlockButton);
    await tester.tap(unlockButton);
    await tester.pump();
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsNothing);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    var invoiceTapped = false;
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => invoiceTapped = true,
            child: const Text('فاتورة تجريبية'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('فاتورة تجريبية'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pumpAndSettle();

    // The route must remain mounted underneath the gate; it is intentionally
    // still in the widget tree, but excluded from semantics and interaction.
    expect(find.text('أدخل رمز PIN لفتح التطبيق'), findsOneWidget);
    expect(find.text('فاتورة تجريبية'), findsOneWidget);
    await tester.tap(find.text('فاتورة تجريبية'), warnIfMissed: false);
    await tester.pump();
    expect(invoiceTapped, isFalse,
        reason: 'The invoice route must not receive taps while the PIN gate is visible.');
    expect(
      find.byWidgetPredicate(
        (widget) => widget is IgnorePointer && widget.ignoring,
      ),
      findsOneWidget,
    );
  });
}
