import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app_locale.dart';

/// Language of a printed / shared document (invoice, receipt, report).
/// It is chosen by the user at print time and is independent from the app language.
class DocumentI18n {
  static const supported = ['ar', 'fr', 'en'];

  /// The app language, used as the default choice in the language picker.
  static String defaultLanguage() {
    final value = AppLocale.language.value;
    if (supported.contains(value)) return value;
    final system = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return supported.contains(system) ? system : 'ar';
  }

  static String normalize(String? lang) => supported.contains(lang) ? lang! : 'ar';

  /// Adds the translation script to an already rendered HTML template (the render
  /// script must already be inside the page). Arabic documents are left untouched.
  static Future<String> apply(String html, String lang) async {
    final code = normalize(lang);
    if (code == 'ar') return html;
    final js = await rootBundle.loadString('assets/invoices/doc-i18n.js');
    final script = '<script>window.__DOC_LANG="$code";\n$js</script>';
    final index = html.indexOf('</body>');
    if (index < 0) return '$html$script';
    return '${html.substring(0, index)}$script${html.substring(index)}';
  }

  static String monthName(DateTime month, String lang) {
    const names = {
      'ar': ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'],
      'fr': ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'],
      'en': ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
    };
    return '${names[normalize(lang)]![month.month - 1]} ${month.year}';
  }
}

/// Amount in words for French and English documents (Arabic is produced by the
/// invoice template itself).
class NumberWords {
  static String? amountInWords(double amount, String lang) {
    final code = DocumentI18n.normalize(lang);
    if (code == 'ar') return null;
    final cents = (amount * 100).round();
    final dinars = cents ~/ 100;
    final centimes = cents % 100;
    return code == 'fr' ? _frAmount(dinars, centimes) : _enAmount(dinars, centimes);
  }

  // ---- French ----
  static const _frUnits = [
    'zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', 'neuf', 'dix',
    'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize', 'dix-sept', 'dix-huit', 'dix-neuf',
  ];
  static const _frTens = ['', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante'];

  static String _frBelow100(int n, bool plural) {
    if (n < 20) return _frUnits[n];
    final t = n ~/ 10;
    final r = n % 10;
    if (t <= 6) {
      if (r == 0) return _frTens[t];
      if (r == 1) return '${_frTens[t]} et un';
      return '${_frTens[t]}-${_frUnits[r]}';
    }
    if (t == 7) {
      if (r == 1) return 'soixante et onze';
      return 'soixante-${_frUnits[10 + r]}';
    }
    if (t == 8) {
      if (r == 0) return plural ? 'quatre-vingts' : 'quatre-vingt';
      return 'quatre-vingt-${_frUnits[r]}';
    }
    return 'quatre-vingt-${_frUnits[10 + r]}';
  }

  static String _frBelow1000(int n, bool plural) {
    final h = n ~/ 100;
    final r = n % 100;
    final parts = <String>[];
    if (h > 0) {
      if (h == 1) {
        parts.add('cent');
      } else {
        parts.add('${_frUnits[h]} cent${(r == 0 && plural) ? 's' : ''}');
      }
    }
    if (r > 0) parts.add(_frBelow100(r, plural));
    return parts.join(' ');
  }

  static String _frInteger(int n) {
    if (n == 0) return 'zéro';
    final billions = n ~/ 1000000000;
    final millions = (n ~/ 1000000) % 1000;
    final thousands = (n ~/ 1000) % 1000;
    final rest = n % 1000;
    final parts = <String>[];
    if (billions > 0) parts.add('${_frBelow1000(billions, true)} milliard${billions > 1 ? 's' : ''}');
    if (millions > 0) parts.add('${_frBelow1000(millions, true)} million${millions > 1 ? 's' : ''}');
    if (thousands > 0) parts.add(thousands == 1 ? 'mille' : '${_frBelow1000(thousands, false)} mille');
    if (rest > 0) parts.add(_frBelow1000(rest, true));
    return parts.join(' ');
  }

  static String _frAmount(int dinars, int centimes) {
    final needsDe = dinars > 0 && dinars % 1000000 == 0;
    var text = _frInteger(dinars);
    text += needsDe ? ' de' : '';
    text += dinars > 1 ? ' dinars algériens' : ' dinar algérien';
    if (centimes > 0) {
      text += ' et ${_frInteger(centimes)} centime${centimes > 1 ? 's' : ''}';
    }
    return '${text[0].toUpperCase()}${text.substring(1)}.';
  }

  // ---- English ----
  static const _enUnits = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten',
    'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen',
  ];
  static const _enTens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];

  static String _enBelow1000(int n) {
    final h = n ~/ 100;
    final r = n % 100;
    final parts = <String>[];
    if (h > 0) parts.add('${_enUnits[h]} hundred');
    if (r > 0) {
      if (r < 20) {
        parts.add(_enUnits[r]);
      } else {
        final t = r ~/ 10;
        final u = r % 10;
        parts.add(u == 0 ? _enTens[t] : '${_enTens[t]}-${_enUnits[u]}');
      }
    }
    return parts.join(' ');
  }

  static String _enInteger(int n) {
    if (n == 0) return 'zero';
    final billions = n ~/ 1000000000;
    final millions = (n ~/ 1000000) % 1000;
    final thousands = (n ~/ 1000) % 1000;
    final rest = n % 1000;
    final parts = <String>[];
    if (billions > 0) parts.add('${_enBelow1000(billions)} billion');
    if (millions > 0) parts.add('${_enBelow1000(millions)} million');
    if (thousands > 0) parts.add('${_enBelow1000(thousands)} thousand');
    if (rest > 0) parts.add(_enBelow1000(rest));
    return parts.join(' ');
  }

  static String _enAmount(int dinars, int centimes) {
    var text = _enInteger(dinars);
    text += dinars == 1 ? ' Algerian dinar' : ' Algerian dinars';
    if (centimes > 0) {
      text += ' and ${_enInteger(centimes)} centime${centimes > 1 ? 's' : ''}';
    }
    return '${text[0].toUpperCase()}${text.substring(1)}.';
  }
}
