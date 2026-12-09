// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../db/app_database.dart';
import '../utils/format.dart';
import '../services/report_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, Object?> _totals = {};
  List<Map<String, Object?>> _entries = [];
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
      ]);
      if (!mounted) return;
      setState(() {
        _totals = values[0] as Map<String, Object?>;
        _entries = values[1] as List<Map<String, Object?>>;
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
      helpText: 'اختر تاريخاً من الشهر المطلوب',
    );
    if (picked == null) return;
    setState(() => _month = DateTime(picked.year, picked.month));
    await _load();
  }

  Future<void> _exportPdf() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final file = await ReportService.createMonthlyPdf(_month);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'التقرير الشهري - دفتر المحل',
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
                      tooltip: 'الشهر السابق',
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
                      tooltip: 'الشهر التالي',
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
