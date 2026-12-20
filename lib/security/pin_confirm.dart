// ignore_for_file: deprecated_member_use, use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_strings.dart';
import 'pin_security.dart';

String _t(String arabic) => AppStrings.current(arabic);

/// Asks for the app PIN before sensitive data operations (backup, restore,
/// PIN change). Returns true when no PIN is configured or the PIN is correct.
/// Shared by the settings and backup screens so the lock-out rules and the
/// translated messages live in one place.
Future<bool> confirmPinForDataProtection(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final stored = prefs.getString('app_pin_hash');
  if (stored == null || stored.isEmpty) return true;

  final now = DateTime.now().millisecondsSinceEpoch;
  final lockedUntil = prefs.getInt('pin_lock_until_ms') ?? 0;
  if (lockedUntil > now) {
    final seconds = ((lockedUntil - now) / 1000).ceil();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppStrings.format(
            'محاولات كثيرة. أعد المحاولة بعد {n} ثانية.', {'n': seconds})),
      ));
    }
    return false;
  }
  if (!context.mounted) return false;

  final controller = TextEditingController();
  final entered = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(_t('تأكيد رمز PIN')),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        obscureText: true,
        decoration: InputDecoration(
          labelText: _t('أدخل رمز PIN للمتابعة'),
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('إلغاء'))),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: Text(_t('تأكيد')),
        ),
      ],
    ),
  );
  controller.dispose();
  if (entered == null) return false;

  if (PinSecurity.verify(entered, stored)) {
    if (PinSecurity.needsUpgrade(stored)) {
      await prefs.setString('app_pin_hash', PinSecurity.createHash(entered));
    }
    await prefs.remove('pin_failed_attempts');
    await prefs.remove('pin_lock_until_ms');
    return true;
  }

  final attempts = (prefs.getInt('pin_failed_attempts') ?? 0) + 1;
  await prefs.setInt('pin_failed_attempts', attempts);
  var lockDuration = 0;
  if (attempts >= 12) {
    lockDuration = 15 * 60;
  } else if (attempts >= 10) {
    lockDuration = 5 * 60;
  } else if (attempts >= 7) {
    lockDuration = 60;
  } else if (attempts >= 5) {
    lockDuration = 30;
  }
  if (lockDuration > 0) {
    await prefs.setInt('pin_lock_until_ms', now + lockDuration * 1000);
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(lockDuration > 0
          ? AppStrings.format(
              'رمز PIN غير صحيح. أوقفنا المحاولات لمدة {n} ثانية.', {'n': lockDuration})
          : _t('رمز PIN غير صحيح.')),
    ));
  }
  return false;
}
