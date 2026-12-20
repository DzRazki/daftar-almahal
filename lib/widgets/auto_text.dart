import 'package:flutter/widgets.dart' as w;

import '../services/app_locale.dart';
import '../services/app_strings.dart';

/// Drop-in replacement for Flutter's [Text] that translates Arabic source text
/// into the language chosen in Settings (French / English) and redraws when
/// the language changes. Screens import material.dart with `hide Text` and
/// this file, so existing `Text('...')` calls (including `const` ones) keep
/// working unchanged. Text without Arabic letters is shown as is.
class Text extends w.StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });

  final String data;
  final w.TextStyle? style;
  final w.StrutStyle? strutStyle;
  final w.TextAlign? textAlign;
  final w.TextDirection? textDirection;
  final w.Locale? locale;
  final bool? softWrap;
  final w.TextOverflow? overflow;
  final w.TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final w.TextWidthBasis? textWidthBasis;
  final w.TextHeightBehavior? textHeightBehavior;
  final w.Color? selectionColor;

  @override
  w.Widget build(w.BuildContext context) {
    return w.ValueListenableBuilder<String>(
      valueListenable: AppLocale.language,
      builder: (context, _, __) => w.Text(
        AppStrings.current(data),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      ),
    );
  }
}
