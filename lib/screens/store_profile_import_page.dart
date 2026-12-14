// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:typed_data';

import 'package:table_parser/table_parser.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

class StoreProfileImportPage extends StatefulWidget {
  const StoreProfileImportPage({super.key});

  @override
  State<StoreProfileImportPage> createState() => _StoreProfileImportPageState();
}

class _StoreProfileImportPageState extends State<StoreProfileImportPage> {
  static const _fields = <String, List<String>>{
    'name': ['اسم المتجر', 'اسم المحل', 'اسم المحل التجاري', 'nom magasin', 'nom du magasin', 'nom de magasin', 'store name', 'shop name'],
    'legalName': ['الاسم القانوني', 'التسمية القانونية', 'raison sociale', 'nom legal', 'legal name'],
    'tagline': ['عبارة تعريفية', 'الشعار النصي', 'slogan', 'tagline'],
    'activity': ['النشاط التجاري', 'النشاط', 'activite', 'activité', 'activity'],
    'address': ['العنوان', 'عنوان المتجر', 'عنوان المحل', 'adresse', 'adresse du magasin', 'address', 'store address'],
    'phone': ['رقم الهاتف', 'الهاتف', 'هاتف', 'رقم الجوال', 'telephone', 'téléphone', 'numero telephone', 'tel', 'phone', 'mobile', 'gsm'],
    'email': ['البريد الالكتروني', 'البريد الإلكتروني', 'البريد', 'الايميل', 'email', 'e-mail', 'courriel'],
    'website': ['الموقع الالكتروني', 'الموقع الإلكتروني', 'site web', 'website', 'web'],
    'nif': ['الرقم الجبائي', 'رقم التعريف الجبائي', 'nif'],
    'rc': ['السجل التجاري', 'رقم السجل التجاري', 'registre du commerce', 'rc'],
    'nis': ['nis'],
    'ai': ['ai', 'article d imposition', 'article d\'imposition'],
    'bank': ['اسم البنك', 'البنك', 'banque', 'bank'],
    'rib': ['رقم الحساب البنكي', 'الحساب البنكي', 'rib', 'iban'],
    'thanks': ['عبارة أسفل الفاتورة', 'شكرا', 'merci', 'thank you', 'thanks'],
    'returnPolicy': ['سياسة الاستبدال', 'سياسة الإرجاع', 'retour', 'return policy'],
    'tvaRate': ['نسبة tva', 'معدل tva', 'الضريبة', 'tva rate', 'taux tva', 'taux de tva'],
  };

  final _picker = ImagePicker();
  final Map<String, TextEditingController> _controllers = {};
  String _rawText = '';
  String? _error;
  String? _sourceName;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final key in _fields.keys) {
      _controllers[key] = TextEditingController();
    }
  }

  String _normalize(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result.replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا');
  }

  String _cleanKey(String value) => value.toLowerCase().trim()
      .replaceAll(RegExp(r'[:：#*]+'), '')
      .replaceAll(RegExp(r'[\s_\-./]+'), '');

  String? _fieldForLabel(String label) {
    final key = _cleanKey(label);
    for (final entry in _fields.entries) {
      for (final alias in entry.value) {
        if (_cleanKey(alias) == key) return entry.key;
      }
    }
    return null;
  }

  Map<String, String> _parseText(String text) {
    final normalized = _normalize(text);
    final result = <String, String>{};
    for (final line in normalized.split(RegExp(r'\r?\n'))) {
      final match = RegExp(r'^\s*(.{2,55}?)\s*[:：=：|]\s*(.{1,})\s*

  Future<void> _readImage(ImageSource source) async {
    final file = await _picker.pickImage(source: source, imageQuality: 95);
    if (file == null || !mounted) return;
    setState(() { _busy = true; _error = null; _sourceName = file.name; });
    try {
      final text = await TesseractOcr.extractText(
        file.path,
        config: const OCRConfig(
          language: 'ara+fra+eng',
          engine: OCREngine.tesseract,
          options: {'preserve_interword_spaces': '1'},
        ),
      );
      _rawText = text;
      final parsed = _parseText(text);
      if (parsed.isEmpty) {
        _error = 'لم أتعرف على حقول معنونة بوضوح. تأكد أن أسماء البيانات ظاهرة بجانب قيمها، ويمكنك تعديل ملف Excel واستخدامه.';
      } else {
        for (final entry in parsed.entries) {
          _controllers[entry.key]!.text = entry.value;
        }
      }
    } catch (e) {
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cell(List<dynamic> row, int index) =>
      index < 0 || index >= row.length ? '' : row[index]?.toString().trim() ?? '';

  Future<void> _readExcel() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final bytes = picked.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'تعذر قراءة ملف Excel.');
      return;
    }
    setState(() { _busy = true; _error = null; _sourceName = picked.files.single.name; });
    try {
      final workbook = TableParser.decodeBytes(Uint8List.fromList(bytes));
      if (workbook.tables.isEmpty) throw Exception('الملف لا يحتوي على ورقة بيانات.');
      final rows = workbook.tables.values.first.rows;
      final parsed = <String, String>{};

      // Preferred format: two columns, field name then value.
      for (final row in rows) {
        if (row.length < 2) continue;
        final key = _fieldForLabel(_cell(row, 0));
        final value = _cell(row, 1);
        if (key != null && value.isNotEmpty) parsed[key] = value;
      }

      // Also accept a table whose first row contains field headings.
      if (parsed.isEmpty && rows.isNotEmpty) {
        final header = rows.first.map((cell) => cell?.value?.toString() ?? '').toList();
        final columns = <int, String>{};
        for (var i = 0; i < header.length; i++) {
          final key = _fieldForLabel(header[i]);
          if (key != null) columns[i] = key;
        }
        if (columns.isNotEmpty && rows.length > 1) {
          final data = rows[1];
          for (final entry in columns.entries) {
            final value = _cell(data, entry.key);
            if (value.isNotEmpty) parsed[entry.value] = value;
          }
        }
      }

      if (parsed.isEmpty) {
        throw Exception('لم أجد بيانات معروفة. استخدم عموداً أول لاسم الحقل وعموداً ثانياً للقيمة، أو عناوين الحقول في الصف الأول.');
      }
      for (final entry in parsed.entries) {
        _controllers[entry.key]!.text = entry.value;
      }
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _continue() {
    final values = <String, String>{
      for (final entry in _controllers.entries)
        if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text.trim(),
    };
    if (values.isEmpty) {
      setState(() => _error = 'لم يتم استخراج أي بيانات. أدخل بيانات أو اختر ملفاً آخر.');
      return;
    }
    Navigator.pop(context, values);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد معلومات المتجر')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text('استخرج بيانات متجرك من صورة أو ملف Excel. القراءة تتم على الهاتف، ولا يتم حفظ أي معلومة قبل مراجعتها والضغط على حفظ معلومات المتجر.'),
          ),
        ),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _readImage(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('تصوير'),
          )),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _readImage(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('من المعرض'),
          )),
        ]),
        OutlinedButton.icon(
          onPressed: _busy ? null : _readExcel,
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('استيراد ملف Excel (.xlsx)'),
        ),
        if (_sourceName != null) Text('المصدر: $_sourceName', textAlign: TextAlign.center),
        if (_busy) const Padding(
          padding: EdgeInsets.all(20),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text('جارٍ استخراج البيانات...')]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        if (_controllers.values.any((controller) => controller.text.isNotEmpty)) ...[
          const SizedBox(height: 12),
          const Text('راجع البيانات وعدّلها قبل المتابعة', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final entry in _fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _controllers[entry.key],
                keyboardType: entry.key == 'phone' ? TextInputType.phone : TextInputType.text,
                maxLines: entry.key == 'address' || entry.key == 'tagline' || entry.key == 'returnPolicy' ? 2 : 1,
                decoration: InputDecoration(
                  labelText: entry.value.first,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: _busy ? null : _continue,
            icon: const Icon(Icons.check),
            label: const Text('اعتماد البيانات ومراجعتها في صفحة المتجر'),
          ),
        ],
        if (_rawText.isNotEmpty)
          ExpansionTile(
            title: const Text('عرض النص المستخرج من الصورة'),
            children: [SelectableText(_rawText)],
          ),
      ],
    ),
  );
}
).firstMatch(line);
      if (match == null) continue;
      final key = _fieldForLabel(match.group(1) ?? '');
      final value = (match.group(2) ?? '').trim();
      if (key != null && value.isNotEmpty) result[key] = value;
    }

    // Recover distinctive values even when OCR damages their labels.
    final email = RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false)
        .firstMatch(normalized);
    if (email != null) result.putIfAbsent('email', () => email.group(0)!);

    final phone = RegExp(r'(?<!\d)(0[5-7](?:[ .-]?\d){8})(?!\d)')
        .firstMatch(normalized);
    if (phone != null) {
      result.putIfAbsent('phone', () => phone.group(0)!.replaceAll(RegExp(r'[ .-]'), ''));
    }
    return result;
  }

  Future<void> _readImage(ImageSource source) async {
    final file = await _picker.pickImage(source: source, imageQuality: 95);
    if (file == null || !mounted) return;
    setState(() { _busy = true; _error = null; _sourceName = file.name; });
    try {
      final text = await TesseractOcr.extractText(
        file.path,
        config: const OCRConfig(
          language: 'ara+fra+eng',
          engine: OCREngine.tesseract,
          options: {'preserve_interword_spaces': '1'},
        ),
      );
      _rawText = text;
      final parsed = _parseText(text);
      if (parsed.isEmpty) {
        _error = 'لم أتعرف على حقول معنونة بوضوح. تأكد أن أسماء البيانات ظاهرة بجانب قيمها، ويمكنك تعديل ملف Excel واستخدامه.';
      } else {
        for (final entry in parsed.entries) {
          _controllers[entry.key]!.text = entry.value;
        }
      }
    } catch (e) {
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cell(List<dynamic> row, int index) =>
      index < 0 || index >= row.length ? '' : row[index]?.toString().trim() ?? '';

  Future<void> _readExcel() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final bytes = picked.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'تعذر قراءة ملف Excel.');
      return;
    }
    setState(() { _busy = true; _error = null; _sourceName = picked.files.single.name; });
    try {
      final workbook = TableParser.decodeBytes(Uint8List.fromList(bytes));
      if (workbook.tables.isEmpty) throw Exception('الملف لا يحتوي على ورقة بيانات.');
      final rows = workbook.tables.values.first.rows;
      final parsed = <String, String>{};

      // Preferred format: two columns, field name then value.
      for (final row in rows) {
        if (row.length < 2) continue;
        final key = _fieldForLabel(_cell(row, 0));
        final value = _cell(row, 1);
        if (key != null && value.isNotEmpty) parsed[key] = value;
      }

      // Also accept a table whose first row contains field headings.
      if (parsed.isEmpty && rows.isNotEmpty) {
        final header = rows.first.map((cell) => cell?.value?.toString() ?? '').toList();
        final columns = <int, String>{};
        for (var i = 0; i < header.length; i++) {
          final key = _fieldForLabel(header[i]);
          if (key != null) columns[i] = key;
        }
        if (columns.isNotEmpty && rows.length > 1) {
          final data = rows[1];
          for (final entry in columns.entries) {
            final value = _cell(data, entry.key);
            if (value.isNotEmpty) parsed[entry.value] = value;
          }
        }
      }

      if (parsed.isEmpty) {
        throw Exception('لم أجد بيانات معروفة. استخدم عموداً أول لاسم الحقل وعموداً ثانياً للقيمة، أو عناوين الحقول في الصف الأول.');
      }
      for (final entry in parsed.entries) {
        _controllers[entry.key]!.text = entry.value;
      }
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _continue() {
    final values = <String, String>{
      for (final entry in _controllers.entries)
        if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text.trim(),
    };
    if (values.isEmpty) {
      setState(() => _error = 'لم يتم استخراج أي بيانات. أدخل بيانات أو اختر ملفاً آخر.');
      return;
    }
    Navigator.pop(context, values);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد معلومات المتجر')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text('استخرج بيانات متجرك من صورة أو ملف Excel. القراءة تتم على الهاتف، ولا يتم حفظ أي معلومة قبل مراجعتها والضغط على حفظ معلومات المتجر.'),
          ),
        ),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _readImage(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('تصوير'),
          )),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _readImage(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('من المعرض'),
          )),
        ]),
        OutlinedButton.icon(
          onPressed: _busy ? null : _readExcel,
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('استيراد ملف Excel (.xlsx)'),
        ),
        if (_sourceName != null) Text('المصدر: $_sourceName', textAlign: TextAlign.center),
        if (_busy) const Padding(
          padding: EdgeInsets.all(20),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text('جارٍ استخراج البيانات...')]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        if (_controllers.values.any((controller) => controller.text.isNotEmpty)) ...[
          const SizedBox(height: 12),
          const Text('راجع البيانات وعدّلها قبل المتابعة', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final entry in _fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _controllers[entry.key],
                keyboardType: entry.key == 'phone' ? TextInputType.phone : TextInputType.text,
                maxLines: entry.key == 'address' || entry.key == 'tagline' || entry.key == 'returnPolicy' ? 2 : 1,
                decoration: InputDecoration(
                  labelText: entry.value.first,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: _busy ? null : _continue,
            icon: const Icon(Icons.check),
            label: const Text('اعتماد البيانات ومراجعتها في صفحة المتجر'),
          ),
        ],
        if (_rawText.isNotEmpty)
          ExpansionTile(
            title: const Text('عرض النص المستخرج من الصورة'),
            children: [SelectableText(_rawText)],
          ),
      ],
    ),
  );
}
