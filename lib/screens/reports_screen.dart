// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../db/app_database.dart';
import '../utils/format.dart';
import '../services/report_service.dart';
import '../services/app_strings.dart';
import '../widgets/document_language_sheet.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, Object?> _totals = {};
  List<Map<String, Object?>> _entries = [];
  Map<String, Object?> _salesTotals = {};
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final values = await Future.wait([
        AppDatabase.instance.getMonthlyTotals(_month),
        AppDatabase.instance.getMonthlyEntries(_month),
        AppDatabase.instance.getSalesTotals(_month),
      ]);
      if (!mounted) return;
      setState(() {
        _totals = values[0] as Map<String, Object?>;
        _entries = values[1] as List<Map<String, Object?>>;
        _salesTotals = values[2] as Map<String, Object?>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _changeMonth(int offset) {
    setState(() => _month = DateTime(_month.year, _month.month + offset));
    _load();
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: AppStrings.current('اختر تاريخاً من الشهر المطلوب'),
    );
    if (picked == null) return;
    setState(() => _month = DateTime(picked.year, picked.month));
    await _load();
  }

  Future<void> _exportPdf() async {
    if (_exporting) return;
    final lang = await pickDocumentLanguage(context);
    if (lang == null || !mounted) return;
    setState(() => _exporting = true);
    try {
      final file = await ReportService.createMonthlyPdf(_month, lang: lang);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: AppStrings.current('التقرير الشهري - دفتر المحل'),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إنشاء التقرير: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final debts = (_totals['debts'] as num?)?.toDouble() ?? 0;
    final payments = (_totals['payments'] as num?)?.toDouble() ?? 0;
    final operations = (_totals['operations'] as num?)?.toInt() ?? 0;
    final sales = (_salesTotals['sales'] as num?)?.toDouble() ?? 0;
    final cost = (_salesTotals['cost'] as num?)?.toDouble() ?? 0;
    final expenses = (_salesTotals['expenses'] as num?)?.toDouble() ?? 0;
    final netProfit = sales - cost - expenses;
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير الشهرية')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: AppStrings.current('الشهر السابق'),
                      onPressed: () => _changeMonth(-1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: _pickMonth,
                        child: Column(children: [
                          const Text('الشهر المحدد', style: TextStyle(color: Colors.black54, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            _arabicMonth(_month),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                        ]),
                      ),
                    ),
                    IconButton(
                      tooltip: AppStrings.current('الشهر التالي'),
                      onPressed: () => _changeMonth(1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (_loading) const LinearProgressIndicator(),
            _ReportCard(title: 'إجمالي الديون المسجلة', value: formatMoney(debts), icon: Icons.trending_up, color: const Color(0xFFB45309)),
            const SizedBox(height: 9),
            _ReportCard(title: 'إجمالي الدفعات المحصلة', value: formatMoney(payments), icon: Icons.payments_outlined, color: const Color(0xFF16835F)),
            const SizedBox(height: 9),
            _ReportCard(title: 'صافي الحركة خلال الشهر', value: formatMoney(debts - payments), icon: Icons.account_balance_wallet_outlined, color: const Color(0xFF176B57)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'صافي الحركة هو الديون المسجلة خلال الشهر ناقص الدفعات المحصلة خلال الشهر، وليس إجمالي الديون المتبقية على الزبائن.',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ),
            const SizedBox(height: 9),
            _ReportCard(title: 'عدد العمليات', value: '$operations عملية', icon: Icons.receipt_long_outlined, color: const Color(0xFF475569)),
            const SizedBox(height: 18),
            const Text('المبيعات والربحية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _ReportCard(title: 'إجمالي المبيعات', value: formatMoney(sales), icon: Icons.point_of_sale_outlined, color: const Color(0xFF176B57)),
            const SizedBox(height: 8),
            _ReportCard(title: 'تكلفة البضاعة المباعة', value: formatMoney(cost), icon: Icons.inventory_2_outlined, color: const Color(0xFF475569)),
            const SizedBox(height: 8),
            _ReportCard(title: 'مصاريف المحل', value: formatMoney(expenses), icon: Icons.money_off_outlined, color: const Color(0xFFB45309)),
            const SizedBox(height: 8),
            _ReportCard(title: 'الربح التقديري بعد المصاريف', value: formatMoney(netProfit), icon: Icons.account_balance_wallet_outlined, color: const Color(0xFF16835F)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('الربح التقديري = المبيعات − تكلفة المنتجات المباعة − المصاريف المسجلة خلال الشهر. لا يشمل الضرائب أو التكاليف غير المسجلة.',
                style: TextStyle(color: Colors.black54, fontSize: 12)),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _loading || _exporting ? null : _exportPdf,
              icon: _exporting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(_exporting ? 'جارٍ إنشاء PDF...' : 'تصدير التقرير الشهري PDF'),
            ),
            const SizedBox(height: 24),
            const Text('تفاصيل العمليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (!_loading && _entries.isEmpty)
              const Card(child: Padding(
                padding: EdgeInsets.all(22),
                child: Center(child: Text('لا توجد عمليات خلال هذا الشهر')),
              )),
            ..._entries.map((row) {
              final isDebt = row['type'] == 'debt';
              final amount = (row['amount'] as num).toDouble();
              final date = DateTime.tryParse(row['created_at'] as String? ?? '');
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isDebt ? const Color(0xFFFFF1DB) : const Color(0xFFE4F4EC),
                    child: Icon(
                      isDebt ? Icons.arrow_upward : Icons.arrow_downward,
                      color: isDebt ? const Color(0xFFB45309) : const Color(0xFF16835F),
                    ),
                  ),
                  title: Text(row['customer_name'] as String? ?? 'زبون'),
                  subtitle: Text('${isDebt ? 'دين' : 'دفعة'} • ${date == null ? '' : DateFormat('yyyy/MM/dd').format(date)}'),
                  trailing: Text(
                    '${isDebt ? '+' : '-'}${formatMoney(amount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDebt ? const Color(0xFFB45309) : const Color(0xFF16835F),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

String _arabicMonth(DateTime month) {
  const names = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  return '${names[month.month - 1]} ${month.year}';
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon, color: color, size: 28),
      title: Text(title, style: const TextStyle(color: Colors.black54, fontSize: 13)),
      subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black87)),
    ),
  );
}
