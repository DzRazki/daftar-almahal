// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class BarcodeScannerPage extends StatefulWidget {
  final bool continuous;
  const BarcodeScannerPage({super.key, this.continuous = false});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  bool _completed = false;
  bool _armed = true;
  final List<String> _scanned = [];

  void _onDetect(BarcodeCapture capture) {
    if (_completed) return;
    String? value;
    for (final barcode in capture.barcodes) {
      final candidate = barcode.rawValue?.trim();
      if (candidate != null && candidate.isNotEmpty) {
        value = candidate;
        break;
      }
    }
    if (value == null) {
      if (widget.continuous) _armed = true;
      return;
    }
    if (widget.continuous) {
      if (!_armed) return;
      _armed = false;
      setState(() => _scanned.add(value!));
      return;
    }
    _completed = true;
    Navigator.pop(context, value);
  }

  void _finish() {
    _completed = true;
    Navigator.pop(context, _scanned);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.continuous ? AppStrings.current('مسح منتجات الفاتورة') : AppStrings.current('مسح الباركود')),
      actions: widget.continuous
          ? [TextButton(onPressed: _finish, child: Text('${AppStrings.current('إنهاء')} (${_scanned.length})', style: const TextStyle(color: Colors.white)))]
          : null,
    ),
    body: Stack(children: [
      MobileScanner(onDetect: _onDetect),
      Center(child: Container(
        width: 280,
        height: 150,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.greenAccent, width: 3),
          borderRadius: BorderRadius.circular(16),
        ),
      )),
      Positioned(
        left: 20,
        right: 20,
        bottom: 36,
        child: Text(
          widget.continuous
              ? (_armed
                  ? '${AppStrings.current('وجّه الكاميرا نحو كل منتج. أزل الباركود من أمام الكاميرا بين كل مسحة. تم مسح')} ${_scanned.length} ${AppStrings.current('منتج')}'
                  : AppStrings.current('تم تسجيل المسحة. أبعد الباركود قليلاً لتجهيز المسحة التالية.'))
              : AppStrings.current('وجّه الكاميرا نحو الباركود حتى يتم التقاطه تلقائياً'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, shadows: [Shadow(color: Colors.black87, blurRadius: 8)]),
        ),
      ),
    ]),
  );
}
