// ignore_for_file: deprecated_member_use
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class InvoiceExcelImportPage extends StatefulWidget {
  final String supplierName;
  const InvoiceExcelImportPage({super.key, required this.supplierName});

  @override
  State<InvoiceExcelImportPage> createState() => _InvoiceExcelImportPageState();
}

class _ExcelInvoiceLine {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController();
  void dispose() { name.dispose(); quantity.dispose(); unitCost.dispose(); }
  Map<String, Object?> toMap() => {
    'product_name': name.text.trim(),
    'quantity': _number(quantity.text),
    'unit_cost': _number(unitCost.text),
  };
}

double _number(String value) =>
    double.tryParse(value.trim().replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

class _InvoiceExcelImportPageState extends State<InvoiceExcelImportPage> {
  final _invoiceNumber = TextEditingController();
  final List<_ExcelInvoiceLine> _lines = [];
  String? _fileName;
  String? _error;
  bool _reading = false;

  String _norm(String value) => value.toLowerCase().trim()
      .replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه').replaceAll(RegExp(r'[\s_\-./]+'), '');

  bool _hasAny(String value, List<String> terms) =>
      terms.any((term) => value.contains(_norm(term)));

  int? _findColumn(List<String> headers, List<String> aliases) {
    for (var i = 0; i < headers.length; i++) {
      if (_hasAny(_norm(headers[i]), aliases)) return i;
    }
    return null;
  }

  String _cellText(List<Data?> row, int? index) {
    if (index == null || index < 0 || index >= row.length) return '';
    return row[index]?.value?.toString().trim() ?? '';
  }

  Future<void> _pickExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'تعذر قراءة الملف. أعد اختياره من الجهاز.');
      return;
    }
    setState(() { _reading = true; _error = null; _fileName = file.name; });
    try {
      final workbook = Excel.decodeBytes(Uint8List.fromList(bytes));
      if (workbook.tables.isEmpty) throw Exception('ملف Excel لا يحتوي على ورقة بيانات.');
      final sheet = workbook.tables.values.first;
      final rows = sheet.rows;
      if (rows.isEmpty) throw Exception('ورقة Excel فارغة.');

      var headerIndex = -1;
      var nameCol = -1;
      var quantityCol = -1;
      var costCol = -1;
      var invoiceNo = '';
      for (var r = 0; r < rows.length && r < 12; r++) {
        final headers = rows[r].map((cell) => cell?.value?.toString() ?? '').toList();
        final n = _findColumn(headers, ['اسم الصنف', 'المنتج', 'الصنف', 'product', 'designation', 'article', 'libelle']);
        final q = _findColumn(headers, ['الكمية', 'quantite', 'quantity', 'qte', 'qty']);
        final p = _findColumn(headers, ['سعر الشراء', 'سعر الوحدة', 'prix achat', 'prix unitaire', 'unit price', 'purchase price', 'cout unitaire']);
        if (n != null && q != null && p != null) {
          headerIndex = r; nameCol = n; quantityCol = q; costCol = p;
          break;
        }
      }
      if (headerIndex < 0) {
        throw Exception('لم أجد عناوين الأعمدة المطلوبة. يجب أن يحتوي أحد الصفوف الأولى على: اسم الصنف، الكمية، سعر الشراء.');
      }

      final numberCol = _findColumn(
        rows[headerIndex].map((cell) => cell?.value?.toString() ?? '').toList(),
        ['رقم الفاتورة', 'numero facture', 'n facture', 'invoice number', 'invoice no'],
      );
      for (var r = 0; r < headerIndex; r++) {
        final rowText = rows[r].map((cell) => cell?.value?.toString() ?? '').join(' ');
        final match = RegExp(r'(?:facture|invoice|فاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9./\-]{2,})', caseSensitive: false).firstMatch(rowText);
        if (match != null) { invoiceNo = match.group(1) ?? ''; break; }
      }
      final parsed = <_ExcelInvoiceLine>[];
      for (var r = headerIndex + 1; r < rows.length; r++) {
        final row = rows[r];
        final name = _cellText(row, nameCol);
        if (name.isEmpty) continue;
        final quantity = _number(_cellText(row, quantityCol));
        final cost = _number(_cellText(row, costCol));
        if (quantity <= 0 || cost < 0) continue;
        final line = _ExcelInvoiceLine();
        line.name.text = name;
        line.quantity.text = quantity.toString();
        line.unitCost.text = cost.toString();
        parsed.add(line);
        if (parsed.length >= 300) break;
      }
      if (parsed.isEmpty) throw Exception('لم أجد أصنافاً صالحة أسفل صف العناوين.');
      for (final line in _lines) { line.dispose(); }
      _lines..clear()..addAll(parsed);
      _invoiceNumber.text = invoiceNo;
      if (numberCol != null && invoiceNo.isEmpty) {
        _invoiceNumber.text = _cellText(rows[headerIndex], numberCol);
      }
      if (mounted) setState(() {});
    } catch (e) {
      for (final line in _lines) { line.dispose(); }
      _lines.clear();
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _addLine() => setState(() => _lines.add(_ExcelInvoiceLine()));

  void _continue() {
    final items = _lines.map((line) => line.toMap()).where((item) =>
      (item['product_name'] as String).isNotEmpty &&
      (item['quantity'] as double) > 0 &&
      (item['unit_cost'] as double) >= 0).toList();
    Navigator.pop(context, <String, Object?>{
      'invoiceNumber': _invoiceNumber.text.trim(),
      'items': items,
      'source': 'excel',
    });
  }

  @override
  void dispose() {
    _invoiceNumber.dispose();
    for (final line in _lines) { line.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد فاتورة من Excel')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('اختر ملف XLSX. يجب أن يحتوي جدول الأصناف على أعمدة اسم الصنف والكمية وسعر الشراء، بالعربية أو الفرنسية أو الإنجليزية.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reading ? null : _pickExcel,
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('اختيار ملف Excel'),
            ),
            if (_fileName != null) Text('الملف: $_fileName', textAlign: TextAlign.center),
          ]),
        )),
        if (_reading) const Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text('جارٍ قراءة ملف Excel...')]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        if (_lines.isNotEmpty) ...[
          const SizedBox(height: 12),
          TextField(controller: _invoiceNumber, decoration: const InputDecoration(labelText: 'رقم الفاتورة (قابل للتعديل)', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('الأصناف المستوردة: \${_lines.length} — راجعها قبل المتابعة', style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton.icon(onPressed: _addLine, icon: const Icon(Icons.add), label: const Text('إضافة')),
          ]),
          ...List.generate(_lines.length, (index) {
            final line = _lines[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('الصنف \${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () => setState(() => _lines.removeAt(index).dispose()), icon: const Icon(Icons.delete_outline)),
                  ]),
                  TextField(controller: line.name, decoration: const InputDecoration(labelText: 'اسم الصنف', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية', border: OutlineInputBorder()))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: line.unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الشراء للوحدة', border: OutlineInputBorder()))),
                  ]),
                ]),
              ),
            );
          }),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _continue, icon: const Icon(Icons.arrow_forward), label: const Text('مراجعة الفاتورة في نموذج الشراء')),
        ],
      ],
    ),
  );
}
