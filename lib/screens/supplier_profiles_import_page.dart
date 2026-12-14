// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:typed_data';

import 'package:table_parser/table_parser.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

class SupplierProfilesImportPage extends StatefulWidget {
  const SupplierProfilesImportPage({super.key});

  @override
  State<SupplierProfilesImportPage> createState() => _SupplierProfilesImportPageState();
}

class _SupplierProfilesImportPageState extends State<SupplierProfilesImportPage> {
  static const _fields = <String, List<String>>{
    'name': ['اسم المورد', 'اسم الشركة', 'اسم المؤسسة', 'اسم التاجر', 'المورد', 'الشركة', 'المؤسسة', 'fournisseur', 'nom', 'nom fournisseur', 'nom commercial', 'raison sociale', 'dénomination sociale', 'denomination sociale', 'société', 'societe', 'entreprise', 'supplier', 'supplier name', 'vendor', 'vendor name', 'company', 'company name', 'business name', 'name'],
    'phone': ['الهاتف', 'رقم الهاتف', 'الهاتف المحمول', 'telephone', 'téléphone', 'tel', 'mobile', 'gsm', 'phone'],
    'address': ['العنوان', 'عنوان المورد', 'adresse', 'address'],
    'email': ['البريد الالكتروني', 'البريد الإلكتروني', 'email', 'e-mail'],
    'nif': ['الرقم الجبائي', 'رقم التعريف الجبائي', 'nif'],
    'rc': ['السجل التجاري', 'رقم السجل التجاري', 'registre du commerce', 'rc'],
    'nis': ['nis'],
    'note': ['ملاحظات', 'ملاحظة', 'note', 'notes', 'observation'],
  };

  final _picker = ImagePicker();
  final List<Map<String, TextEditingController>> _records = [];
  bool _busy = false;
  String? _error;
  String? _sourceName;
  String _rawText = '';

  String _normalize(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result.replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا');
  }

  String _cleanKey(String value) => _normalize(value).toLowerCase().trim()
      .replaceAll(RegExp(r'[:：#*]+'), '')
      .replaceAll(RegExp(r'[\s_\-./]+'), '');

  String? _fieldForLabel(String label) {
    final key = _cleanKey(label);
    for (final entry in _fields.entries) {
      if (entry.value.any((alias) => _cleanKey(alias) == key)) return entry.key;
    }
    return null;
  }

  String _cell(List<dynamic> row, int index) =>
      index < 0 || index >= row.length ? '' : row[index]?.toString().trim() ?? '';

  Map<String, String> _parseLabeledText(String text) {
    final values = <String, String>{};
    for (final line in _normalize(text).split(RegExp(r'\r?\n'))) {
      final match = RegExp(r'^\s*(.{2,45}?)\s*[:：=]\s*(.{1,})\s*$').firstMatch(line);
      if (match == null) continue;
      final key = _fieldForLabel(match.group(1) ?? '');
      final value = (match.group(2) ?? '').trim();
      if (key != null && value.isNotEmpty) values[key] = value;
    }
    return values;
  }

  void _setRecords(List<Map<String, String>> values) {
    for (final record in _records) {
      for (final controller in record.values) { controller.dispose(); }
    }
    _records.clear();
    for (final value in values) {
      _records.add({
        for (final key in _fields.keys) key: TextEditingController(text: value[key] ?? ''),
      });
    }
    if (mounted) setState(() {});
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
      final values = _parseLabeledText(text);
      if ((values['name'] ?? '').isEmpty) {
        _error = 'لم أتعرف على اسم المورد بوضوح. تأكد أن الاسم وتسمياته ظاهرة في الصورة، ثم جرّب صورة أوضح.';
      } else {
        _setRecords([values]);
      }
    } catch (e) {
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _readExcel() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['xlsx'], withData: true,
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
      if (rows.isEmpty) throw Exception('ورقة Excel فارغة.');

      // Format B first: a table with one supplier per row and field names in the header.
      // This must run before key/value parsing; otherwise a header row like
      // "Nom | Téléphone | Adresse" can be mistaken for a supplier named "Téléphone".
      var headerIndex = -1;
      final columns = <int, String>{};
      for (var r = 0; r < rows.length && r < 15; r++) {
        final candidate = <int, String>{};
        for (var c = 0; c < rows[r].length; c++) {
          final key = _fieldForLabel(_cell(rows[r], c));
          if (key != null) candidate[c] = key;
        }
        if (candidate.containsValue('name') && candidate.length >= 2) {
          headerIndex = r;
          columns
            ..clear()
            ..addAll(candidate);
          break;
        }
      }

      if (headerIndex >= 0) {
        final parsed = <Map<String, String>>[];
        for (var r = headerIndex + 1; r < rows.length; r++) {
          final item = <String, String>{};
          for (final entry in columns.entries) {
            final value = _cell(rows[r], entry.key);
            if (value.isNotEmpty) item[entry.value] = value;
          }
          if ((item['name'] ?? '').isNotEmpty) parsed.add(item);
        }
        if (parsed.isEmpty) {
          throw Exception('لم أجد صفوف موردين بعد صف العناوين.');
        }
        _setRecords(parsed);
        return;
      }

      // Format A: one supplier, two columns (field name / value).
      final one = <String, String>{};
      for (final row in rows) {
        if (row.length < 2) continue;
        final key = _fieldForLabel(_cell(row, 0));
        final value = _cell(row, 1);
        if (key != null && value.isNotEmpty) one[key] = value;
      }
      if (one['name']?.isNotEmpty == true) {
        _setRecords([one]);
        return;
      }

      throw Exception('لم أجد صف عناوين يحتوي على اسم المورد، ولا تنسيق الحقل والقيمة لمورد واحد.');

    } catch (e) {
      _error = 'تعذر استيراد الملف: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, String>> _collect() => _records.map((record) => {
    for (final entry in record.entries) entry.key: entry.value.text.trim(),
  }).where((record) => (record['name'] ?? '').isNotEmpty).toList();

  @override
  void dispose() {
    for (final record in _records) {
      for (final controller in record.values) { controller.dispose(); }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد بيانات الموردين')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('استيراد معلومات الموردين مثل معلومات المتجر', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('الصورة لمورد واحد في كل مرة، وExcel لمورد واحد أو قائمة موردين كاملة. راجع البيانات قبل الحفظ.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _readImage(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined), label: const Text('تصوير بيانات مورد'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _readImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined), label: const Text('اختيار صورة من المعرض'),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _readExcel,
              icon: const Icon(Icons.table_view_outlined), label: const Text('استيراد قائمة من Excel'),
            ),
            if (_sourceName != null) Text('الملف: $_sourceName', style: const TextStyle(fontSize: 12)),
            if (_busy) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          ]),
        )),
        if (_records.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('الموردون المكتشفون: ${_records.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (var i = 0; i < _records.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text('المورد ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () {
                      final removed = _records.removeAt(i);
                      for (final controller in removed.values) { controller.dispose(); }
                      setState(() {});
                    }, icon: const Icon(Icons.delete_outline)),
                  ]),
                  for (final field in _fields.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: TextField(
                        controller: _records[i][field.key],
                        decoration: InputDecoration(
                          labelText: field.value.first,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _collect().isEmpty ? null : () => Navigator.pop(context, _collect()),
            icon: const Icon(Icons.check_circle_outline),
            label: Text('مراجعة وحفظ ${_collect().length} مورد'),
          ),
        ],
        if (_rawText.isNotEmpty) ExpansionTile(
          title: const Text('عرض النص المستخرج من الصورة'),
          children: [Padding(padding: const EdgeInsets.all(12), child: SelectableText(_rawText))],
        ),
      ],
    ),
  );
}
