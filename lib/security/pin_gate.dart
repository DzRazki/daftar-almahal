// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinGate extends StatefulWidget {
  const PinGate({super.key, required this.child});
  final Widget child;

  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> with WidgetsBindingObserver {
  final _pin = TextEditingController();
  Future<String?>? _storedPin;
  bool _unlocked = false;
  bool _initialSplashComplete = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storedPin = _readPin();
    // Keep the existing branded splash visible before asking for the PIN.
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _initialSplashComplete = true);
    });
  }

  Future<String?> _readPin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('app_pin_hash');
  }

  String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

  void _hideKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lock only when the app actually moves to the background. "inactive"
    // can be triggered by temporary system UI such as permission dialogs.
    if (state == AppLifecycleState.paused && _unlocked && mounted) {
      _hideKeyboard();
      setState(() {
        _unlocked = false;
        _error = null;
        _pin.clear();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _storedPin,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final stored = snapshot.data;
        if (stored == null || _unlocked || !_initialSplashComplete) {
          return widget.child;
        }
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.lock_outline, size: 64, color: Color(0xFF176B57)),
                    const SizedBox(height: 18),
                    const Text('دفتر المحل', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    const Text('أدخل رمز PIN لفتح التطبيق'),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _pin,
                      autofocus: true,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: '••••',
                        errorText: _error,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _unlock(stored),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _unlock(stored),
                        child: const Text('فتح التطبيق'),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _unlock(String stored) {
    if (_hash(_pin.text) == stored) {
      _hideKeyboard();
      setState(() {
        _unlocked = true;
        _error = null;
      });
    } else {
      _hideKeyboard();
      setState(() {
        _error = 'رمز PIN غير صحيح';
        _pin.clear();
      });
    }
  }
}
