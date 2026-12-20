// ignore_for_file: deprecated_member_use
import 'dart:typed_data';

import 'package:excel_community/excel_community.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import '../utils/format.dart';

class InvoiceExcelImportPage extends StatefulWidget {
  final String supplierName;
  InvoiceExcelImportPage({super.key, required this.supplierName});

  @override
  State<InvoiceExcelImportPage> createState() => _InvoiceExcelImportPageState();
}

double _number(String value) {
  var text = value.trim()
      .replaceAll('\u00A0', '')
      .replaceAll('\u202F', '')
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'(dzd|da|دج)', caseSensitive: false), '');
  if (text.isEmpty) return 0;

  final comma = text.lastIndexOf(',');
  final dot = text.lastIndexOf('.');
  if (comma >= 0 && dot >= 0) {
    text = comma > dot
        ? text.replaceAll('.', '').replaceAll(',', '.')
        : text.replaceAll(',', '');
  } else if (comma >= 0) {
    final decimals = text.length - comma - 1;
    text = decimals == 1 || decimals == 2
        ? text.replaceAll(',', '.')
        : text.replaceAll(',', '');
  } else if (dot >= 0) {
    final decimals = text.length - dot - 1;
    if (decimals == 3 &&
        RegExp(r'^\\d{1,3}(?:\\.\\d{3})+

class _InvoiceExcelImportPageState extends State<InvoiceExcelImportPage> {
  String? _fileName;
  String? _error;
  bool _reading = false;
  final List<Map<String, Object?>> _invoices = [];

  String _norm(String value) => value.toLowerCase().trim()
      .replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('é', 'e').replaceAll('è', 'e').replaceAll('ê', 'e')
      .replaceAll('à', 'a').replaceAll('â', 'a')
      .replaceAll('ù', 'u').replaceAll('û', 'u')
      .replaceAll('ô', 'o').replaceAll('î', 'i').replaceAll('ï', 'i')
      .replaceAll(RegExp(r'[\s_\-./]+'), '');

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

  Map<String, Object?>? _parseSheet(String sheetName, Sheet sheet) {
    final rows = sheet.rows;
    if (rows.isEmpty) return null;
    var headerIndex = -1;
    var nameCol = -1;
    var quantityCol = -1;
    var costCol = -1;
    for (var r = 0; r < rows.length && r < 15; r++) {
      final headers = rows[r].map((cell) => cell?.value?.toString() ?? '').toList();
      final n = _findColumn(headers, ['اسم الصنف', 'المنتج', 'الصنف', 'product', 'designation', 'article', 'libelle']);
      final q = _findColumn(headers, ['الكمية', 'quantite', 'quantity', 'qte', 'qty']);
      final p = _findColumn(headers, ['سعر الشراء', 'سعر الوحدة', 'prix achat', 'prix unitaire', 'unit price', 'purchase price', 'cout unitaire']);
      if (n != null && q != null && p != null) {
        headerIndex = r;
        nameCol = n;
        quantityCol = q;
        costCol = p;
        break;
      }
    }
    if (headerIndex < 0) return null;

    var supplierName = '';
    var invoiceNumber = '';
    for (var r = 0; r < headerIndex; r++) {
      final rowText = rows[r].map((cell) => cell?.value?.toString() ?? '').join(' ').trim();
      final supplierMatch = RegExp(
        r'(?:fournisseur|supplier|المورد|اسم المورد)\s*[:：\-]\s*(.+)',
        caseSensitive: false,
      ).firstMatch(rowText);
      if (supplierMatch != null && supplierName.isEmpty) {
        supplierName = supplierMatch.group(1)!.trim();
      }
      final invoiceMatch = RegExp(
        r'(?:facture|invoice|فاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9./\-]{2,})',
        caseSensitive: false,
      ).firstMatch(rowText);
      if (invoiceMatch != null && invoiceNumber.isEmpty) {
        invoiceNumber = invoiceMatch.group(1) ?? '';
      }
    }
    if (supplierName.isEmpty) {
      final generic = RegExp(r'^(?:sheet|ورقة|feuil)\s*\d*$', caseSensitive: false);
      supplierName = generic.hasMatch(sheetName.trim()) ? widget.supplierName : sheetName.trim();
    }

    final items = <Map<String, Object?>>[];
    for (var r = headerIndex + 1; r < rows.length; r++) {
      final row = rows[r];
      final name = _cellText(row, nameCol);
      if (name.isEmpty) continue;
      final quantity = _number(_cellText(row, quantityCol));
      final cost = _number(_cellText(row, costCol));
      if (!quantity.isFinite || !cost.isFinite || quantity <= 0 || cost < 0) continue;
      items.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': cost,
      });
      if (items.length >= 300) break;
    }
    if (items.isEmpty) return null;
    return {
      'supplierName': supplierName,
      'invoiceNumber': invoiceNumber,
      'items': items,
      'sheetName': sheetName,
      'total': items.fold<double>(0, (sum, item) =>
          sum + (item['quantity'] as double) * (item['unit_cost'] as double)),
    };
  }

  Future<void> _pickExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'تعذر قراءة الملف. أعد اختياره من الجهاز.');
      return;
    }
    setState(() {
      _reading = true;
      _error = null;
      _fileName = result.files.single.name;
      _invoices.clear();
    });
    try {
      final workbook = Excel.decodeBytes(Uint8List.fromList(bytes));
      if (workbook.tables.isEmpty) throw Exception('ملف Excel لا يحتوي على أوراق بيانات.');
      final parsed = <Map<String, Object?>>[];
      final skipped = <String>[];
      for (final entry in workbook.tables.entries) {
        final invoice = _parseSheet(entry.key, entry.value);
        if (invoice == null) {
          skipped.add(entry.key);
        } else {
          parsed.add(invoice);
        }
      }
      if (parsed.isEmpty) {
        throw Exception('لم أجد أي ورقة تحتوي جدولاً صالحاً. تحقق من أعمدة اسم الصنف والكمية وسعر الشراء.');
      }
      if (mounted) {
        setState(() {
          _invoices.addAll(parsed);
          if (skipped.isNotEmpty) {
            _error = 'تم تجاهل الأوراق التي لا تحتوي جدول فاتورة صالحاً: ${skipped.join('، ')}';
          }
        });
      }
    } catch (e, stackTrace) {
      debugPrint('Invoice XLSX import failed: $e');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          _invoices.clear();
          _error = e.toString().replaceFirst('Exception: ', '');
          if (_error!.contains('Null check operator used on a null value')) {
            _error = 'تعذر تحليل بنية ملف Excel. جرّب حفظ نسخة جديدة بصيغة XLSX من Excel أو LibreOffice ثم أعد الاستيراد.';
          }
        });
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _continue() {
    if (_invoices.isEmpty) return;
    Navigator.pop(context, <String, Object?>{
      'source': 'excel_multi_sheet',
      'invoices': _invoices,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppStrings.current('استيراد فواتير من Excel'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            Text(AppStrings.current('يقرأ التطبيق جميع أوراق ملف XLSX. يمكن أن تمثل كل ورقة مورداً وفاتورته؛ اسم المورد يُقرأ من حقل المورد أو من اسم الورقة.')),
            SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reading ? null : _pickExcel,
              icon: Icon(Icons.table_view_outlined),
              label: Text(AppStrings.current('اختيار ملف Excel')),
            ),
            if (_fileName != null) Text('الملف: $_fileName', textAlign: TextAlign.center),
          ]),
        )),
        if (_reading) Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text(AppStrings.current('جارٍ فحص جميع أوراق Excel...'))]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: TextStyle(color: _invoices.isEmpty ? Colors.red : Colors.orange.shade800)),
        ),
        if (_invoices.isNotEmpty) ...[
          Text('الفواتير المكتشفة: ${_invoices.length}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          SizedBox(height: 8),
          ..._invoices.map((invoice) {
            final items = invoice['items'] is List ? invoice['items'] as List : const <Object?>[];
            return Card(
              child: ListTile(
                leading: Icon(Icons.receipt_long_outlined),
                title: Text(invoice['supplierName'].toString()),
                subtitle: Text(
                  'الورقة: ${invoice['sheetName']}\nرقم الفاتورة: ${(invoice['invoiceNumber'] ?? '').toString().isEmpty ? 'غير محدد' : invoice['invoiceNumber']}\nالأصناف: ${items.length} — الإجمالي: ${_number((invoice['total'] ?? 0).toString()).toStringAsFixed(2)} ${currencyLabel()}',
                ),
                isThreeLine: true,
              ),
            );
          }),
          SizedBox(height: 12),
          Text(AppStrings.current('ستراجع كل فاتورة في نموذج الشراء قبل حفظها. لن تُحفظ البيانات من هذه الشاشة مباشرة.')),
          SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _continue,
            icon: Icon(Icons.arrow_forward),
            label: Text(AppStrings.current('متابعة مراجعة الفواتير')),
          ),
        ],
      ],
    ),
  );
}
).hasMatch(text)) {
      text = text.replaceAll('.', '');
    }
  }
  return double.tryParse(text) ?? 0;
}

class _InvoiceExcelImportPageState extends State<InvoiceExcelImportPage> {
  String? _fileName;
  String? _error;
  bool _reading = false;
  final List<Map<String, Object?>> _invoices = [];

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

  Map<String, Object?>? _parseSheet(String sheetName, Sheet sheet) {
    final rows = sheet.rows;
    if (rows.isEmpty) return null;
    var headerIndex = -1;
    var nameCol = -1;
    var quantityCol = -1;
    var costCol = -1;
    for (var r = 0; r < rows.length && r < 15; r++) {
      final headers = rows[r].map((cell) => cell?.value?.toString() ?? '').toList();
      final n = _findColumn(headers, ['اسم الصنف', 'المنتج', 'الصنف', 'product', 'designation', 'article', 'libelle']);
      final q = _findColumn(headers, ['الكمية', 'quantite', 'quantity', 'qte', 'qty']);
      final p = _findColumn(headers, ['سعر الشراء', 'سعر الوحدة', 'prix achat', 'prix unitaire', 'unit price', 'purchase price', 'cout unitaire']);
      if (n != null && q != null && p != null) {
        headerIndex = r;
        nameCol = n;
        quantityCol = q;
        costCol = p;
        break;
      }
    }
    if (headerIndex < 0) return null;

    var supplierName = '';
    var invoiceNumber = '';
    for (var r = 0; r < headerIndex; r++) {
      final rowText = rows[r].map((cell) => cell?.value?.toString() ?? '').join(' ').trim();
      final supplierMatch = RegExp(
        r'(?:fournisseur|supplier|المورد|اسم المورد)\s*[:：\-]\s*(.+)',
        caseSensitive: false,
      ).firstMatch(rowText);
      if (supplierMatch != null && supplierName.isEmpty) {
        supplierName = supplierMatch.group(1)!.trim();
      }
      final invoiceMatch = RegExp(
        r'(?:facture|invoice|فاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9./\-]{2,})',
        caseSensitive: false,
      ).firstMatch(rowText);
      if (invoiceMatch != null && invoiceNumber.isEmpty) {
        invoiceNumber = invoiceMatch.group(1) ?? '';
      }
    }
    if (supplierName.isEmpty) {
      final generic = RegExp(r'^(?:sheet|ورقة|feuil)\s*\d*$', caseSensitive: false);
      supplierName = generic.hasMatch(sheetName.trim()) ? widget.supplierName : sheetName.trim();
    }

    final items = <Map<String, Object?>>[];
    for (var r = headerIndex + 1; r < rows.length; r++) {
      final row = rows[r];
      final name = _cellText(row, nameCol);
      if (name.isEmpty) continue;
      final quantity = _number(_cellText(row, quantityCol));
      final cost = _number(_cellText(row, costCol));
      if (!quantity.isFinite || !cost.isFinite || quantity <= 0 || cost < 0) continue;
      items.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': cost,
      });
      if (items.length >= 300) break;
    }
    if (items.isEmpty) return null;
    return {
      'supplierName': supplierName,
      'invoiceNumber': invoiceNumber,
      'items': items,
      'sheetName': sheetName,
      'total': items.fold<double>(0, (sum, item) =>
          sum + (item['quantity'] as double) * (item['unit_cost'] as double)),
    };
  }

  Future<void> _pickExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'تعذر قراءة الملف. أعد اختياره من الجهاز.');
      return;
    }
    setState(() {
      _reading = true;
      _error = null;
      _fileName = result.files.single.name;
      _invoices.clear();
    });
    try {
      final workbook = Excel.decodeBytes(Uint8List.fromList(bytes));
      if (workbook.tables.isEmpty) throw Exception('ملف Excel لا يحتوي على أوراق بيانات.');
      final parsed = <Map<String, Object?>>[];
      final skipped = <String>[];
      for (final entry in workbook.tables.entries) {
        final invoice = _parseSheet(entry.key, entry.value);
        if (invoice == null) {
          skipped.add(entry.key);
        } else {
          parsed.add(invoice);
        }
      }
      if (parsed.isEmpty) {
        throw Exception('لم أجد أي ورقة تحتوي جدولاً صالحاً. تحقق من أعمدة اسم الصنف والكمية وسعر الشراء.');
      }
      if (mounted) {
        setState(() {
          _invoices.addAll(parsed);
          if (skipped.isNotEmpty) {
            _error = 'تم تجاهل الأوراق التي لا تحتوي جدول فاتورة صالحاً: ${skipped.join('، ')}';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _invoices.clear();
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _continue() {
    if (_invoices.isEmpty) return;
    Navigator.pop(context, <String, Object?>{
      'source': 'excel_multi_sheet',
      'invoices': _invoices,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppStrings.current('استيراد فواتير من Excel'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            Text(AppStrings.current('يقرأ التطبيق جميع أوراق ملف XLSX. يمكن أن تمثل كل ورقة مورداً وفاتورته؛ اسم المورد يُقرأ من حقل المورد أو من اسم الورقة.')),
            SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reading ? null : _pickExcel,
              icon: Icon(Icons.table_view_outlined),
              label: Text(AppStrings.current('اختيار ملف Excel')),
            ),
            if (_fileName != null) Text('الملف: $_fileName', textAlign: TextAlign.center),
          ]),
        )),
        if (_reading) Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text(AppStrings.current('جارٍ فحص جميع أوراق Excel...'))]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: TextStyle(color: _invoices.isEmpty ? Colors.red : Colors.orange.shade800)),
        ),
        if (_invoices.isNotEmpty) ...[
          Text('الفواتير المكتشفة: ${_invoices.length}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          SizedBox(height: 8),
          ..._invoices.map((invoice) {
            final items = invoice['items'] as List;
            return Card(
              child: ListTile(
                leading: Icon(Icons.receipt_long_outlined),
                title: Text(invoice['supplierName'].toString()),
                subtitle: Text(
                  'الورقة: ${invoice['sheetName']}\nرقم الفاتورة: ${(invoice['invoiceNumber'] as String).isEmpty ? 'غير محدد' : invoice['invoiceNumber']}\nالأصناف: ${items.length} — الإجمالي: ${(invoice['total'] as double).toStringAsFixed(2)} ${currencyLabel()}',
                ),
                isThreeLine: true,
              ),
            );
          }),
          SizedBox(height: 12),
          Text(AppStrings.current('ستراجع كل فاتورة في نموذج الشراء قبل حفظها. لن تُحفظ البيانات من هذه الشاشة مباشرة.')),
          SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _continue,
            icon: Icon(Icons.arrow_forward),
            label: Text(AppStrings.current('متابعة مراجعة الفواتير')),
          ),
        ],
      ],
    ),
  );
}
