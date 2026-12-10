// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.child});
  final Widget child;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _showApp = false;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => _showApp = true);
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showApp) return widget.child;
    return Scaffold(
      backgroundColor: const Color(0xFF003D29),
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/images/matjari_supermarket_bg.webp', fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF003D29))),
        ColoredBox(color: const Color(0xFF003D29).withValues(alpha: .24)),
        SafeArea(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 116, height: 116,
            decoration: BoxDecoration(color: const Color(0xFF003D29).withValues(alpha: .88),
              shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFD77D), width: 3),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 8))]),
            child: const Icon(Icons.shopping_cart_rounded, color: Color(0xFFFFD77D), size: 68)),
          const SizedBox(height: 18),
          const Text('متجري', style: TextStyle(color: Color(0xFFFFD77D), fontSize: 42,
            fontWeight: FontWeight.w900, shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
          const SizedBox(height: 7),
          const Text('إدارة محلك من هاتفك', style: TextStyle(color: Colors.white,
            fontSize: 17, fontWeight: FontWeight.w700, shadows: [Shadow(color: Colors.black87, blurRadius: 6)])),
          const SizedBox(height: 28),
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(
            strokeWidth: 2.5, color: Color(0xFFFFD77D))),
        ]))),
      ]),
    );
  }
}
