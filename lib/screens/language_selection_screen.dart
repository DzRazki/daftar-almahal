// Flutter 3.50 marks the umbrella material import deprecated; the app's
// existing Material widgets remain supported during the SDK migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_locale.dart';
import 'home_screen.dart';
import 'splash_screen.dart';

class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({super.key});

  @override
  State<LanguageSelectionScreen> createState() => _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  String _selected = AppLocale.language.value == 'system'
      ? 'ar'
      : AppLocale.language.value;
  bool _starting = false;

  Future<void> _continue() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await AppLocale.setLanguage(_selected);
      if (!mounted) return;
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_starting && AppLocale.language.value == _selected) {
      return const SplashScreen(child: HomeScreen());
    }

    const gold = Color(0xFFFFD36F);
    const green = Color(0xFF003D2B);
    final choices = <({String code, String name, String nativeName, String sample})>[
      (code: 'ar', name: 'العربية', nativeName: 'العربية', sample: 'إدارة متجرك بسهولة'),
      (code: 'fr', name: 'Français', nativeName: 'Français', sample: 'Gérez votre magasin facilement'),
      (code: 'en', name: 'English', nativeName: 'English', sample: 'Manage your store with ease'),
    ];

    return Scaffold(
      backgroundColor: green,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 86,
                    height: 86,
                    decoration: BoxDecoration(
                      color: const Color(0xFF07583C),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: gold, width: 1.5),
                    ),
                    child: const Icon(Icons.shopping_cart_rounded, color: gold, size: 44),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'متجري',
                    style: TextStyle(color: gold, fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'اختر لغة التطبيق',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Choose your language  •  Choisissez votre langue',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 28),
                  for (final choice in choices) ...[
                    _LanguageChoice(
                      name: choice.name,
                      nativeName: choice.nativeName,
                      sample: choice.sample,
                      selected: _selected == choice.code,
                      onTap: () => setState(() => _selected = choice.code),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      onPressed: _starting ? null : _continue,
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: green,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _starting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: green),
                            )
                          : const Text(
                              'متابعة  •  Continue',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguageChoice extends StatelessWidget {
  const _LanguageChoice({
    required this.name,
    required this.nativeName,
    required this.sample,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String nativeName;
  final String sample;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFFFD36F);
    return Material(
      color: selected ? const Color(0xFF145A43) : const Color(0xFF064532),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: selected ? gold : Colors.white24, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? gold : Colors.white70,
                size: 24,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 3),
                    Text(sample, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle, color: gold, size: 21),
            ],
          ),
        ),
      ),
    );
  }
}
