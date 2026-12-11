// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:ui' show ImageFilter;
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
    const asset = 'assets/images/matjari_splash.png';
    return Scaffold(
      backgroundColor: const Color(0xFF003D2B),
      body: SizedBox.expand(
        child: Stack(fit: StackFit.expand, children: [
          // Background: the same picture stretched over the whole screen and
          // blurred, so any aspect ratio (tall phones, tablets) is filled.
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Image.asset(
              asset,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: Color(0xFF003D2B)),
            ),
          ),
          const ColoredBox(color: Color(0x66002D20)),
          // Foreground: the full picture, never cropped, centred, with soft
          // top and bottom edges that melt into the blurred background.
          Center(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00FFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x00FFFFFF),
                ],
                stops: [0, .07, .93, 1],
              ).createShader(rect),
              child: Image.asset(
                asset,
                fit: BoxFit.contain,
                width: double.infinity,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
