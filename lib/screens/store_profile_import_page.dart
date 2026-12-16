// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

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
    'ai': ['ai', "article d'imposition"],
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
      final match = RegExp(r'^\s*(.{2,55}?)\s*[:：=|]\s*(.{1,})\s*$').firstMatch(line);
      if (match == null) continue;
      final key = _fieldForLabel(match.group(1) ?? '');
      final value = (match.group(2) ?? '').trim();
      if (key != null && value.isNotEmpty) result[key] = value;
    }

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

  Future<String> _runOcr(String path) => TesseractOcr.extractText(
    path,
    config: const OCRConfig(
      language: 'ara+fra+eng',
      engine: OCREngine.tesseract,
      options: {'preserve_interword_spaces': '1'},
    ),
  );

  String _cleanCropText(String value) => value
      .replaceAll('|', ' ')
      .replaceAll('[', ' ')
      .replaceAll(']', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // The Matjari store-card template places values in a fixed left column.
  // Read each value cell separately so decorative labels/backgrounds do not
  // confuse Tesseract's line ordering. Generic images still use full-page OCR.
  Future<Map<String, String>> _readMatjariCard(img.Image source) async {
    final ratio = source.width / source.height;
    // Support both the original near-square card and the newer landscape
    // Matjari card. The previous narrow ratio gate skipped landscape images.
    final isLandscapeCard = ratio >= 1.30 && ratio <= 1.70 &&
        source.width >= 1000 && source.height >= 650;
    final isSquareCard = ratio >= 0.86 && ratio <= 0.94 &&
        source.width >= 800 && source.height >= 900;
    if (!isLandscapeCard && !isSquareCard) return {};

    final directory = await getTemporaryDirectory();
    final values = <String, String>{};
    final rows = isLandscapeCard
        ? <String, List<double>>{
            // Store name is the large heading above the contact table.
            'name': [0.075, 0.285],
            'address': [0.365, 0.462],
            'phone': [0.468, 0.562],
            'email': [0.572, 0.665],
            'tvaRate': [0.675, 0.775],
          }
        : <String, List<double>>{
            'name': [0.392, 0.463],
            'address': [0.466, 0.537],
            'phone': [0.543, 0.612],
            'email': [0.619, 0.690],
            'tvaRate': [0.697, 0.776],
          };

    for (final entry in rows.entries) {
      final x = (source.width * (isLandscapeCard && entry.key == 'name' ? 0.18 : 0.035)).round();
      final y = (source.height * entry.value[0]).round();
      final width = (source.width * (isLandscapeCard && entry.key == 'name' ? 0.64 : 0.58)).round();
      final height = (source.height * (entry.value[1] - entry.value[0])).round();
      final crop = img.copyCrop(source, x: x, y: y, width: width, height: height);
      final enlarged = img.copyResize(crop, width: crop.width * 3);
      img.grayscale(enlarged);
      final path = '${directory.path}/matjari_ocr_${entry.key}.png';
      await File(path).writeAsBytes(img.encodePng(enlarged), flush: true);
      final recognized = _cleanCropText(await _runOcr(path));
      if (recognized.isNotEmpty) {
        if (entry.key == 'tvaRate') {
          final match = RegExp(r'([0-9]{1,2}(?:[.,][0-9]+)?)\\s*%?').firstMatch(_normalize(recognized));
          if (match != null) values['tvaRate'] = '${match.group(1)!.replaceAll(',', '.')}%';
        } else if (entry.key == 'phone') {
          final match = RegExp(r'0[5-7](?:[ .-]?\\d){8}').firstMatch(_normalize(recognized));
          if (match != null) values['phone'] = match.group(0)!.replaceAll(RegExp(r'[ .-]'), '');
        } else if (entry.key == 'email') {
          final match = RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}', caseSensitive: false).firstMatch(recognized);
          if (match != null) values['email'] = match.group(0)!;
        } else {
          values[entry.key] = recognized;
        }
      }
    }

    // Footer location differs slightly between the square and landscape cards.
    final footer = img.copyCrop(
      source,
      x: (source.width * (isLandscapeCard ? 0.20 : 0.20)).round(),
      y: (source.height * (isLandscapeCard ? 0.82 : 0.82)).round(),
      width: (source.width * 0.78).round(),
      height: (source.height * 0.13).round(),
    );
    final footerLarge = img.copyResize(footer, width: footer.width * 2);
    img.grayscale(footerLarge);
    final footerPath = '${directory.path}/matjari_ocr_footer.png';
    await File(footerPath).writeAsBytes(img.encodePng(footerLarge), flush: true);
    final thanks = _cleanCropText(await _runOcr(footerPath));
    if (thanks.isNotEmpty) values['thanks'] = thanks;
    return values;
  }

  Future<void> _readImage(ImageSource source) async {
    final file = await _picker.pickImage(source: source, imageQuality: 100);
    if (file == null || !mounted) return;
    setState(() { _busy = true; _error = null; _sourceName = file.name; });
    try {
      final bytes = await File(file.path).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw Exception('تعذر فتح الصورة لمعالجتها.');

      // Upscale and convert to grayscale before the general OCR pass.
      final normalizedImage = img.copyResize(
        decoded,
        width: decoded.width < 1600 ? 1600 : decoded.width,
      );
      img.grayscale(normalizedImage);
      final directory = await getTemporaryDirectory();
      final preparedPath = '${directory.path}/matjari_ocr_full.png';
      await File(preparedPath).writeAsBytes(img.encodePng(normalizedImage), flush: true);
      final text = await _runOcr(preparedPath);
      _rawText = text;

      final parsed = _parseText(text);
      final cardValues = await _readMatjariCard(decoded);
      for (final entry in cardValues.entries) {
        if (entry.value.trim().isNotEmpty) parsed[entry.key] = entry.value.trim();
      }

      if (parsed.isEmpty) {
        _error = 'لم أتعرف على بيانات واضحة. جرّب صورة مستقيمة وواضحة أو استورد ملف Excel.';
      } else {
        for (final entry in parsed.entries) {
          _controllers[entry.key]!.text = entry.value;
        }
        if (cardValues.isNotEmpty) {
          _rawText = '$_rawText\n\n--- قراءة خلايا بطاقة المتجر ---\n${cardValues.entries.map((e) => '${e.key}: ${e.value}').join('\n')}';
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

      for (final row in rows) {
        if (row.length < 2) continue;
        final key = _fieldForLabel(_cell(row, 0));
        final value = _cell(row, 1);
        if (key != null && value.isNotEmpty) parsed[key] = value;
      }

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
