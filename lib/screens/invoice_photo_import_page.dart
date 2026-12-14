// ignore_for_file: use_build_context_synchronously, deprecated_member_use, prefer_const_constructors
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

class InvoicePhotoImportPage extends StatefulWidget {
  final String supplierName;
  const InvoicePhotoImportPage({super.key, required this.supplierName});

  @override
  State<InvoicePhotoImportPage> createState() => _InvoicePhotoImportPageState();
}

class _InvoiceDraftLine {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController();
  void dispose() { name.dispose(); quantity.dispose(); unitCost.dispose(); }
  Map<String, Object?> toMap() => {
    'product_name': name.text.trim(),
    'quantity': double.tryParse(quantity.text.trim().replaceAll(',', '.')) ?? 0,
    'unit_cost': double.tryParse(unitCost.text.trim().replaceAll(',', '.')) ?? 0,
  };
}

class _InvoicePhotoImportPageState extends State<InvoicePhotoImportPage> {
  final _picker = ImagePicker();
  final _invoiceNumber = TextEditingController();
  final _recognizedText = TextEditingController();
  final _supplierFields = <String, TextEditingController>{
    'name': TextEditingController(),
    'phone': TextEditingController(),
    'address': TextEditingController(),
    'email': TextEditingController(),
    'nif': TextEditingController(),
    'rc': TextEditingController(),
    'nis': TextEditingController(),
  };
  final List<_InvoiceDraftLine> _lines = [];
  XFile? _image;
  bool _reading = false;
  String? _error;

  String _normalizeDigits(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  double? _parseNumber(String value) {
    final normalized = _normalizeDigits(value).replaceAll(' ', '').replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  bool _isSummaryLine(String line) {
    final value = line.toLowerCase();
    return value.contains('total') || value.contains('sous-total') ||
        value.contains('tva') || value.contains('taxe') ||
        value.contains('المجموع') || value.contains('الإجمالي') ||
        value.contains('المبلغ') || value.contains('الضريبة') ||
        value.contains('net à payer') || value.contains('reste');
  }

  String _extractLabeled(String text, List<String> labels) {
    for (final label in labels) {
      final pattern = RegExp(
        '(?:^|\\n)\\s*(?:$label)\\s*[:：#-]\\s*([^\\r\\n]{2,})',
        caseSensitive: false,
        multiLine: true,
      );
      final match = pattern.firstMatch(text);
      if (match != null) {
        final value = (match.group(1) ?? '').trim().replaceAll(RegExp(r'\\s{2,}'), ' ');
        if (value.isNotEmpty) return value;
      }
    }
    return '';
  }

  void _parseSupplierDetails(String text) {
    final normalized = _normalizeDigits(text);
    final fields = <String, List<String>>{
      'name': [r'Fournisseur', r'Raison sociale', r'Nom société', r'الشركة', r'اسم المورد', r'المورد'],
      'phone': [r'T[ée]l(?:éphone)?', r'Phone', r'Mobile', r'GSM', r'الهاتف', r'رقم الهاتف'],
      'address': [r'Adresse', r'Address', r'العنوان'],
      'email': [r'E-?mail', r'البريد الإلكتروني'],
      'nif': [r'NIF', r'رقم التعريف الجبائي'],
      'rc': [r'RC', r'Registre du commerce', r'السجل التجاري'],
      'nis': [r'NIS'],
    };
    for (final entry in fields.entries) {
      final value = _extractLabeled(normalized, entry.value);
      if (value.isNotEmpty) _supplierFields[entry.key]!.text = value;
    }
  }

  void _parseRecognizedText(String text) {
    _invoiceNumber.clear();
    _parseSupplierDetails(text);
    final normalized = _normalizeDigits(text);
    final numberMatch = RegExp(
      r'(?:facture|invoice|فاتورة|رقم\s*الفاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9][A-Z0-9./\-]{2,})',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (numberMatch != null) _invoiceNumber.text = numberMatch.group(1) ?? '';

    for (final line in _lines) { line.dispose(); }
    _lines.clear();
    final numberPattern = RegExp(r'\d+(?:[.,]\d{1,3})?');
    for (final rawLine in normalized.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.length < 4 || _isSummaryLine(trimmed)) continue;
      final matches = numberPattern.allMatches(trimmed).toList();
      if (matches.length < 2) continue;
      final values = matches.map((m) => _parseNumber(m.group(0) ?? '')).whereType<double>().toList();
      if (values.length < 2) continue;
      final name = trimmed.replaceAll(numberPattern, ' ').replaceAll(RegExp(r'[|:;•*]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.length < 2 || RegExp(r'^[-./\s]+$').hasMatch(name)) continue;
      // Typical layout: item, quantity, unit price, line total.
      // Values are suggestions only and remain editable by the user.
      final quantity = values.first;
      final unitCost = values[1];
      if (quantity <= 0 || unitCost < 0) continue;
      final draft = _InvoiceDraftLine();
      draft.name.text = name;
      draft.quantity.text = quantity.toString();
      draft.unitCost.text = unitCost.toString();
      _lines.add(draft);
      if (_lines.length >= 30) break;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 95);
    if (picked == null || !mounted) return;
    setState(() { _image = picked; _reading = true; _error = null; });
    try {
      final text = await TesseractOcr.extractText(
        picked.path,
        config: OCRConfig(
          language: 'ara+fra+eng',
          engine: OCREngine.tesseract,
          options: {'preserve_interword_spaces': '1'},
        ),
      );
      if (!mounted) return;
      _recognizedText.text = text;
      _parseRecognizedText(text);
      if (text.trim().isEmpty) _error = 'لم نتمكن من قراءة النص. جرّب صورة أوضح وبإضاءة جيدة.';
    } catch (e) {
      if (!mounted) return;
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _addLine() => setState(() => _lines.add(_InvoiceDraftLine()));

  void _continue() {
    final items = _lines.map((line) => line.toMap()).where((line) =>
      (line['product_name'] as String).isNotEmpty &&
      (line['quantity'] as double) > 0 &&
      (line['unit_cost'] as double) >= 0).toList();
    Navigator.pop(context, <String, Object?>{
      'invoiceNumber': _invoiceNumber.text.trim(),
      'items': items,
      'recognizedText': _recognizedText.text,
      'supplierFields': _supplierFields.map((key, value) => MapEntry(key, value.text.trim())),
    });
  }

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _recognizedText.dispose();
    for (final controller in _supplierFields.values) { controller.dispose(); }
    for (final line in _lines) { line.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد فاتورة من صورة')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text('صوّر الفاتورة أو اختر صورة محفوظة. تتم القراءة على الهاتف دون إرسال الصورة إلى خادم خارجي.'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined), label: const Text('تصوير'),
              )),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined), label: const Text('من المعرض'),
              )),
            ]),
          ]),
        )),
        if (_image != null) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_image!.path), height: 190, fit: BoxFit.contain)),
        ],
        if (_reading) const Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text('جارٍ قراءة الفاتورة...')]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        if (_recognizedText.text.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('بيانات المورد المستخرجة — راجعها قبل تحديث الملف', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...[
            ('name', 'اسم المورد'),
            ('phone', 'رقم الهاتف'),
            ('address', 'العنوان'),
            ('email', 'البريد الإلكتروني'),
            ('nif', 'الرقم الجبائي NIF'),
            ('rc', 'السجل التجاري RC'),
            ('nis', 'NIS'),
          ].map((field) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _supplierFields[field.$1],
              maxLines: field.$1 == 'address' ? 2 : 1,
              decoration: InputDecoration(labelText: field.$2, border: const OutlineInputBorder(), isDense: true),
            ),
          )),
          TextField(
            controller: _invoiceNumber,
            decoration: const InputDecoration(labelText: 'رقم الفاتورة المستخرج (قابل للتعديل)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(child: Text('الأصناف المقترحة — راجع كل قيمة', style: TextStyle(fontWeight: FontWeight.bold))),
            TextButton.icon(onPressed: _addLine, icon: const Icon(Icons.add), label: const Text('إضافة صنف')),
          ]),
          if (_lines.isEmpty) const Text('لم يتم التعرف على أسطر المنتجات بوضوح. يمكنك إضافتها يدوياً.'),
          ...List.generate(_lines.length, (index) {
            final line = _lines[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('الصنف \${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () => setState(() { _lines.removeAt(index).dispose(); }), icon: const Icon(Icons.delete_outline)),
                  ]),
                  TextField(controller: line.name, decoration: const InputDecoration(labelText: 'اسم الصنف', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية', border: OutlineInputBorder()))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: line.unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الوحدة', border: OutlineInputBorder()))),
                  ]),
                ]),
              ),
            );
          }),
          ExpansionTile(
            title: const Text('عرض النص الكامل المستخرج'),
            children: [TextField(controller: _recognizedText, minLines: 4, maxLines: 12, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'النص المقروء من الفاتورة'))],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _continue, icon: const Icon(Icons.arrow_forward), label: const Text('مراجعة الفاتورة في نموذج الشراء')),
        ],
      ],
    ),
  );
}
