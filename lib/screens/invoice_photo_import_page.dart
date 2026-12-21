// ignore_for_file: use_build_context_synchronously, deprecated_member_use, prefer_const_constructors
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import '../utils/format.dart';
import '../utils/ocr_text_utils.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

class InvoicePhotoImportPage extends StatefulWidget {
  final String supplierName;
  InvoicePhotoImportPage({super.key, required this.supplierName});

  @override
  State<InvoicePhotoImportPage> createState() => _InvoicePhotoImportPageState();
}

class _InvoiceDraftLine {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController();
  final ocrLineTotal = TextEditingController();
  bool? ocrTotalMatches;
  void dispose() { name.dispose(); quantity.dispose(); unitCost.dispose(); ocrLineTotal.dispose(); }
  Map<String, Object?> toMap() => {
    'product_name': name.text.trim(),
    'quantity': double.tryParse(quantity.text.trim().replaceAll(',', '.')) ?? 0,
    'unit_cost': double.tryParse(unitCost.text.trim().replaceAll(',', '.')) ?? 0,
    'ocr_line_total': double.tryParse(ocrLineTotal.text.trim().replaceAll(',', '.')),
    'ocr_total_matches': ocrTotalMatches,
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

  String _normalizeDigits(String value) => OcrTextUtils.normalizeDigits(value);

  String _extractLabeled(String text, List<String> labels) {
    for (final label in labels) {
      final pattern = RegExp(
        '(?:^|\\n)\\s*(?:$label)\\s*[:：#-]\\s*([^\\r\\n]{2,})',
        caseSensitive: false,
        multiLine: true,
      );
      final match = pattern.firstMatch(text);
      if (match != null) {
        final value = (match.group(1) ?? '').trim().replaceAll(RegExp(r'\s{2,}'), ' ');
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

  void _refreshOcrTotalMatch(_InvoiceDraftLine line) {
    if (line.ocrLineTotal.text.isEmpty) return;
    final quantity = OcrTextUtils.parseLocalizedNumber(line.quantity.text);
    final unitCost = OcrTextUtils.parseLocalizedNumber(line.unitCost.text);
    final lineTotal = OcrTextUtils.parseLocalizedNumber(line.ocrLineTotal.text);
    if (quantity == null || unitCost == null || lineTotal == null || quantity <= 0) {
      line.ocrTotalMatches = null;
    } else {
      final expected = quantity * unitCost;
      line.ocrTotalMatches = (expected - lineTotal).abs() <=
          (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
    }
    if (_lines.any((item) => item.ocrTotalMatches == false)) {
      _error = 'بعض إجماليات الأسطر لا تطابق الكمية × سعر الوحدة. راجع القيم قبل المتابعة.';
    } else if (_error?.startsWith('بعض إجماليات الأسطر') == true) {
      _error = null;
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
    _error = null;
    final parseResult = OcrTextUtils.parseInvoice(normalized);
    final parsedRows = parseResult.rows;
    for (final row in parsedRows) {
      final draft = _InvoiceDraftLine();
      draft.name.text = (row['product_name'] ?? '').toString();
      draft.quantity.text = (row['quantity'] ?? 1).toString();
      draft.unitCost.text = (row['unit_cost'] ?? '').toString();
      if (row['ocr_line_total'] != null) {
        draft.ocrLineTotal.text = row['ocr_line_total'].toString();
      }
      draft.ocrTotalMatches = row['ocr_total_matches'] as bool?;
      _lines.add(draft);
    }
    if (parsedRows.any((row) => row['total_matches_sale_price'] == true)) {
      _error = AppStrings.current('تنبيه: إجمالي بعض الأسطر يطابق الكمية × سعر البيع، وليس سعر الشراء. راجع أعمدة الفاتورة قبل المتابعة.');
    } else if (parsedRows.any((row) => row['ocr_total_matches'] == false)) {
      _error = AppStrings.current('بعض إجماليات الأسطر لا تطابق الكمية × سعر الشراء. راجع القيم قبل المتابعة.');
    } else if (parsedRows.isEmpty && parseResult.rejectCode == 'only_sale_price') {
      _error = AppStrings.current('الفاتورة تحتوي على سعر البيع فقط دون سعر الشراء؛ لم نستورد أي صنف.');
    } else if (parsedRows.isEmpty && parseResult.rejectCode == 'no_purchase_price') {
      _error = AppStrings.current('لم نعثر على عمود سعر الشراء في الفاتورة؛ لن نستنتج سعر الشراء من الإجمالي.');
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
    appBar: AppBar(title: Text(AppStrings.current('استيراد فاتورة من صورة'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 6),
            Text(AppStrings.current('صوّر الفاتورة أو اختر صورة محفوظة. تتم القراءة على الهاتف دون إرسال الصورة إلى خادم خارجي.')),
            SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.camera),
                icon: Icon(Icons.camera_alt_outlined), label: Text(AppStrings.current('تصوير')),
              )),
              SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.gallery),
                icon: Icon(Icons.photo_library_outlined), label: Text(AppStrings.current('من المعرض')),
              )),
            ]),
          ]),
        )),
        if (_image != null) ...[
          SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_image!.path), height: 190, fit: BoxFit.contain)),
        ],
        if (_reading) Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text(AppStrings.current('جارٍ قراءة الفاتورة...'))]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: TextStyle(color: Colors.red)),
        ),
        if (_recognizedText.text.isNotEmpty) ...[
          SizedBox(height: 14),
          Text('بيانات المورد المستخرجة — راجعها قبل تحديث الملف', style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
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
              decoration: InputDecoration(labelText: AppStrings.current(field.$2), border: OutlineInputBorder(), isDense: true),
            ),
          )),
          TextField(
            controller: _invoiceNumber,
            decoration: InputDecoration(labelText: AppStrings.current('رقم الفاتورة المستخرج (قابل للتعديل)'), border: OutlineInputBorder()),
          ),
          SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text('الأصناف المقترحة — راجع كل قيمة', style: TextStyle(fontWeight: FontWeight.bold))),
            TextButton.icon(onPressed: _addLine, icon: Icon(Icons.add), label: Text(AppStrings.current('إضافة صنف'))),
          ]),
          if (_lines.isEmpty) Text(AppStrings.current('لم يتم التعرف على أسطر المنتجات بوضوح. يمكنك إضافتها يدوياً.')),
          ...List.generate(_lines.length, (index) {
            final line = _lines[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('الصنف \${index + 1}', style: TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () => setState(() {
                      _lines.removeAt(index).dispose();
                      if (!_lines.any((item) => item.ocrTotalMatches == false) &&
                          _error?.startsWith('بعض إجماليات الأسطر') == true) {
                        _error = null;
                      }
                    }), icon: Icon(Icons.delete_outline)),
                  ]),
                  TextField(controller: line.name, decoration: InputDecoration(labelText: AppStrings.current('اسم الصنف'), border: OutlineInputBorder())),
                  SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() => _refreshOcrTotalMatch(line)), decoration: InputDecoration(labelText: AppStrings.current('الكمية'), border: OutlineInputBorder()))),
                    SizedBox(width: 8),
                    Expanded(child: TextField(controller: line.unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() => _refreshOcrTotalMatch(line)), decoration: InputDecoration(labelText: AppStrings.current('سعر الوحدة'), border: OutlineInputBorder()))),
                  ]),
                  if (line.ocrLineTotal.text.isNotEmpty) ...[
                    SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'إجمالي السطر المقروء: ${line.ocrLineTotal.text} ${currencyLabel()}',
                        style: TextStyle(
                          color: line.ocrTotalMatches == false ? Colors.red : Colors.green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (line.ocrTotalMatches == false)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('تحقق من الكمية والسعر والإجمالي قبل الحفظ', style: TextStyle(color: Colors.red)),
                      ),
                  ],
                ]),
              ),
            );
          }),
          ExpansionTile(
            title: Text(AppStrings.current('عرض النص الكامل المستخرج')),
            children: [TextField(controller: _recognizedText, minLines: 4, maxLines: 12, decoration: InputDecoration(border: OutlineInputBorder(), hintText: AppStrings.current('النص المقروء من الفاتورة')))],
          ),
          SizedBox(height: 12),
          FilledButton.icon(onPressed: _continue, icon: Icon(Icons.arrow_forward), label: Text(AppStrings.current('مراجعة الفاتورة في نموذج الشراء'))),
        ],
      ],
    ),
  );
}
