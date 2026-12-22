// ignore_for_file: deprecated_member_use
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import '../utils/format.dart';
import '../utils/invoice_sheet_parser.dart';
import '../utils/xlsx_reader.dart';

class InvoiceExcelImportPage extends StatefulWidget {
  final String supplierName;
  InvoiceExcelImportPage({super.key, required this.supplierName});

  @override
  State<InvoiceExcelImportPage> createState() => _InvoiceExcelImportPageState();
}

/// User-facing reason (Arabic source text, translated by AppStrings) for a
/// worksheet that could not be turned into an invoice.
String _rejectMessage(String? code) => switch (code) {
      'empty_sheet' => 'الورقة فارغة.',
      'no_price' => 'لم أجد عمود سعر الشراء؛ فاتورة بلا سعر شراء لا تُستورد حتى لو احتوت على إجمالي.',
      'only_sale_price' => 'الورقة تحتوي سعر البيع فقط دون سعر الشراء، فلن يُستورد منها شيء.',
      'unresolved_formulas' =>
        'الكميات أو الأسعار صيغ بلا قيم محسوبة. افتح الملف في Excel واحفظه ثم أعد الاستيراد.',
      'no_valid_rows' => 'لا توجد صفوف صالحة (كمية أكبر من صفر وسعر صحيح).',
      _ => 'لم أجد صف عناوين يحتوي على اسم الصنف والكمية وسعر الشراء.',
    };

String _warningMessage(String code, int count) {
  switch (code) {
    case 'skipped_rows':
      return AppStrings.format('تم تجاهل {n} صف ناقص أو غير صالح', {'n': count});
    case 'unresolved_formulas':
      return AppStrings.format(
          'يوجد {n} صيغة بلا قيمة محسوبة؛ افتح الملف في Excel واحفظه ثم أعد الاستيراد', {'n': count});
    case 'total_mismatch':
      return AppStrings.format('{n} سطر إجماليه لا يطابق الكمية × السعر', {'n': count});
    case 'total_matches_sale_price':
      return AppStrings.format(
          '{n} سطر إجماليه يطابق الكمية × سعر البيع؛ تأكد أن عمودي الشراء والبيع غير مقلوبين', {'n': count});
    case 'derived_cost':
      return AppStrings.format('سعر الشراء في {n} سطر محسوب من الإجمالي ÷ الكمية', {'n': count});
  }
  return '$code: $count';
}

class _InvoiceExcelImportPageState extends State<InvoiceExcelImportPage> {
  String? _fileName;
  String? _error;
  bool _reading = false;
  final List<ImportedInvoice> _invoices = [];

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
      // Own reader: tolerates formulas without cached values, which crash the
      // third-party package with "Null check operator used on a null value".
      final workbook = XlsxReader.read(Uint8List.fromList(bytes));
      final parsed = <ImportedInvoice>[];
      final problems = <String>[];
      for (final sheet in workbook.sheets) {
        // Hidden sheets are helper/calculation sheets, not invoices.
        if (sheet.hidden) continue;
        final outcome = InvoiceSheetParser.parse(sheet, fallbackSupplier: widget.supplierName);
        final invoice = outcome.invoice;
        if (invoice == null) {
          problems.add('${sheet.name}: ${AppStrings.current(_rejectMessage(outcome.rejectCode))}');
        } else {
          parsed.addAll(outcome.allInvoices);
        }
      }
      if (parsed.isEmpty) {
        if (!mounted) return;
        setState(() {
          _error = '${AppStrings.current('لم أجد أي ورقة تحتوي جدولاً صالحاً. تحقق من أعمدة اسم الصنف والكمية وسعر الشراء.')}\n${problems.join('\n')}';
        });
        return;
      }
      if (mounted) {
        setState(() {
          _invoices.addAll(parsed);
          if (problems.isNotEmpty) {
            _error = '${AppStrings.current('تم تجاهل الأوراق التي لا تحتوي جدول فاتورة صالحاً: ')}${problems.join('، ')}';
          }
        });
      }
    } on XlsxFormatException catch (e) {
      if (mounted) {
        setState(() {
          _invoices.clear();
          _error = AppStrings.current(e.message);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _invoices.clear();
          _error = AppStrings.format('تعذر قراءة الملف: {e}', {'e': e});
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
      'invoices': _invoices.map((invoice) => invoice.toMap()).toList(),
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
            final warnings = invoice.warnings.entries
                .map((entry) => '⚠ ${_warningMessage(entry.key, entry.value)}')
                .join('\n');
            return Card(
              child: ListTile(
                leading: Icon(Icons.receipt_long_outlined),
                title: Text(invoice.supplierName),
                subtitle: Text(
                  'الورقة: ${invoice.sheetName}\nرقم الفاتورة: ${invoice.invoiceNumber.isEmpty ? 'غير محدد' : invoice.invoiceNumber}\nالأصناف: ${invoice.items.length} — الإجمالي: ${invoice.total.toStringAsFixed(2)} ${currencyLabel()}${warnings.isEmpty ? '' : '\n$warnings'}',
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
