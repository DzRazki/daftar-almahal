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
      backgroundColor: const Color(0xFF003D2B),
      body: Stack(fit: StackFit.expand, children: [
        Image.asset(
          'assets/images/matjari_supermarket_bg.webp',
          fit: BoxFit.cover,
          alignment: Alignment.center,
          errorBuilder: (_, __, ___) =>
              const ColoredBox(color: Color(0xFF003D2B)),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x99002E22),
                Color(0xB3003828),
                Color(0xF5002B20),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 126,
                    height: 126,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF087044), Color(0xFF003D2B)],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFFFD77D),
                        width: 3,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black45,
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.shopping_cart_rounded,
                      color: Color(0xFFFFD77D),
                      size: 76,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'متجري',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFFD77D),
                      fontSize: 46,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .3,
                      shadows: [
                        Shadow(
                          color: Colors.black87,
                          blurRadius: 12,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'إدارة محلك من هاتفك',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFFF2D6),
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      shadows: [
                        Shadow(color: Colors.black87, blurRadius: 8),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  Container(
                    width: 150,
                    height: 3,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFD77D).withValues(alpha: .30),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: .55,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xFFFFD77D),
                            borderRadius: BorderRadius.all(Radius.circular(8)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
}
