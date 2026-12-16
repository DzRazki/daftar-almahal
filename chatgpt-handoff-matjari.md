# مهمة تطوير: تطبيق «متجري» (Matjari) – Flutter

## السياق
- تطبيق Flutter عربي (RTL) لإدارة المحلات: مبيعات، مخزون، زبائن، موردون، فواتير PDF، نسخ احتياطي JSON.
- اسم الحزمة `daftar_almahal` (الاسم القديم «دفتر المحل»، والاسم الحالي «متجري / Matjari»).
- قاعدة بيانات `sqflite` (النسخة 13)، OCR عبر `tesseract_ocr ^0.6.0`، معالجة صور `image ^4.3.0`، ملفات Excel عبر `table_parser`.
- السوق المستهدف: الجزائر (NIF / RC / NIS / TVA، عملة «دج»، أرقام تبدأ بـ 05/06/07).
- البناء عبر GitHub Actions: يولّد مجلد `android/` بـ `flutter create` في كل بناء، ويحمّل ملفات tessdata (`ara`, `fra`, `eng`) إلى `assets/tessdata/`.

## قواعد العمل
- أعد لي **الملفات كاملة** (لا مقتطفات) بعد التعديل، مع ذكر مسار كل ملف.
- لا تغيّر مخطط قاعدة البيانات إلا إذا طلبت منك ذلك صراحة، وإن لزم فأضف هجرة (`onUpgrade`) ورفع رقم النسخة وحدّث `exportData`/`importData` والاختبارات.
- أبقِ نصوص الواجهة بالعربية، وأبقِ الكود متوافقاً مع `flutter analyze` (القواعد في `analysis_options.yaml`: `prefer_const_constructors`, `use_build_context_synchronously`, `avoid_print`).
- لم أستطع تشغيل Flutter عند كتابة الملفات المرفقة، فلم تُبنَ ولم تُختبر. **أول مهمة: شغّل `flutter analyze` و`flutter test` وأصلح أي خطأ بناء.** نقطة تحقق خاصة: وجود `img.bakeOrientation` في `image ^4.3.0`، واستخدام `compute` من `package:flutter/foundation.dart`.

---

## أولاً: ما تم إصلاحه (الأكواد مرفقة في آخر هذا الملف)
مشكلة: عند رفع صورة (بطاقة المتجر، فاتورة، بطاقة مورّد) لا يتعرف OCR على أسماء الحقول ولا تُملأ الحقول.

الأسباب والإصلاحات:
1. **القص الثابت لبطاقة متجري** (`_readMatjariCard` في صفحة المتجر) كان يُفعَّل لأي صورة نسبتها بين 1.30 و1.70 (وهي نسبة صور الهاتف 4:3)، فيستبدل القيم الصحيحة بنص عشوائي. الآن لا يُعتمد إلا إذا خرج هاتف أو بريد صالح من القص.
2. **مطابقة أسماء الحقول صارمة**: كانت تشترط `:` وأن يأتي الاسم أولاً، ومقارنة حرفية بعد طي الهمزات فقط. الآن: `LabelParser` المشترك يقبل (أ) `الاسم : القيمة`، (ب) `القيمة : الاسم` بترتيب RTL المعكوس، (ج) الاسم والقيمة بمسافات فقط، (د) الاسم في سطر والقيمة في السطر التالي. ويطوي الهمزات و`ى/ي` و`ة/ه` والتشكيل والتطويل والحروف الفرنسية المنبّرة عند مقارنة **الأسماء فقط** (لا القيم).
3. كانت بعض الأسماء لا تطابق أبداً (مثل «البريد الإلكتروني») لأن الأسماء البديلة تحتوي همزة بينما النص طُوي إلى بدونها.
4. **إعادة ترميز الصورة تحذف EXIF**، فتصل صور الكاميرا الرأسية مقلوبة إلى OCR. أُضيف `bakeOrientation`.
5. صور 12MP+ كانت تُعالج على الخيط الرئيسي وتستهلك ذاكرة كبيرة: صارت تُصغَّر إلى 2400 بكسل، وصفحتا الفاتورة والمورّد تجهّزان الصورة عبر `compute` (خيط خلفي) في `prepareImageForOcr`.
6. إذا أرجع OCR نصاً فارغاً تظهر رسالة تشير إلى احتمال غياب `assets/tessdata`.
7. صفحة الفاتورة: مسح بيانات المورّد القديمة عند كل قراءة، وتجاهل أسطر الأصناف التي هي حقول مسمّاة/بريد/تواريخ/أرقام طويلة.

---

## ثانياً: نقاط يجب إصلاحها (مرتبة حسب الأولوية)

### أ) أمان (أولوية عالية)
1. **قفل PIN لا يغطي الشاشات المفتوحة**: `PinGate` في `lib/security/pin_gate.dart` موضوع كـ `home`، وعند `AppLifecycleState.paused` يعرض شاشة القفل داخل `home` فقط، فتبقى أي Route مدفوعة فوقه (تفاصيل زبون، فاتورة، مخزون…) ظاهرة. الحل: نقل القفل إلى `MaterialApp.builder` ليغطي الـ Navigator كله (مثلاً `Stack` يضع شاشة القفل فوق `child`)، مع إبقاء `Directionality` RTL.
2. **ضعف تخزين الـ PIN**: `SHA-256` بلا salt لرمز 4–6 أرقام في `SharedPreferences` (في `pin_gate.dart` و`settings_screen.dart` السطور ~166 و~176 و~189). المطلوب: salt عشوائي + PBKDF2 (أو ما يماثله)، وتخزين القيمة في `flutter_secure_storage`، وتأخير متصاعد/قفل مؤقت بعد محاولات خاطئة، مع ترحيل الرمز القديم تلقائياً.
3. **النسخة الاحتياطية والاسترجاع بلا PIN**: اطلب PIN قبل `_backup` و`_restore` في `settings_screen.dart`.
4. **ملف النسخة الاحتياطية المؤقت** (يحتوي كل البيانات) يبقى في مجلد temp بعد المشاركة: احذفه بعد `Share`.

### ب) سلامة البيانات
5. **`importData` في `lib/db/app_database.dart` مدمّر**: يحذف كل الجداول ثم يُدرج. المطلوب: نسخة احتياطية تلقائية قبل الاسترجاع، والتحقق من الملف وصفوفه قبل أي حذف، ورسالة خطأ مفهومة بدل `تعذرت العملية: $e`.
6. فحص `version` في `importData` سلسلة طويلة من `!=`، والرقم 13 مكتوب يدوياً في `exportData` و`onCreate`. استبدلها بثابت واحد `kSchemaVersion` وشرط `1 <= v <= kSchemaVersion`.
7. المبالغ `REAL/double` مع مقارنات مثل `paid > total` في `createSaleCart`: قرّب إلى منزلتين (أو خزّن سنتيمات كأعداد صحيحة) قبل المقارنة والتخزين.
8. **لا توجد عملية إلغاء أو إرجاع فاتورة بيع** (يوجد مرتجع للموردين فقط). أضفها مع إعادة المخزون وتعديل دين الزبون في transaction واحدة.
9. `deleteCustomer` يحذف سجلات الزبون بصمت بينما تبقى المبيعات بـ `customer_id = NULL` ويضيع الدين: أضف تحذيراً أو امنع الحذف إذا كان عليه رصيد.
10. (تصميم، أولوية منخفضة) مصدران لحقيقة المخزون: `products.quantity` و`stock_batches.remaining_quantity` مع حساب «legacy» بالفرق. فكّر بتوحيدها على الدفعات.

### ج) البناء والنشر
11. أضف مجلد `android/` إلى المستودع بدل توليده في CI: اسم التطبيق الظاهر (الآن يصبح `daftar_almahal` لأن `android:label` يأتي من `--project-name`)، ومعرّف الحزمة `com.dzrazki.daftar_almahal` القديم، وتوقيع release بـ keystore من GitHub Secrets (الحالي يوقّع بمفتاح debug ولا يصلح لـ Google Play)، ثم أزل سكربتات Python التي تحقن الأذونات والـ Receivers و`sed` لـ `compileSdk` و desugaring.
12. `assets/tessdata/` غير موجود في المستودع (يُحمَّل في CI فقط)، فـ `flutter run` محلياً يفشل لأن `pubspec.yaml` يشير إليه. أضف سكربت تحميل وتعليمات في `README.md`.
13. احذف `.github/workflows/import-professional-v4.yml` (أداة ترحيل مؤقتة).

### د) هوية واسم
14. استبدل «دفتر المحل» بـ «متجري» في: `lib/security/pin_gate.dart`، `lib/main.dart` (`FontResolver.preload`)، `lib/services/report_service.dart` (السطور 25 و36 و46 و101)، `lib/screens/reports_screen.dart`، `lib/screens/settings_screen.dart` (أسماء ملفات النسخة والتصدير ونصوص المشاركة)، `lib/screens/customer_detail_screen.dart` (رسالة تذكير WhatsApp وكشف الحساب). استخدم `AppBrand.nameArabic` بدل النص الثابت. اترك قيمة `format: 'daftar-almahal-backup'` واسم ملف قاعدة البيانات كما هما حفاظاً على التوافق مع النسخ الاحتياطية الموجودة (أو أضف قبولاً للاسمين).

### هـ) جودة وتنظيف
15. ثلاث مكتبات PDF معاً (`pdf`+`printing`، `flutter_pdf_export`، `flutter_native_html_to_pdf`): اختر واحدة.
16. أصول غير مستخدمة: `assets/images/home_dashboard.png` (2 MB) و`matjari_supermarket_bg.webp`؛ و`matjari_splash.png` (2.4 MB) يُضغط أو يُحوَّل إلى WebP. شعار التطبيق JPG يُستخدم كـ adaptive icon: استبدله بـ PNG شفاف للـ foreground.
17. في `lib/main.dart`: `SafeArea` حول التطبيق كله في `builder` يمنع الـ AppBar من التمدد تحت شريط الحالة، و`Directionality` حول `HomeScreen` زائدة لأن `locale` عربي.
18. `catch (_) {}` الصامتة (`invoice_html_pdf_service.dart:30`، `reports_screen.dart:47`، `supplier_return_form_page.dart:86`، `main.dart`): سجّل الخطأ على الأقل.
19. رقم WhatsApp في `customer_detail_screen.dart` مبني على الجزائر فقط (`0` → `213`) ولا يعالج الصيغة `00…`؛ والعملة «دج» ثابتة في الكود (مثل تصدير Excel). اجعل رمز الدولة والعملة إعدادين في معلومات المتجر.
20. `lib/db/app_database.dart` بحجم ~1800 سطر: قسّمه إلى repositories (مبيعات، مشتريات، موردون، مخزون…).

### و) OCR – ما بقي
21. اجعل `store_profile_import_page.dart` يستخدم `LabelParser` المشترك بدل نسخته الخاصة من `_normalize/_cleanKey/_parseText` (حالياً منطق مكرر في ملفين). أبقِ `wholeLineFields: {'thanks'}` و`needsDigit: {'nif','rc','nis','ai','rib','phone','tvaRate'}` عند الإنشاء.
22. أسطر الأصناف في `invoice_photo_import_page.dart` (`_parseRecognizedText`): تفترض الترتيب «صنف، كمية، سعر» وتفصل الأرقام ذات فواصل الآلاف (`1 250,00` تُقرأ رقمين). حسّنها (تجميع الآلاف، التعرف على ترتيب الأعمدة من سطر الترويسة `Qté / PU / Montant` أو `الكمية / السعر`، والتحقق أن `الكمية × السعر ≈ المبلغ` عندما يتوفر عمود المبلغ).
23. OCR بـ `ara+fra+eng` معاً مع `tessdata_fast` أقل دقة؛ جرّب تشغيل مرحلتين (لغة حسب اتجاه السطر) أو `tessdata_best` للعربية، و`psm` مناسب للجداول (6 أو 4) عبر `options`.
24. احذف ملفات `ocr_*.png` و`matjari_ocr_*.png` المؤقتة بعد انتهاء القراءة.
25. أضف اختبارات وحدة لـ `LabelParser` (Dart صرف) بنصوص OCR واقعية: عربي RTL معكوس، فرنسي بلا `:`، اسم في سطر وقيمة في الذي يليه، رقم NIF من 15 رقماً، ونص لا يحتوي أي حقل (يجب أن تكون النتيجة فارغة).

---

## ثالثاً: الأكواد الكاملة للملفات المعدّلة
(انسخ كل ملف إلى مساره كما هو، ثم نفّذ `flutter analyze`.)

### `lib/utils/ocr_text_parser.dart` (ملف جديد)

```dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Finds "field label -> value" pairs in OCR text.
///
/// Handles "label : value", reversed right-to-left order "value : label",
/// labels separated from values only by spaces (table cells), and a label on
/// its own line with the value on the next line. Label matching ignores
/// hamza/ى/ة variants, Arabic diacritics and French accents.
class LabelParser {
  LabelParser(
    Map<String, List<String>> fields, {
    this.needsDigit = const {},
    this.wholeLineFields = const {},
    this.useFallbacks = false,
  }) : _fieldNames = fields.keys.toSet() {
    for (final entry in fields.entries) {
      for (final alias in entry.value) {
        _aliasIndex.putIfAbsent(cleanKey(alias), () => entry.key);
      }
    }
  }

  /// Fields whose value must contain a digit (phone, NIF, RC...).
  final Set<String> needsDigit;

  /// Fields whose value is the entire line (e.g. a thank-you sentence).
  final Set<String> wholeLineFields;

  /// Also pick e-mail / phone / website from anywhere in the text when the
  /// matching field exists. Use only when the text describes a single party.
  final bool useFallbacks;

  final Set<String> _fieldNames;
  final Map<String, String> _aliasIndex = {};

  /// Converts Arabic-Indic and Persian digits. Safe for values.
  String normalizeDigits(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  /// Aggressive folding used only to compare labels, never for values.
  String cleanKey(String value) {
    final key = normalizeDigits(value).toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0640]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[àâä]'), 'a')
        .replaceAll(RegExp('[îï]'), 'i')
        .replaceAll(RegExp('[ôö]'), 'o')
        .replaceAll(RegExp('[ûùü]'), 'u')
        .replaceAll('ç', 'c');
    return key
        .replaceAll(RegExp(r'[:：#*]+'), '')
        .replaceAll(RegExp(r'[\s_\-./]+'), '');
  }

  String? fieldForLabel(String label) => _aliasIndex[cleanKey(label)];

  Map<String, String> parse(String text) {
    final normalized = normalizeDigits(text);
    final result = <String, String>{};
    final lines = normalized
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    bool put(String? key, String rawValue) {
      if (key == null) return false;
      final value = rawValue.replaceFirst(RegExp(r'^[\s:：=\-|]+'), '').trim();
      if (value.isEmpty) return false;
      if (needsDigit.contains(key) && !RegExp(r'\d').hasMatch(value)) return false;
      result.putIfAbsent(key, () => value);
      return true;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      final sep = RegExp(r'^(.+?)\s*[:：=|]\s*(.+)$').firstMatch(line);
      if (sep != null) {
        if (put(fieldForLabel(sep.group(1)!), sep.group(2)!)) continue;
        if (put(fieldForLabel(sep.group(2)!), sep.group(1)!)) continue;
      }

      final words = line.split(RegExp(r'\s+'));
      final maxLabel = words.length - 1 < 4 ? words.length - 1 : 4;
      var done = false;
      for (var k = maxLabel; k >= 1 && !done; k--) {
        final head = fieldForLabel(words.take(k).join(' '));
        done = put(head, wholeLineFields.contains(head) ? line : words.skip(k).join(' '));
        if (!done) {
          final tail = fieldForLabel(words.skip(words.length - k).join(' '));
          done = put(tail, words.take(words.length - k).join(' '));
        }
      }
      if (done) continue;

      final alone = fieldForLabel(line);
      if (alone != null && i + 1 < lines.length && fieldForLabel(lines[i + 1]) == null) {
        if (put(alone, lines[i + 1])) i++;
      }
    }

    if (useFallbacks) {
      if (_fieldNames.contains('email')) {
        final email = RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false)
            .firstMatch(normalized);
        if (email != null) result.putIfAbsent('email', () => email.group(0)!);
      }
      if (_fieldNames.contains('website')) {
        final website = RegExp(r'(?:https?://|www\.)[^\s]+', caseSensitive: false)
            .firstMatch(normalized);
        if (website != null) result.putIfAbsent('website', () => website.group(0)!);
      }
      if (_fieldNames.contains('phone')) {
        final phone = RegExp(r'(?<!\d)(0[2-7](?:[ .-]?\d){8})(?!\d)').firstMatch(normalized);
        if (phone != null) {
          result.putIfAbsent('phone', () => phone.group(0)!.replaceAll(RegExp(r'[ .-]'), ''));
        }
      }
    }
    return result;
  }
}

/// Prepares a camera/gallery photo for Tesseract: applies the EXIF rotation
/// (re-encoding drops it), caps huge photos, upscales small ones and converts
/// to grayscale. Runs in a background isolate. Falls back to the original path
/// if anything fails.
Future<String> prepareImageForOcr(String path) async {
  try {
    final directory = await getTemporaryDirectory();
    final out = '${directory.path}/ocr_${DateTime.now().microsecondsSinceEpoch}.png';
    final ok = await compute(_prepareImage, <String>[path, out]);
    return ok ? out : path;
  } catch (_) {
    return path;
  }
}

bool _prepareImage(List<String> args) {
  final decoded = img.decodeImage(File(args[0]).readAsBytesSync());
  if (decoded == null) return false;
  var image = img.bakeOrientation(decoded);
  if (image.width > 2400) {
    image = img.copyResize(image, width: 2400);
  } else if (image.width < 1600) {
    image = img.copyResize(image, width: 1600);
  }
  img.grayscale(image);
  File(args[1]).writeAsBytesSync(img.encodePng(image));
  return true;
}

```

### `lib/screens/store_profile_import_page.dart` (معدّل)

```dart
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
  final Map<String, String> _aliasIndex = {};
  String _rawText = '';
  String? _error;
  String? _sourceName;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final entry in _fields.entries) {
      _controllers[entry.key] = TextEditingController();
      for (final alias in entry.value) {
        _aliasIndex.putIfAbsent(_cleanKey(alias), () => entry.key);
      }
    }
  }

  // Digits only: safe for values (names, addresses) because it never alters letters.
  String _normalize(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  // Aggressive folding used ONLY to compare field labels, so that OCR variants
  // (hamza, ى/ي, ة/ه, diacritics, French accents) still match the aliases.
  String _cleanKey(String value) {
    final key = _normalize(value).toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0640]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[àâä]'), 'a')
        .replaceAll(RegExp('[îï]'), 'i')
        .replaceAll(RegExp('[ôö]'), 'o')
        .replaceAll(RegExp('[ûùü]'), 'u')
        .replaceAll('ç', 'c');
    return key
        .replaceAll(RegExp(r'[:：#*]+'), '')
        .replaceAll(RegExp(r'[\s_\-./]+'), '');
  }

  String? _fieldForLabel(String label) => _aliasIndex[_cleanKey(label)];

  static const _needsDigit = {'nif', 'rc', 'nis', 'ai', 'rib', 'phone', 'tvaRate'};

  Map<String, String> _parseText(String text) {
    final normalized = _normalize(text);
    final result = <String, String>{};
    final lines = normalized
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    bool put(String? key, String rawValue) {
      if (key == null) return false;
      final value = rawValue.replaceFirst(RegExp(r'^[\s:：=\-|]+'), '').trim();
      if (value.isEmpty) return false;
      if (_needsDigit.contains(key) && !RegExp(r'\d').hasMatch(value)) return false;
      result.putIfAbsent(key, () => value);
      return true;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      // 1) "label : value", or "value : label" when OCR reverses RTL text.
      final sep = RegExp(r'^(.+?)\s*[:：=|]\s*(.+)$').firstMatch(line);
      if (sep != null) {
        if (put(_fieldForLabel(sep.group(1)!), sep.group(2)!)) continue;
        if (put(_fieldForLabel(sep.group(2)!), sep.group(1)!)) continue;
      }

      // 2) Label and value separated only by spaces (table cells, no colon).
      final words = line.split(RegExp(r'\s+'));
      final maxLabel = words.length - 1 < 4 ? words.length - 1 : 4;
      var done = false;
      for (var k = maxLabel; k >= 1 && !done; k--) {
        final head = _fieldForLabel(words.take(k).join(' '));
        done = put(head, head == 'thanks' ? line : words.skip(k).join(' '));
        if (!done) {
          final tail = _fieldForLabel(words.skip(words.length - k).join(' '));
          done = put(tail, words.take(words.length - k).join(' '));
        }
      }
      if (done) continue;

      // 3) Label alone on its line, value on the next line.
      final alone = _fieldForLabel(line);
      if (alone != null && i + 1 < lines.length && _fieldForLabel(lines[i + 1]) == null) {
        if (put(alone, lines[i + 1])) i++;
      }
    }

    final email = RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false)
        .firstMatch(normalized);
    if (email != null) result.putIfAbsent('email', () => email.group(0)!);

    final website = RegExp(r'(?:https?://|www\.)[^\s]+', caseSensitive: false)
        .firstMatch(normalized);
    if (website != null) result.putIfAbsent('website', () => website.group(0)!);

    final phone = RegExp(r'(?<!\d)(0[2-7](?:[ .-]?\d){8})(?!\d)').firstMatch(normalized);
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
          final match = RegExp(r'([0-9]{1,2}(?:[.,][0-9]+)?)\s*%?').firstMatch(_normalize(recognized));
          if (match != null) values['tvaRate'] = '${match.group(1)!.replaceAll(',', '.')}%';
        } else if (entry.key == 'phone') {
          final match = RegExp(r'0[5-7](?:[ .-]?\d){8}').firstMatch(_normalize(recognized));
          if (match != null) values['phone'] = match.group(0)!.replaceAll(RegExp(r'[ .-]'), '');
        } else if (entry.key == 'email') {
          final match = RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false).firstMatch(recognized);
          if (match != null) values['email'] = match.group(0)!;
        } else {
          values[entry.key] = recognized;
        }
      }
    }

    // The fixed crops only make sense on the real Matjari card. Any other photo
    // with a similar aspect ratio (e.g. a 4:3 phone shot) yields junk that would
    // overwrite good values, so require one validated value (phone or email).
    if (!values.containsKey('phone') && !values.containsKey('email')) return {};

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
      final original = img.decodeImage(bytes);
      if (original == null) throw Exception('تعذر فتح الصورة لمعالجتها.');
      // Re-encoding drops EXIF, so apply the camera rotation first (otherwise
      // portrait photos reach OCR sideways) and cap huge 12 MP+ photos.
      final upright = img.bakeOrientation(original);
      final decoded = upright.width > 2400 ? img.copyResize(upright, width: 2400) : upright;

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
      if (text.trim().isEmpty) {
        throw Exception('لم يُرجع محرك OCR أي نص. تأكد أن ملفات اللغة (assets/tessdata) مضمّنة في البناء وأن الصورة واضحة.');
      }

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

```

### `lib/screens/supplier_profiles_import_page.dart` (معدّل)

```dart
// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:typed_data';

import 'package:table_parser/table_parser.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import '../utils/ocr_text_parser.dart';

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
  final _parser = LabelParser(
    _fields,
    needsDigit: const {'phone', 'nif', 'rc', 'nis'},
    useFallbacks: true,
  );
  final List<Map<String, TextEditingController>> _records = [];
  bool _busy = false;
  String? _error;
  String? _sourceName;
  String _rawText = '';

  String? _fieldForLabel(String label) => _parser.fieldForLabel(label);

  String _cell(List<dynamic> row, int index) =>
      index < 0 || index >= row.length ? '' : row[index]?.toString().trim() ?? '';

  Map<String, String> _parseLabeledText(String text) => _parser.parse(text);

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
      final preparedPath = await prepareImageForOcr(file.path);
      final text = await TesseractOcr.extractText(
        preparedPath,
        config: const OCRConfig(
          language: 'ara+fra+eng',
          engine: OCREngine.tesseract,
          options: {'preserve_interword_spaces': '1'},
        ),
      );
      _rawText = text;
      if (text.trim().isEmpty) {
        throw Exception('لم يُرجع محرك OCR أي نص. تأكد أن ملفات اللغة (assets/tessdata) مضمّنة في البناء وأن الصورة واضحة.');
      }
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

```

### `lib/screens/invoice_photo_import_page.dart` (معدّل)

```dart
// ignore_for_file: use_build_context_synchronously, deprecated_member_use, prefer_const_constructors
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import '../utils/ocr_text_parser.dart';

class InvoicePhotoImportPage extends StatefulWidget {
  final String supplierName;
  const InvoicePhotoImportPage({super.key, required this.supplierName});

  @override
  State<InvoicePhotoImportPage> createState() => _InvoicePhotoImportPageState();
}

class _InvoiceDraftLine {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController();
  void dispose() { name.dispose(); quantity.dispose(); unitCost.dispose(); }
  Map<String, Object?> toMap() => {
    'product_name': name.text.trim(),
    'quantity': double.tryParse(quantity.text.trim().replaceAll(',', '.')) ?? 0,
    'unit_cost': double.tryParse(unitCost.text.trim().replaceAll(',', '.')) ?? 0,
  };
}

class _InvoicePhotoImportPageState extends State<InvoicePhotoImportPage> {
  final _picker = ImagePicker();
  static const _supplierLabels = <String, List<String>>{
    'name': ['Fournisseur', 'Raison sociale', 'Nom société', 'Société', 'الشركة', 'اسم المورد', 'المورد'],
    'phone': ['Tél', 'Tel', 'Téléphone', 'Telephone', 'Phone', 'Mobile', 'GSM', 'الهاتف', 'رقم الهاتف'],
    'address': ['Adresse', 'Address', 'العنوان'],
    'email': ['E-mail', 'Email', 'البريد الإلكتروني'],
    'nif': ['NIF', 'رقم التعريف الجبائي'],
    'rc': ['RC', 'Registre du commerce', 'السجل التجاري'],
    'nis': ['NIS'],
  };
  final _parser = LabelParser(
    _supplierLabels,
    needsDigit: const {'phone', 'nif', 'rc', 'nis'},
  );
  final _invoiceNumber = TextEditingController();
  final _recognizedText = TextEditingController();
  final _supplierFields = <String, TextEditingController>{
    'name': TextEditingController(),
    'phone': TextEditingController(),
    'address': TextEditingController(),
    'email': TextEditingController(),
    'nif': TextEditingController(),
    'rc': TextEditingController(),
    'nis': TextEditingController(),
  };
  final List<_InvoiceDraftLine> _lines = [];
  XFile? _image;
  bool _reading = false;
  String? _error;

  String _normalizeDigits(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  double? _parseNumber(String value) {
    final normalized = _normalizeDigits(value).replaceAll(' ', '').replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  bool _isSummaryLine(String line) {
    final value = line.toLowerCase();
    return value.contains('total') || value.contains('sous-total') ||
        value.contains('tva') || value.contains('taxe') ||
        value.contains('المجموع') || value.contains('الإجمالي') ||
        value.contains('المبلغ') || value.contains('الضريبة') ||
        value.contains('net à payer') || value.contains('reste');
  }

  void _parseSupplierDetails(String text) {
    for (final controller in _supplierFields.values) { controller.clear(); }
    final found = _parser.parse(text);
    for (final entry in found.entries) {
      _supplierFields[entry.key]?.text = entry.value;
    }
  }

  void _parseRecognizedText(String text) {
    _invoiceNumber.clear();
    _parseSupplierDetails(text);
    final normalized = _normalizeDigits(text);
    final numberMatch = RegExp(
      r'(?:facture|invoice|فاتورة|رقم\s*الفاتورة)\s*(?:n[°ºo]?\s*)?[:#\-]?\s*([A-Z0-9][A-Z0-9./\-]{2,})',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (numberMatch != null) _invoiceNumber.text = numberMatch.group(1) ?? '';

    for (final line in _lines) { line.dispose(); }
    _lines.clear();
    final numberPattern = RegExp(r'\d+(?:[.,]\d{1,3})?');
    for (final rawLine in normalized.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.length < 4 || _isSummaryLine(trimmed)) continue;
      // Not a product row: labelled details, e-mails, dates, long ids/phones.
      if (_parser.parse(trimmed).isNotEmpty || trimmed.contains('@')) continue;
      if (RegExp(r'\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}').hasMatch(trimmed) || RegExp(r'\d{8,}').hasMatch(trimmed.replaceAll(RegExp(r'[ .-]'), ''))) continue;
      final matches = numberPattern.allMatches(trimmed).toList();
      if (matches.length < 2) continue;
      final values = matches.map((m) => _parseNumber(m.group(0) ?? '')).whereType<double>().toList();
      if (values.length < 2) continue;
      final name = trimmed.replaceAll(numberPattern, ' ').replaceAll(RegExp(r'[|:;•*]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.length < 2 || RegExp(r'^[-./\s]+$').hasMatch(name)) continue;
      // Typical layout: item, quantity, unit price, line total.
      // Values are suggestions only and remain editable by the user.
      final quantity = values.first;
      final unitCost = values[1];
      if (quantity <= 0 || unitCost < 0) continue;
      final draft = _InvoiceDraftLine();
      draft.name.text = name;
      draft.quantity.text = quantity.toString();
      draft.unitCost.text = unitCost.toString();
      _lines.add(draft);
      if (_lines.length >= 30) break;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 95);
    if (picked == null || !mounted) return;
    setState(() { _image = picked; _reading = true; _error = null; });
    try {
      final preparedPath = await prepareImageForOcr(picked.path);
      final text = await TesseractOcr.extractText(
        preparedPath,
        config: OCRConfig(
          language: 'ara+fra+eng',
          engine: OCREngine.tesseract,
          options: {'preserve_interword_spaces': '1'},
        ),
      );
      if (!mounted) return;
      _recognizedText.text = text;
      if (text.trim().isEmpty) {
        throw Exception('لم يُرجع محرك OCR أي نص. تأكد أن ملفات اللغة (assets/tessdata) مضمّنة في البناء وأن الصورة واضحة.');
      }
      _parseRecognizedText(text);
      if (text.trim().isEmpty) _error = 'لم نتمكن من قراءة النص. جرّب صورة أوضح وبإضاءة جيدة.';
    } catch (e) {
      if (!mounted) return;
      _error = 'تعذرت قراءة الصورة: $e';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _addLine() => setState(() => _lines.add(_InvoiceDraftLine()));

  void _continue() {
    final items = _lines.map((line) => line.toMap()).where((line) =>
      (line['product_name'] as String).isNotEmpty &&
      (line['quantity'] as double) > 0 &&
      (line['unit_cost'] as double) >= 0).toList();
    Navigator.pop(context, <String, Object?>{
      'invoiceNumber': _invoiceNumber.text.trim(),
      'items': items,
      'recognizedText': _recognizedText.text,
      'supplierFields': _supplierFields.map((key, value) => MapEntry(key, value.text.trim())),
    });
  }

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _recognizedText.dispose();
    for (final controller in _supplierFields.values) { controller.dispose(); }
    for (final line in _lines) { line.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استيراد فاتورة من صورة')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text('صوّر الفاتورة أو اختر صورة محفوظة. تتم القراءة على الهاتف دون إرسال الصورة إلى خادم خارجي.'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined), label: const Text('تصوير'),
              )),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                onPressed: _reading ? null : () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined), label: const Text('من المعرض'),
              )),
            ]),
          ]),
        )),
        if (_image != null) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_image!.path), height: 190, fit: BoxFit.contain)),
        ],
        if (_reading) const Padding(
          padding: EdgeInsets.all(24),
          child: Column(children: [CircularProgressIndicator(), SizedBox(height: 10), Text('جارٍ قراءة الفاتورة...')]),
        ),
        if (_error != null) Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        if (_recognizedText.text.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('بيانات المورد المستخرجة — راجعها قبل تحديث الملف', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...[
            ('name', 'اسم المورد'),
            ('phone', 'رقم الهاتف'),
            ('address', 'العنوان'),
            ('email', 'البريد الإلكتروني'),
            ('nif', 'الرقم الجبائي NIF'),
            ('rc', 'السجل التجاري RC'),
            ('nis', 'NIS'),
          ].map((field) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _supplierFields[field.$1],
              maxLines: field.$1 == 'address' ? 2 : 1,
              decoration: InputDecoration(labelText: field.$2, border: const OutlineInputBorder(), isDense: true),
            ),
          )),
          TextField(
            controller: _invoiceNumber,
            decoration: const InputDecoration(labelText: 'رقم الفاتورة المستخرج (قابل للتعديل)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(child: Text('الأصناف المقترحة — راجع كل قيمة', style: TextStyle(fontWeight: FontWeight.bold))),
            TextButton.icon(onPressed: _addLine, icon: const Icon(Icons.add), label: const Text('إضافة صنف')),
          ]),
          if (_lines.isEmpty) const Text('لم يتم التعرف على أسطر المنتجات بوضوح. يمكنك إضافتها يدوياً.'),
          ...List.generate(_lines.length, (index) {
            final line = _lines[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('الصنف \${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(onPressed: () => setState(() { _lines.removeAt(index).dispose(); }), icon: const Icon(Icons.delete_outline)),
                  ]),
                  TextField(controller: line.name, decoration: const InputDecoration(labelText: 'اسم الصنف', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: line.quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية', border: OutlineInputBorder()))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: line.unitCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الوحدة', border: OutlineInputBorder()))),
                  ]),
                ]),
              ),
            );
          }),
          ExpansionTile(
            title: const Text('عرض النص الكامل المستخرج'),
            children: [TextField(controller: _recognizedText, minLines: 4, maxLines: 12, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'النص المقروء من الفاتورة'))],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _continue, icon: const Icon(Icons.arrow_forward), label: const Text('مراجعة الفاتورة في نموذج الشراء')),
        ],
      ],
    ),
  );
}

```
