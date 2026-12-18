// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import '../services/app_locale.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/app_strings.dart';
import '../db/app_database.dart';
import 'store_profile_import_page.dart';

class StoreInformationScreen extends StatefulWidget {
  StoreInformationScreen({super.key});
  @override
  State<StoreInformationScreen> createState() => _StoreInformationScreenState();
}

class _StoreInformationScreenState extends State<StoreInformationScreen> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _images = {};
  final TextEditingController _tvaController = TextEditingController(text: '0');
  bool _loading = true, _saving = false;

  static const _fields = <(String, String)>[
    ('name', 'اسم المتجر *'), ('legalName', 'الاسم القانوني'), ('tagline', 'عبارة تعريفية'),
    ('activity', 'النشاط التجاري'), ('address', 'العنوان'), ('phone', 'رقم الهاتف'),
    ('email', 'البريد الإلكتروني'), ('website', 'الموقع الإلكتروني'),
    ('nif', 'الرقم الجبائي NIF'), ('rc', 'السجل التجاري RC'), ('nis', 'NIS'), ('ai', 'AI'),
    ('bank', 'اسم البنك'), ('rib', 'رقم الحساب البنكي RIB'),
    ('thanks', 'عبارة أسفل الفاتورة'), ('returnPolicy', 'سياسة الاستبدال والإرجاع'),
  ];

  @override
  void initState() {
    super.initState();
    for (final field in _fields) { _controllers[field.$1] = TextEditingController(); }
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await AppDatabase.instance.getStoreProfile();
      for (final field in _fields) {
        _controllers[field.$1]!.text = (profile[field.$1] ?? '').toString();
      }
      _tvaController.text = (profile['tvaRate'] ?? '0').toString();
      for (final key in ['logo', 'stamp', 'signature']) {
        final value = profile[key]?.toString() ?? '';
        if (value.isNotEmpty) _images[key] = value;
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickImage(String key) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (result == null) return;
    final bytes = result.files.single.bytes;
    if (bytes == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('تعذر قراءة الصورة'))));
      return;
    }
    final ext = result.files.single.extension?.toLowerCase();
    final mime = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
    setState(() => _images[key] = 'data:$mime;base64,${base64Encode(bytes)}');
  }

  Future<void> _importProfile() async {
    final imported = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => StoreProfileImportPage()),
    );
    if (!mounted || imported == null || imported.isEmpty) return;

    final labels = <String, String>{
      for (final field in _fields) field.$1: field.$2,
      'tvaRate': 'نسبة TVA',
    };
    final entries = imported.entries.toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.current('مراجعة بيانات المتجر المستوردة')),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(AppStrings.current('ستُملأ الحقول التالية فقط. لن تُحفظ البيانات حتى تضغط زر حفظ معلومات المتجر.')),
                SizedBox(height: 10),
                for (final entry in entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${labels[entry.key] ?? entry.key}: ${entry.value}'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(AppStrings.current('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(AppStrings.current('تطبيق على الحقول')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      for (final entry in imported.entries) {
        if (entry.key == 'tvaRate') {
          _tvaController.text = entry.value;
        } else if (_controllers.containsKey(entry.key)) {
          _controllers[entry.key]!.text = entry.value;
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.current('تم ملء الحقول المستخرجة. راجعها ثم اضغط حفظ معلومات المتجر.'))),
    );
  }

  double? _parseTvaRate(String? value) {
    final normalized = (value ?? '0')
        .trim()
        .replaceAll('%', '')
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'\\s+'), '');
    return double.tryParse(normalized);
  }

  String _formatTvaRate(double rate) =>
      rate == rate.truncateToDouble() ? rate.toInt().toString() : rate.toString();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.current('راجع الحقول التي تظهر عليها رسالة خطأ قبل الحفظ.'))),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final profile = <String, Object?>{
        for (final entry in _controllers.entries) entry.key: entry.value.text.trim(),
        'tvaRate': _formatTvaRate(_parseTvaRate(_tvaController.text) ?? 0),
        ..._images,
      };
      await AppDatabase.instance.saveStoreProfile(profile);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('تم حفظ معلومات المتجر'))));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _imageField(String key, String label) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(color: Color(0xFFF2F5F3), borderRadius: BorderRadius.circular(12)),
          child: _images[key] == null
              ? Icon(Icons.image_outlined, size: 30, color: Color(0xFF557568))
              : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(
                  base64Decode(_images[key]!.split(',').last), fit: BoxFit.contain,
                )),
        ),
        SizedBox(width: 12),
        Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700))),
        TextButton.icon(
          onPressed: _saving ? null : () => _pickImage(key),
          icon: Icon(Icons.upload_file), label: Text(AppStrings.current('اختيار')),
        ),
        if (_images.containsKey(key))
          IconButton(onPressed: () => setState(() => _images.remove(key)), icon: Icon(Icons.delete_outline)),
      ]),
    ),
  );

  @override
  void dispose() {
    for (final controller in _controllers.values) { controller.dispose(); }
    _tvaController.dispose();
    super.dispose();
  }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(valueListenable: AppLocale.language, builder: (context, language, _) => _buildLocalized(context));
Widget _buildLocalized(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppStrings.current('معلومات المتجر'))),
    body: _loading
        ? Center(child: CircularProgressIndicator())
        : Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: Icon(Icons.document_scanner_outlined),
                    title: Text(AppStrings.current('استيراد معلومات المتجر من صورة أو Excel')),
                    subtitle: Text(AppStrings.current('استخراج البيانات ثم مراجعتها قبل الحفظ')),
                    trailing: Icon(Icons.chevron_left),
                    onTap: _saving ? null : _importProfile,
                  ),
                ),
                SizedBox(height: 12),
                Text('المعلومات الأساسية', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                SizedBox(height: 10),
                for (final field in _fields.take(8))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      controller: _controllers[field.$1],
                      maxLines: field.$1 == 'address' || field.$1 == 'tagline' ? 2 : 1,
                      validator: field.$1 == 'name' ? (v) => (v ?? '').trim().isEmpty ? 'اسم المتجر مطلوب' : null : null,
                      decoration: InputDecoration(labelText: field.$2, border: OutlineInputBorder()),
                    ),
                  ),
                SizedBox(height: 12),
                Text('البيانات القانونية والبنكية (اختيارية)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                SizedBox(height: 10),
                for (final field in _fields.skip(8).take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(controller: _controllers[field.$1], decoration: InputDecoration(labelText: field.$2, border: OutlineInputBorder())),
                  ),
                SizedBox(height: 12),
                Text('الضريبة على القيمة المضافة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                SizedBox(height: 10),
                TextFormField(
                  controller: _tvaController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: AppStrings.current('نسبة TVA (%)'),
                    helperText: AppStrings.current('تُضاف إلى مجموع أسعار البيع في نهاية الفاتورة. أدخل 0 إذا لم تطبق الضريبة.'),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final rate = _parseTvaRate(value);
                    if (rate == null || rate < 0 || rate > 100) return 'أدخل نسبة صحيحة بين 0 و100';
                    return null;
                  },
                ),
                SizedBox(height: 12),
                Text('العبارات التي تظهر في الفواتير', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                SizedBox(height: 10),
                for (final field in _fields.skip(14))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(controller: _controllers[field.$1], maxLines: 2, decoration: InputDecoration(labelText: field.$2, border: OutlineInputBorder())),
                  ),
                SizedBox(height: 12),
                Text('صور الفواتير', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                _imageField('logo', 'شعار المتجر'),
                _imageField('stamp', 'ختم المتجر'),
                _imageField('signature', 'التوقيع'),
                SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.save_outlined),
                  label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ معلومات المتجر'),
                ),
                SizedBox(height: 16),
                Text('تُستخدم هذه المعلومات تلقائياً في الفواتير الجديدة. الفواتير السابقة لا تتغير.', style: TextStyle(color: Colors.black54, fontSize: 12)),
              ],
            ),
          ),
  );
}
