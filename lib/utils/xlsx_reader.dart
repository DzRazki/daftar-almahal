import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

/// Thrown when a file cannot be read as an .xlsx workbook. The message is
/// already user-facing (Arabic) and safe to show directly.
class XlsxFormatException implements Exception {
  final String message;
  const XlsxFormatException(this.message);

  @override
  String toString() => message;
}

/// One cell of a worksheet.
///
/// [number] is set for numeric cells (including formula results) and is never
/// locale-dependent: the file stores it with a dot decimal separator.
/// [text] is the display text ("" for empty cells).
class XlsxCell {
  final String text;
  final double? number;
  final String? formula;

  const XlsxCell({this.text = '', this.number, this.formula});

  static const empty = XlsxCell();

  bool get isEmpty => text.isEmpty && number == null;
  bool get hasFormula => formula != null && formula!.isNotEmpty;

  @override
  String toString() => text;
}

class XlsxSheet {
  final String name;
  final bool hidden;
  final List<List<XlsxCell>> rows;

  /// Formula cells that had no stored result and could not be evaluated.
  final int unresolvedFormulas;

  const XlsxSheet({
    required this.name,
    required this.hidden,
    required this.rows,
    this.unresolvedFormulas = 0,
  });
}

class XlsxWorkbook {
  final List<XlsxSheet> sheets;
  const XlsxWorkbook(this.sheets);
}

/// Minimal, dependency-free .xlsx reader.
///
/// Why it exists: third-party Excel packages crash with
/// "Null check operator used on a null value" on valid files whose formula
/// cells have no cached result (typical for files written by openpyxl or
/// other generators). This reader treats every missing part as "empty"
/// instead, evaluates simple formulas itself and reports what it could not
/// resolve.
class XlsxReader {
  static const _maxEntryBytes = 60 * 1024 * 1024;
  static const _maxRows = 5000;
  static const _maxCols = 100;

  static XlsxWorkbook read(Uint8List bytes) {
    if (bytes.length < 4) {
      throw const XlsxFormatException('الملف فارغ أو تالف.');
    }
    if (bytes[0] == 0xD0 && bytes[1] == 0xCF && bytes[2] == 0x11 && bytes[3] == 0xE0) {
      throw const XlsxFormatException(
          'هذا ملف Excel قديم (.xls). افتحه في Excel واحفظه بصيغة .xlsx ثم أعد المحاولة.');
    }
    if (bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw const XlsxFormatException('الملف ليس بصيغة XLSX صالحة.');
    }

    final entries = _readZipDirectory(bytes);
    String? readEntry(String name) {
      final entry = entries[name] ?? entries[name.toLowerCase()];
      return entry == null ? null : _extract(bytes, entry);
    }

    final workbookXml = readEntry('xl/workbook.xml');
    if (workbookXml == null) {
      throw const XlsxFormatException('ملف XLSX غير مكتمل: لم أجد قائمة الأوراق (workbook.xml).');
    }

    final relationships = <String, String>{};
    final relsXml = readEntry('xl/_rels/workbook.xml.rels');
    if (relsXml != null) {
      for (final match in RegExp(r'<Relationship\b([^>]*?)/?>').allMatches(relsXml)) {
        final attributes = _attributes(match.group(1)!);
        final id = attributes['Id'];
        final target = attributes['Target'];
        if (id != null && target != null) relationships[id] = target;
      }
    }

    final sharedStrings = <String>[];
    final sharedXml = readEntry('xl/sharedStrings.xml');
    if (sharedXml != null) sharedStrings.addAll(_parseSharedStrings(sharedXml));

    final sheets = <XlsxSheet>[];
    var index = 0;
    for (final match in RegExp(r'<sheet\b([^>]*?)/?>').allMatches(workbookXml)) {
      index++;
      final attributes = _attributes(match.group(1)!);
      final name = _decode(attributes['name'] ?? 'Sheet$index');
      final relationshipId = attributes['r:id'] ?? attributes['id'];
      var target = relationshipId == null ? null : relationships[relationshipId];
      target ??= 'worksheets/sheet$index.xml';
      final path = target.startsWith('/')
          ? target.substring(1)
          : (target.startsWith('xl/') ? target : 'xl/$target');
      final sheetXml = readEntry(path);
      if (sheetXml == null) continue; // chartsheets / missing parts are ignored
      sheets.add(_parseSheet(
        name: name,
        hidden: (attributes['state'] ?? 'visible') != 'visible',
        xml: sheetXml,
        sharedStrings: sharedStrings,
      ));
    }
    if (sheets.isEmpty) {
      throw const XlsxFormatException('ملف Excel لا يحتوي على أوراق بيانات.');
    }
    return XlsxWorkbook(sheets);
  }

  // ---------------------------------------------------------------- ZIP

  static Map<String, _ZipEntry> _readZipDirectory(Uint8List bytes) {
    final view = ByteData.sublistView(bytes);
    var eocd = -1;
    final lowest = bytes.length - 22 - 65535 < 0 ? 0 : bytes.length - 22 - 65535;
    for (var i = bytes.length - 22; i >= lowest; i--) {
      if (view.getUint32(i, Endian.little) == 0x06054b50) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      throw const XlsxFormatException('الملف تالف أو ليس بصيغة XLSX صالحة.');
    }
    final count = view.getUint16(eocd + 10, Endian.little);
    var offset = view.getUint32(eocd + 16, Endian.little);
    if (count == 0xFFFF || offset == 0xFFFFFFFF) {
      throw const XlsxFormatException('ملفات ZIP64 الكبيرة غير مدعومة.');
    }

    final entries = <String, _ZipEntry>{};
    for (var n = 0; n < count; n++) {
      if (offset + 46 > bytes.length || view.getUint32(offset, Endian.little) != 0x02014b50) {
        throw const XlsxFormatException('الملف تالف: فهرس ZIP غير صالح.');
      }
      final method = view.getUint16(offset + 10, Endian.little);
      final compressedSize = view.getUint32(offset + 20, Endian.little);
      final size = view.getUint32(offset + 24, Endian.little);
      final nameLength = view.getUint16(offset + 28, Endian.little);
      final extraLength = view.getUint16(offset + 30, Endian.little);
      final commentLength = view.getUint16(offset + 32, Endian.little);
      final localOffset = view.getUint32(offset + 42, Endian.little);
      if (offset + 46 + nameLength > bytes.length) {
        throw const XlsxFormatException('الملف تالف: اسم عنصر غير صالح.');
      }
      final name = utf8.decode(bytes.sublist(offset + 46, offset + 46 + nameLength), allowMalformed: true);
      final entry = _ZipEntry(name, method, compressedSize, size, localOffset);
      entries[name] = entry;
      entries[name.toLowerCase()] = entry;
      offset += 46 + nameLength + extraLength + commentLength;
    }
    return entries;
  }

  static String? _extract(Uint8List bytes, _ZipEntry entry) {
    if (entry.size > _maxEntryBytes) {
      throw const XlsxFormatException('الملف كبير جداً. قسّمه إلى ملفات أصغر.');
    }
    final view = ByteData.sublistView(bytes);
    final local = entry.localOffset;
    if (local + 30 > bytes.length || view.getUint32(local, Endian.little) != 0x04034b50) {
      throw const XlsxFormatException('الملف تالف: رأس عنصر ZIP غير صالح.');
    }
    final nameLength = view.getUint16(local + 26, Endian.little);
    final extraLength = view.getUint16(local + 28, Endian.little);
    final start = local + 30 + nameLength + extraLength;
    final end = start + entry.compressedSize;
    if (end > bytes.length) {
      throw const XlsxFormatException('الملف مقطوع أو تالف.');
    }
    final data = bytes.sublist(start, end);
    List<int> content;
    if (entry.method == 0) {
      content = data;
    } else if (entry.method == 8) {
      try {
        content = ZLibDecoder(raw: true).convert(data);
      } catch (_) {
        throw const XlsxFormatException('الملف تالف: تعذر فك ضغط إحدى الأوراق.');
      }
    } else {
      throw const XlsxFormatException('طريقة ضغط غير مدعومة داخل ملف XLSX.');
    }
    return utf8.decode(content, allowMalformed: true);
  }

  // ---------------------------------------------------------------- XML

  static final RegExp _attributePattern =
      RegExp(r'''([\w:.\-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  static final RegExp _formulaTag = RegExp(r'<f\b[^>]*?(?:/>|>(.*?)</f>)', dotAll: true);
  static final RegExp _valueTag = RegExp(r'<v\b[^>]*?(?:/>|>(.*?)</v>)', dotAll: true);
  static final RegExp _cellReference = RegExp(r'^([A-Za-z]+)(\d+)$');

  static Map<String, String> _attributes(String source) {
    final result = <String, String>{};
    for (final match in _attributePattern.allMatches(source)) {
      result[match.group(1)!] = match.group(2) ?? match.group(3) ?? '';
    }
    return result;
  }

  static String _decode(String value) {
    if (!value.contains('&')) return value;
    return value.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);'), (m) {
      final entity = m.group(1)!;
      switch (entity) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
      }
      final code = entity.startsWith('#x')
          ? int.tryParse(entity.substring(2), radix: 16)
          : int.tryParse(entity.substring(1));
      return code == null || code <= 0 || code > 0x10FFFF ? '' : String.fromCharCode(code);
    });
  }

  /// Concatenated text of every `<t>` node (rich-text runs included), ignoring
  /// phonetic hints.
  static String _textOf(String xml) {
    final cleaned = xml.replaceAll(RegExp(r'<rPh\b[^>]*>.*?</rPh>', dotAll: true), '');
    final buffer = StringBuffer();
    for (final match in RegExp(r'<t\b[^>]*?(?:/>|>(.*?)</t>)', dotAll: true).allMatches(cleaned)) {
      buffer.write(_decode(match.group(1) ?? ''));
    }
    return buffer.toString();
  }

  static List<String> _parseSharedStrings(String xml) {
    final result = <String>[];
    for (final match in RegExp(r'<si\b[^>]*?(?:/>|>(.*?)</si>)', dotAll: true).allMatches(xml)) {
      result.add(_textOf(match.group(1) ?? ''));
    }
    return result;
  }

  // -------------------------------------------------------------- sheets

  static int _columnIndex(String letters) {
    var value = 0;
    for (final unit in letters.toUpperCase().codeUnits) {
      if (unit < 65 || unit > 90) break;
      value = value * 26 + (unit - 64);
    }
    return value - 1;
  }

  static String _numberText(double value, String raw) {
    if (value == value.truncateToDouble() && value.abs() < 1e15) return value.toInt().toString();
    return raw;
  }

  static XlsxSheet _parseSheet({
    required String name,
    required bool hidden,
    required String xml,
    required List<String> sharedStrings,
  }) {
    final cells = <int, Map<int, XlsxCell>>{};
    var rowIndex = -1;
    var colIndex = -1;
    var maxCol = -1;

    final token = RegExp(r'<row\b([^>]*?)(/?)>|<c\b([^>]*?)(/?)>');
    for (final match in token.allMatches(xml)) {
      if (match.group(0)!.startsWith('<row')) {
        final reference = int.tryParse(_attributes(match.group(1)!)['r'] ?? '');
        rowIndex = reference == null ? rowIndex + 1 : reference - 1;
        colIndex = -1;
        continue;
      }
      final attributes = _attributes(match.group(3)!);
      final reference = _cellReference.firstMatch(attributes['r'] ?? '');
      if (reference != null) {
        colIndex = _columnIndex(reference.group(1)!);
        rowIndex = int.parse(reference.group(2)!) - 1;
      } else {
        colIndex += 1;
        if (rowIndex < 0) rowIndex = 0;
      }
      if (rowIndex < 0 || rowIndex >= _maxRows || colIndex < 0 || colIndex >= _maxCols) {
        continue;
      }

      var inner = '';
      if (match.group(4) != '/') {
        final close = xml.indexOf('</c>', match.end);
        if (close > match.end) inner = xml.substring(match.end, close);
      }
      final type = attributes['t'] ?? 'n';

      String? formula;
      final formulaMatch = _formulaTag.firstMatch(inner);
      if (formulaMatch != null) {
        final text = _decode(formulaMatch.group(1) ?? '').trim();
        formula = text.isEmpty ? '(shared)' : text;
      }
      final valueMatch = _valueTag.firstMatch(inner);
      final raw = valueMatch == null ? '' : _decode(valueMatch.group(1) ?? '').trim();

      XlsxCell cell;
      switch (type) {
        case 's':
          final i = int.tryParse(raw);
          cell = XlsxCell(
            text: i != null && i >= 0 && i < sharedStrings.length ? sharedStrings[i] : '',
            formula: formula,
          );
        case 'inlineStr':
          cell = XlsxCell(text: _textOf(inner), formula: formula);
        case 'str':
          cell = XlsxCell(text: raw, formula: formula);
        case 'b':
          cell = XlsxCell(text: raw == '1' ? 'TRUE' : (raw == '0' ? 'FALSE' : ''), formula: formula);
        case 'e':
          cell = XlsxCell(formula: formula); // #DIV/0!, #N/A ... are treated as empty
        default: // 'n', 'd' and anything unknown
          final number = raw.isEmpty ? null : double.tryParse(raw);
          if (number != null && number.isFinite) {
            cell = XlsxCell(text: _numberText(number, raw), number: number, formula: formula);
          } else {
            cell = XlsxCell(text: type == 'd' ? raw : '', formula: formula);
          }
      }
      if (cell.isEmpty && !cell.hasFormula) continue;
      (cells[rowIndex] ??= <int, XlsxCell>{})[colIndex] = cell;
      if (colIndex > maxCol) maxCol = colIndex;
    }

    final unresolved = _resolveFormulas(cells);

    final rows = <List<XlsxCell>>[];
    final lastRow = cells.isEmpty ? -1 : cells.keys.reduce((a, b) => a > b ? a : b);
    for (var r = 0; r <= lastRow; r++) {
      final source = cells[r];
      rows.add(List<XlsxCell>.generate(
        maxCol + 1,
        (c) => source?[c] ?? XlsxCell.empty,
        growable: false,
      ));
    }
    return XlsxSheet(name: name, hidden: hidden, rows: rows, unresolvedFormulas: unresolved);
  }

  // ------------------------------------------------------------ formulas

  static final _operand = r'(\$?[A-Za-z]{1,3}\$?\d+|\d+(?:\.\d+)?)';
  static final RegExp _simpleFormula =
      RegExp('^=?\\s*$_operand\\s*(?:([*/+\\-])\\s*$_operand)?\\s*\$');

  /// Fills in formula cells that have no stored result when the formula is a
  /// single operation on cells / numbers (e.g. `=B2*C2`). Returns how many
  /// formula cells stay unresolved.
  static int _resolveFormulas(Map<int, Map<int, XlsxCell>> cells) {
    var unresolved = 0;
    final resolved = <String, double?>{};

    double? valueAt(int row, int col, int depth) {
      final key = '$row:$col';
      if (resolved.containsKey(key)) return resolved[key];
      final cell = cells[row]?[col];
      if (cell == null) return null;
      if (cell.number != null) return resolved[key] = cell.number;
      if (!cell.hasFormula || depth > 5) return resolved[key] = null;
      resolved[key] = null; // guards against circular references
      return resolved[key] = _evaluate(cell.formula!, (r, c) => valueAt(r, c, depth + 1));
    }

    for (final rowEntry in cells.entries.toList()) {
      for (final colEntry in rowEntry.value.entries.toList()) {
        final cell = colEntry.value;
        if (!cell.hasFormula || cell.number != null || cell.text.isNotEmpty) continue;
        final value = valueAt(rowEntry.key, colEntry.key, 0);
        if (value == null || !value.isFinite) {
          unresolved++;
        } else {
          rowEntry.value[colEntry.key] = XlsxCell(
            text: _numberText(value, value.toString()),
            number: value,
            formula: cell.formula,
          );
        }
      }
    }
    return unresolved;
  }

  static double? _evaluate(String formula, double? Function(int row, int col) lookup) {
    final match = _simpleFormula.firstMatch(formula.trim());
    if (match == null) return null;

    double? operand(String? token) {
      if (token == null) return null;
      final number = double.tryParse(token);
      if (number != null) return number;
      final reference = RegExp(r'^\$?([A-Za-z]{1,3})\$?(\d+)$').firstMatch(token);
      if (reference == null) return null;
      return lookup(int.parse(reference.group(2)!) - 1, _columnIndex(reference.group(1)!));
    }

    final left = operand(match.group(1));
    if (left == null) return null;
    final op = match.group(2);
    if (op == null) return left;
    final right = operand(match.group(3));
    if (right == null) return null;
    switch (op) {
      case '*':
        return left * right;
      case '/':
        return right == 0 ? null : left / right;
      case '+':
        return left + right;
      case '-':
        return left - right;
    }
    return null;
  }
}

class _ZipEntry {
  final String name;
  final int method;
  final int compressedSize;
  final int size;
  final int localOffset;
  const _ZipEntry(this.name, this.method, this.compressedSize, this.size, this.localOffset);
}
