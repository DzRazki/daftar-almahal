// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pdf_export/flutter_pdf_export.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_brand.dart';
import 'services/app_locale.dart';
import 'services/expiry_notification_service.dart';
import 'services/pos_backend.dart';
import 'services/pos_runtime.dart';
import 'services/pos_session.dart';
import 'screens/home_screen.dart';
import 'screens/language_selection_screen.dart';
import 'screens/splash_screen.dart';
import 'security/pin_gate.dart';
import 'services/cloud_backup_service.dart';

const supabaseUrl = 'https://kgyfnzmnodgbnywxvyea.supabase.co';
const supabasePublishableKey = 'sb_publishable_OaL9OV5BeFp_NmvPb58Aww_qrQQYETW';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  } catch (_) {
    // Account services must never prevent offline SQLite startup.
  }
  await AppLocale.initialize();
  CloudBackupService.instance.initialize();
  await PosSessionStore.instance.load();
  PosBackend.instance.watchGoogleAccount();
  unawaited(PosBackend.instance
      .reconcileGoogleAccount()
      .then((_) => PosBackend.instance.restoreAuth())
      .then((_) => PosRuntime.startIfSignedIn()));
  runApp(DaftarAlmahalApp(startOnHome: AppLocale.hasChosen));
  unawaited(ExpiryNotificationService.initialize().catchError((_) {}));
  // Download/cache the Arabic font while connectivity is available so later
  // PDF exports are more likely to work offline. Failure is non-fatal.
  unawaited(FontResolver.preload(['دفتر المحل']).catchError((_) {}));
}

class DaftarAlmahalApp extends StatelessWidget {
  /// True when the language was already chosen on an earlier launch.
  final bool startOnHome;
  const DaftarAlmahalApp({super.key, this.startOnHome = false});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF176B57);
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.language,
      builder: (context, language, _) => MaterialApp(
      title: AppBrand.nameArabic,
      debugShowCheckedModeBanner: false,
      // The PIN gate wraps the root Navigator, so it also covers every
      // pushed route (invoices, customers, suppliers, settings, and others).
      builder: (context, child) => PinGate(
        child: SafeArea(
          top: true,
          bottom: true,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      locale: AppLocale.locale,
      supportedLocales: const [Locale('ar'), Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF5F7F6),
          foregroundColor: Color(0xFF163C32),
          centerTitle: false,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF4F7F5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: startOnHome ? const SplashScreen(child: HomeScreen()) : const LanguageSelectionScreen(),
      ),
    );
  }
}
