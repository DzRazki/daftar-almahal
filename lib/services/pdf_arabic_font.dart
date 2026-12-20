import 'dart:convert';

import 'package:flutter/services.dart';

/// Embeds the Arabic font into generated HTML so Android PDF WebViews do not
/// depend on fonts installed on the device or on an internet connection.
class PdfArabicFont {
  static Future<String> embed(String html) async {
    final data = await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final encoded = base64Encode(bytes);
    final style = '''
<style id="matjari-embedded-arabic-font">
@font-face {
  font-family: "MatjariFont";
  src: url("data:font/ttf;base64,$encoded") format("truetype");
  font-style: normal;
  font-weight: 100 900;
}
@font-face {
  font-family: "Cairo";
  src: url("data:font/ttf;base64,$encoded") format("truetype");
  font-style: normal;
  font-weight: 100 900;
}
@font-face {
  font-family: "Tajawal";
  src: url("data:font/ttf;base64,$encoded") format("truetype");
  font-style: normal;
  font-weight: 100 900;
}
@font-face {
  font-family: "Noto Naskh Arabic";
  src: url("data:font/ttf;base64,$encoded") format("truetype");
  font-style: normal;
  font-weight: 100 900;
}
</style>
''';
    final headEnd = html.toLowerCase().indexOf('</head>');
    if (headEnd < 0) {
      throw const FormatException('قالب PDF لا يحتوي على وسم head صالح.');
    }
    return '${html.substring(0, headEnd)}$style${html.substring(headEnd)}';
  }
}
