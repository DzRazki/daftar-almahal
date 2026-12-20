// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import 'package:printing/printing.dart';

import '../db/app_database.dart';
import '../services/report_service.dart';
import '../utils/format.dart';
import '../widgets/document_language_sheet.dart';

class SupplierDocumentDetailPage extends StatefulWidget {
  final int documentId;
  final bool isReturn;

  SupplierDocumentDetailPage({
    super.key,
    required this.documentId,
    required this.isReturn,
  });

  @override
  State<SupplierDocumentDetailPage> createState() =>
      _SupplierDocumentDetailPageState();
}

class _SupplierDocumentDetailPageState
    extends State<SupplierDocumentDetailPage> {
  bool _pdfBusy = false;

  Future<Map<String, Object?>?> _load() => widget.isReturn
      ? AppDatabase.instance.getSupplierReturnDetails(widget.documentId)
      : AppDatabase.instance.getPurchaseInvoiceDetails(widget.documentId);

  String _reason(String? value) => switch (value) {
        'damaged' => AppStrings.current('تالف'),
        'expired' => AppStrings.current('منتهي الصلاحية'),
        'order_error' => AppStrings.current('خطأ في الطلب'),
        _ => AppStrings.current('سبب آخر'),
      };

  String _status(String? value) => switch (value) {
        'paid' => AppStrings.current('مخلصة'),
        'partial' => AppStrings.current('دفع جزئي'),
        _ => AppStrings.current('غير مخلصة'),
      };

  Future<void> _editInvoiceNumber(String currentNumber) async {
    final controller = TextEditingController(text: currentNumber);
    final saved = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(AppStrings.current('تعديل رقم الفاتورة')),
      content: TextField(controller: controller, autofocus: true,
        decoration: InputDecoration(labelText: AppStrings.current('رقم الفاتورة'), border: OutlineInputBorder())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(AppStrings.current('حفظ'))),
      ],
    ));
    if (saved == true) {
      try {
        await AppDatabase.instance.updatePurchaseInvoiceNumber(invoiceId: widget.documentId, invoiceNumber: controller.text);
        if (mounted) setState(() {});
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
      }
    }
    controller.dispose();
  }

  Future<void> _pdf({required bool preview}) async {
    if (_pdfBusy) return;
    final lang = await pickDocumentLanguage(context);
    if (lang == null || !mounted) return;
    setState(() => _pdfBusy = true);
    try {
      final file = widget.isReturn
          ? await ReportService.createSupplierReturnPdf(widget.documentId, lang: lang)
          : await ReportService.createPurchaseInvoicePdf(widget.documentId, lang: lang);
      final bytes = await file.readAsBytes();
      final name = widget.isReturn
          ? 'supplier-return-${widget.documentId}.pdf'
          : 'purchase-invoice-${widget.documentId}.pdf';
      if (preview) {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: name);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إنشاء ملف PDF: ${error.toString().replaceFirst('Exception: ', '')}')),
        );
      }
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  Widget _info(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 126,
              child: Text(label, style: TextStyle(color: Colors.black54)),
            ),
            Expanded(
              child: Text(value,
                  style: TextStyle(fontWeight: FontWeight.w600, color: color)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.isReturn ? 'تفاصيل المرتجع' : 'تفاصيل فاتورة الشراء'),
          actions: [
            if (!widget.isReturn)
              IconButton(
                tooltip: AppStrings.current('تعديل رقم الفاتورة'),
                onPressed: () async {
                  final current = await _load();
                  if (!mounted || current == null) return;
                  await _editInvoiceNumber(current['invoice_number']?.toString() ?? '');
                },
                icon: Icon(Icons.edit_note),
              ),
            IconButton(
              tooltip: AppStrings.current('مشاركة PDF'),
              onPressed: _pdfBusy ? null : () => _pdf(preview: false),
              icon: Icon(Icons.picture_as_pdf_outlined),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, Object?>?>(
          future: _load(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || snapshot.data == null) {
              return Center(child: Text(AppStrings.current('تعذر تحميل تفاصيل المستند')));
            }
            final data = snapshot.data!;
            final items = data['items'] as List<Map<String, Object?>>;
            final isReturn = widget.isReturn;
            final total = (data[isReturn ? 'amount' : 'total'] as num).toDouble();
            final supplier = data['supplier_name']?.toString() ?? 'المورد';
            final number = isReturn
                ? widget.documentId.toString()
                : ((data['invoice_number']?.toString().trim().isNotEmpty ?? false)
                    ? data['invoice_number'].toString()
                    : widget.documentId.toString());
            final payments = isReturn
                ? <Map<String, Object?>>[]
                : data['payments'] as List<Map<String, Object?>>;
            final settlements = data['settlements'] as List<Map<String, Object?>>;
            final refund = isReturn
                ? data['cash_refund'] as Map<String, Object?>?
                : null;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(isReturn ? 'إشعار مرتجع رقم $number' : 'فاتورة شراء رقم $number',
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center),
                        SizedBox(height: 12),
                        _info('المورد', supplier),
                        _info('التاريخ', DateTime.tryParse(data['created_at']?.toString() ?? '') == null ? '—' : formatInvoiceDate(DateTime.parse(data['created_at'].toString()))),
                        if (isReturn) ...[
                          _info('الفاتورة الأصلية',
                              data['source_invoice_number']?.toString().isNotEmpty == true
                                  ? data['source_invoice_number'].toString()
                                  : data['invoice_id'].toString()),
                          _info('سبب الإرجاع', _reason(data['reason']?.toString())),
                          _info('طريقة التسوية',
                              data['settlement_method'] == 'cash_refund'
                                  ? 'استرداد نقدي من المورد'
                                  : 'خصم من فاتورة لاحقة'),
                          _info('حالة التسوية',
                              data['settled'] == 1 ? 'مكتملة' : 'جزئية / غير مكتملة',
                              color: data['settled'] == 1 ? Colors.green : Colors.orange),
                          if ((data['note']?.toString().isNotEmpty ?? false))
                            _info('ملاحظات', data['note'].toString()),
                        ] else ...[
                          _info('حالة الدفع', _status(data['status']?.toString())),
                          _info('المدفوع', formatMoney((data['paid'] as num).toDouble())),
                          _info('خصم المرتجعات',
                              formatMoney((data['settled_by_returns'] as num).toDouble())),
                          _info('المتبقي', formatMoney((data['remaining'] as num).toDouble()),
                              color: Colors.deepOrange),
                        ],
                        Divider(height: 24),
                        _info(isReturn ? 'قيمة المرتجع' : 'إجمالي الفاتورة',
                            formatMoney(total),
                            color: Theme.of(context).colorScheme.primary),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12),
                Text(isReturn ? 'الأصناف المرتجعة' : 'الأصناف المطلوبة',
                    style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: 6),
                if (items.isEmpty)
                  Card(child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(AppStrings.current('لا توجد أصناف مسجلة')),
                  )),
                ...items.map((item) {
                  final quantity = (item['quantity'] as num).toDouble();
                  final price = (item['unit_cost'] as num).toDouble();
                  final lineTotal = quantity * price;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(item['product_name']?.toString() ?? 'صنف',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        'الكمية: $quantity • سعر الشراء: ${formatMoney(price)}'
                        '${item['expiry_date'] == null ? '' : ' • الصلاحية: ${item['expiry_date']}'}',
                      ),
                      trailing: Text(formatMoney(lineTotal),
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  );
                }),
                if (!isReturn && payments.isNotEmpty) ...[
                  SizedBox(height: 12),
                  Text('دفعات الفاتورة', style: Theme.of(context).textTheme.titleMedium),
                  ...payments.map((payment) => ListTile(
                        dense: true,
                        leading: Icon(Icons.payments_outlined),
                        title: Text(formatMoney((payment['amount'] as num).toDouble())),
                        subtitle: Text(payment['paid_at']?.toString() ?? ''),
                        trailing: Text(payment['note']?.toString() ?? ''),
                      )),
                ],
                if (isReturn && refund != null) ...[
                  SizedBox(height: 12),
                  _info('المبلغ المسترد نقداً',
                      formatMoney((refund['amount'] as num).toDouble()),
                      color: Colors.green),
                ],
                if (settlements.isNotEmpty) ...[
                  SizedBox(height: 12),
                  Text('تفاصيل الخصومات من الفواتير',
                      style: Theme.of(context).textTheme.titleMedium),
                  ...settlements.map((settlement) {
                    final target = settlement['target_invoice_number']?.toString();
                    return ListTile(
                      dense: true,
                      leading: Icon(Icons.receipt_long_outlined),
                      title: Text(formatMoney((settlement['amount'] as num).toDouble())),
                      subtitle: Text('فاتورة ${target == null || target.isEmpty ? settlement['invoice_id'] : target}'),
                    );
                  }),
                ],
                SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: _pdfBusy ? null : () => _pdf(preview: true),
                  icon: _pdfBusy
                      ? SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.picture_as_pdf),
                  label: Text(AppStrings.current('فتح / طباعة PDF')),
                ),
                FilledButton.icon(
                  onPressed: _pdfBusy ? null : () => _pdf(preview: false),
                  icon: Icon(Icons.share_outlined),
                  label: Text(AppStrings.current('تصدير ومشاركة PDF')),
                ),
              ],
            );
          },
        ),
      );
}
