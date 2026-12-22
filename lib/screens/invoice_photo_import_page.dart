// ignore_for_file: use_build_context_synchronously, deprecated_member_use, prefer_const_constructors
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import '../utils/format.dart';
import '../utils/invoice_dates.dart';
import '../utils/ocr_image_prep.dart';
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
    'quantity': OcrTextUtils.parseLocalizedNumber(quantity.text) ?? 0,
    'unit_cost': OcrTextUtils.parseLocalizedNumber(unitCost.text) ?? 0,
    'ocr_line_total': OcrTextUtils.parseLocalizedNumber(ocrLineTotal.text),
    'ocr_total_matches': ocrTotalMatches,
  };
}

class _InvoicePhotoImportPageState extends State<InvoicePhotoImportPage> {
  final _picker = ImagePicker();
  final _invoiceNumber = TextEditingController();
  final _invoiceDate = TextEditingController();
  final _recognizedText = TextEditingController();
  final List<_InvoiceDraftLine> _lines = [];
  XFile? _image;
  bool _reading = false;
  String? _error;
  String _normalizeDigits(String value) => OcrTextUtils.normalizeDigits(value);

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

  DateTime? _extractInvoiceDate(String text) {
    final normalized = _normalizeDigits(text);
    final match = RegExp(r'(?:date\s*(?:de\s*)?facture|invoice\s*date|تاريخ\s*الفاتورة|تاريخ)\s*[:：-]?\s*(\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{4})', caseSensitive: false).firstMatch(normalized);
    if (match == null) return null;
    final raw = match.group(1)!;
    final parts = raw.split(RegExp(r'[-/.]')).map(int.tryParse).toList();
    if (parts.length != 3 || parts.any((part) => part == null)) return null;
    final iso = RegExp(r'^\d{4}').hasMatch(raw);
    final year = iso ? parts[0]! : parts[2]!;
    final month = parts[1]!;
    final day = iso ? parts[2]! : parts[0]!;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) return null;
    return date;
  }

  Map<String, String> _nameFixes = const <String, String>{};

  void _parseRecognizedText(String text) {
    _invoiceNumber.clear();
    _invoiceDate.clear();
    final normalized = _normalizeDigits(text);
    final numberMatch = RegExp(
      r'(?:facture|invoice|فاتورة|رقم\s*الفاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9][A-Z0-9./\-]{2,})',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (numberMatch != null) _invoiceNumber.text = numberMatch.group(1) ?? '';
    final invoiceDate = _extractInvoiceDate(normalized) ?? findInvoiceDateInText(normalized);
    if (invoiceDate != null) {
      _invoiceDate.text = invoiceDate.year.toString().padLeft(4, '0') + '-' +
          invoiceDate.month.toString().padLeft(2, '0') + '-' +
          invoiceDate.day.toString().padLeft(2, '0');
    }

    for (final line in _lines) { line.dispose(); }
    _lines.clear();
    _error = null;
    final parseResult = OcrTextUtils.parseInvoice(normalized);
    final parsedRows = parseResult.rows;
    for (final row in parsedRows) {
      final draft = _InvoiceDraftLine();
      draft.name.text = _nameFixes[OcrTextUtils.nameFixKey(row)] ?? (row['product_name'] ?? '').toString();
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
    } else if (parsedRows.any((row) => (row['warnings'] as List?)?.contains('quantity_inferred') == true)) {
      _error = AppStrings.current('تنبيه: لم تُقرأ كمية بعض الأسطر من الصورة، فحُسبت من الإجمالي ÷ سعر الشراء. راجع الكميات قبل المتابعة.');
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
      // Fix EXIF rotation, size and colour first: the raw phone photo is often
      // sideways for Tesseract, which is the main cause of unreadable rows.
      final preparedPath = await OcrImagePrep.prepare(picked.path);
      // Several attempts: the first that yields item rows wins. A bordered
      // table with a coloured header is read very differently by each page
      // segmentation mode, so one mode alone often returns the totals but no
      // item rows.
      // First attempt: table borders erased (Tesseract skips the rows of a
      // bordered table otherwise). Later attempts only run when the rows do
      // not add up (quantity × price = total).
      final gridFreePath = await OcrImagePrep.prepareWithoutGrid(preparedPath);
      var text = await _ocr(gridFreePath, '6');
      var best = text;
      var bestScore = _readScore(text);
      if (bestScore < 4) {
        final binaryPath = await OcrImagePrep.prepareBinarized(preparedPath);
        final attempts = <List<String>>[
          [gridFreePath, '4'],
          [preparedPath, '6'],
          [binaryPath, '6'],
          [preparedPath, '4'],
        ];
        for (final attempt in attempts) {
          final candidate = await _ocr(attempt[0], attempt[1]);
          final score = _readScore(candidate);
          if (score > bestScore) {
            best = candidate;
            bestScore = score;
          }
          if (bestScore >= 4) break;
        }
      }
      text = best;
      // A name read as Latin garbage ("as 5 ji") is re-read by an Arabic-only
      // pass, which does not let the French/English models hijack Arabic words.
      _nameFixes = const <String, String>{};
      if (OcrTextUtils.parseInvoice(_normalizeDigits(text)).rows
          .any((row) => OcrTextUtils.isGarbledName('${row['product_name']}'))) {
        final arabicOnly = await _ocr(gridFreePath, '6', language: 'ara_best');
        _nameFixes = OcrTextUtils.arabicNameFixes(text, arabicOnly);
      }
      if (!mounted) return;
      _recognizedText.text = text;
      _parseRecognizedText(text);
      if (text.trim().isEmpty) _error = AppStrings.current('لم نتمكن من قراءة النص. جرّب صورة أوضح وبإضاءة جيدة.');
    } catch (e) {
      if (!mounted) return;
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  /// How good an OCR text is: a row whose total matches quantity × price is
  /// worth 2, any other row 1.
  int _readScore(String text) {
    final rows = OcrTextUtils.parseInvoice(_normalizeDigits(text)).rows;
    return rows.fold<int>(0, (sum, row) => sum + (row['ocr_total_matches'] == true ? 2 : 1));
  }

  Future<String> _ocr(String path, String pageSegMode, {String language = 'ara_best+fra+eng'}) => TesseractOcr.extractText(
        path,
        config: OCRConfig(
          language: language,
          engine: OCREngine.tesseract,
          // PSM 6 (one uniform block) keeps every table row on one line; the
          // default automatic mode splits a bordered table into cells.
          options: {'preserve_interword_spaces': '1', 'tessedit_pageseg_mode': pageSegMode},
        ),
      );

  void _addLine() => setState(() => _lines.add(_InvoiceDraftLine()));

  void _continue() {
    final items = _lines.map((line) => line.toMap()).where((line) =>
      (line['product_name'] as String).isNotEmpty &&
      (line['quantity'] as double) > 0 &&
      (line['unit_cost'] as double) >= 0).toList();
    if (items.isEmpty) {
      setState(() => _error = AppStrings.current('أضف صنفاً واحداً على الأقل مع كمية وسعر شراء صحيحين.'));
      return;
    }
    Navigator.pop(context, <String, Object?>{
      'invoiceNumber': _invoiceNumber.text.trim(),
      'invoiceDate': DateTime.tryParse(_invoiceDate.text.trim())?.toIso8601String(),
      'items': items,
      'recognizedText': _recognizedText.text,
    });
  }

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _invoiceDate.dispose();
    _recognizedText.dispose();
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
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_image!.path), height: 210, fit: BoxFit.contain)),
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
          TextField(controller: _invoiceNumber, decoration: InputDecoration(labelText: AppStrings.current('رقم الفاتورة المستخرج (قابل للتعديل)'), border: OutlineInputBorder())),
          SizedBox(height: 10),
          TextField(
            controller: _invoiceDate,
            keyboardType: TextInputType.datetime,
            decoration: InputDecoration(labelText: AppStrings.current('تاريخ الفاتورة المستخرج (YYYY-MM-DD قابل للتعديل)'), border: OutlineInputBorder()),
          ),
          SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(AppStrings.current('الأصناف المقترحة — راجع كل قيمة'), style: TextStyle(fontWeight: FontWeight.bold))),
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
                    Expanded(child: Text('الصنف ' + (index + 1).toString(), style: TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () => setState(() {
                      _lines.removeAt(index).dispose();
                      if (!_lines.any((item) => item.ocrTotalMatches == false) && _error?.startsWith('بعض إجماليات الأسطر') == true) _error = null;
                    }), icon: Icon(Icons.delete_outline)),
                  ]),
                  TextField(controller: line.name, decoration: InputDecoration(labelText: AppStrings.current('اسم الصنف'), border: OutlineInputBorder())),
                  SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() => _refreshOcrTotalMatch(line)), decoration: InputDecoration(labelText: AppStrings.current('الكمية'), border: OutlineInputBorder()))),
                    SizedBox(width: 8),
                    Expanded(child: TextField(controller: line.unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() => _refreshOcrTotalMatch(line)), decoration: InputDecoration(labelText: AppStrings.current('سعر الشراء للوحدة'), border: OutlineInputBorder()))),
                  ]),
                  if (line.ocrLineTotal.text.isNotEmpty) ...[
                    SizedBox(height: 6),
                    Align(alignment: Alignment.centerRight, child: Text(
                      AppStrings.current('إجمالي السطر المقروء') + ': ' + line.ocrLineTotal.text + ' ' + currencyLabel(),
                      style: TextStyle(color: line.ocrTotalMatches == false ? Colors.red : Colors.green, fontWeight: FontWeight.w600),
                    )),
                    if (line.ocrTotalMatches == false) Align(alignment: Alignment.centerRight, child: Text(AppStrings.current('تحقق من الكمية والسعر والإجمالي قبل الحفظ'), style: TextStyle(color: Colors.red))),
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
          FilledButton.icon(onPressed: _reading ? null : _continue, icon: Icon(Icons.arrow_forward), label: Text(AppStrings.current('مراجعة الفاتورة في نموذج الشراء'))),
        ],
      ],
    ),
  );
}
