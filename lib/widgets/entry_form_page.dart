// ignore_for_file: deprecated_member_use

import '../services/app_locale.dart';
import 'package:flutter/material.dart';

class EntryFormPage extends StatefulWidget {
  const EntryFormPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.fields,
    required this.onSave,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> fields;
  final Future<bool> Function() onSave;

  @override
  State<EntryFormPage> createState() => _EntryFormPageState();
}

class _EntryFormPageState extends State<EntryFormPage> {
  bool _saving = false;

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave();
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى التحقق من البيانات المطلوبة')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الحفظ: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(valueListenable: AppLocale.language, builder: (context, language, _) => _buildLocalized(context));
Widget _buildLocalized(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF3F5F2),
    appBar: AppBar(
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w900)),
      backgroundColor: const Color(0xFF064B3B),
      foregroundColor: Colors.white,
    ),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF07563F), Color(0xFF0B7654)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: Colors.white.withValues(alpha: .16),
              child: Icon(widget.icon, color: const Color(0xFFFFD16D), size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(widget.subtitle,
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700))),
          ]),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 14, offset: const Offset(0, 5))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...widget.fields.expand((field) => [field, const SizedBox(height: 14)]),
              const SizedBox(height: 8),
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_outline),
                  label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ البيانات', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF08764F),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _saving ? null : () => Navigator.pop(context, false),
                child: const Text('إلغاء'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
