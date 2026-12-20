// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pin_security.dart';

class PinGate extends StatefulWidget {
  const PinGate({super.key, required this.child});
  final Widget child;

  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> with WidgetsBindingObserver {
  Future<String?>? _storedPin;
  bool _unlocked = false;
  bool _checking = false;
  bool _initialSplashComplete = false;
  String _pin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storedPin = _loadPin();
    // Keep the branded splash visible before asking for the PIN.
    Future<void>.delayed(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => _initialSplashComplete = true);
    });
  }

  Future<String?> _readPin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('app_pin_hash');
  }

  String? _cachedPin;

  Future<String?> _loadPin() {
    return _readPin().then((value) {
      _cachedPin = value;
      return value;
    });
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.hidden || state == AppLifecycleState.paused) &&
        _unlocked && mounted) {
      setState(() {
        _unlocked = false;
        _error = null;
        _pin = '';
        // Reload the PIN after settings changes it while the app was open.
        _storedPin = _loadPin();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _storedPin,
      builder: (context, snapshot) {
        // A lifecycle refresh must never replace the root Navigator with a
        // loading screen: doing so disposes every pushed route (including an
        // invoice) before the PIN overlay is shown. Reuse the last known PIN
        // while SharedPreferences is being refreshed.
        final stored = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : _cachedPin;

        if (stored == null &&
            snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final showGate =
            stored != null && !_unlocked && _initialSplashComplete;

        // Keep the root Navigator mounted beneath the gate. Replacing it
        // removes its Overlay and can break routes and text input internals.
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: showGate,
              child: ExcludeSemantics(
                excluding: showGate,
                child: widget.child,
              ),
            ),
            if (showGate)
              Positioned.fill(
                child: _buildPinScreen(stored),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPinScreen(String stored) {
    const digits = <String>[
      '1', '2', '3',
      '4', '5', '6',
      '7', '8', '9',
      'حذف', '0', 'مسح',
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = MediaQuery.sizeOf(context).height < 700;
          final horizontalPadding = compact ? 16.0 : 24.0;
          return Scaffold(
            backgroundColor: const Color(0xFFF5F7F6),
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(horizontalPadding),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: compact ? 48 : 64,
                          color: const Color(0xFF176B57),
                        ),
                        SizedBox(height: compact ? 8 : 18),
                        Text(
                          'دفتر المحل',
                          style: TextStyle(
                            fontSize: compact ? 22 : 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text('أدخل رمز PIN لفتح التطبيق'),
                        SizedBox(height: compact ? 10 : 20),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            vertical: compact ? 10 : 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            List.filled(_pin.length, '●').join('  '),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: compact ? 22 : 25,
                              letterSpacing: 5,
                              color: const Color(0xFF176B57),
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        SizedBox(height: compact ? 10 : 16),
                        GridView.count(
                          crossAxisCount: 3,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: compact ? 7 : 10,
                          crossAxisSpacing: compact ? 7 : 10,
                          childAspectRatio: compact ? 2.0 : 1.55,
                          children: digits.map((digit) {
                            return FilledButton.tonal(
                              onPressed: _checking ? null : () {
                                setState(() {
                                  _error = null;
                                  if (digit == 'حذف') {
                                    if (_pin.isNotEmpty) {
                                      _pin = _pin.substring(0, _pin.length - 1);
                                    }
                                  } else if (digit == 'مسح') {
                                    _pin = '';
                                  } else if (_pin.length < 6) {
                                    _pin += digit;
                                  }
                                });
                              },
                              child: Text(
                                digit == 'حذف'
                                    ? '⌫'
                                    : digit == 'مسح'
                                        ? 'مسح'
                                        : digit,
                                style: TextStyle(fontSize: compact ? 18 : 21),
                              ),
                            );
                          }).toList(),
                        ),
                        SizedBox(height: compact ? 10 : 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _checking ? null : () => _unlock(stored),
                            child: const Text('فتح التطبيق'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _unlock(String stored) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final lockedUntil = prefs.getInt('pin_lock_until_ms') ?? 0;
      if (lockedUntil > now) {
        final seconds = ((lockedUntil - now) / 1000).ceil();
        setState(() {
          _error = 'محاولات كثيرة. أعد المحاولة بعد $seconds ثانية.';
          _pin = '';
        });
        return;
      }

      if (PinSecurity.verify(_pin, stored)) {
        if (PinSecurity.needsUpgrade(stored)) {
          await prefs.setString('app_pin_hash', PinSecurity.createHash(_pin));
        }
        await prefs.remove('pin_failed_attempts');
        await prefs.remove('pin_lock_until_ms');
        if (!mounted) return;
        setState(() {
          _unlocked = true;
          _error = null;
          _pin = '';
        });
      } else {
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
          await prefs.setInt(
            'pin_lock_until_ms',
            now + lockDuration * 1000,
          );
        }
        if (!mounted) return;
        setState(() {
          _error = lockDuration > 0
              ? 'رمز PIN غير صحيح. تم إيقاف المحاولات لمدة $lockDuration ثانية.'
              : 'رمز PIN غير صحيح';
          _pin = '';
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }
}
