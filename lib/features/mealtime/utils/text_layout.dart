import 'package:flutter/material.dart';

bool mealTextFits(
  BuildContext context,
  String text,
  TextStyle? style,
  double maxWidth, {
  int maxLines = 1,
}) {
  if (maxWidth <= 0) return false;

  var effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    effectiveStyle = effectiveStyle.merge(
      const TextStyle(fontWeight: FontWeight.bold),
    );
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: effectiveStyle),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: maxWidth);
  final fits =
      !painter.didExceedMaxLines &&
      (maxLines == 1 ? painter.maxIntrinsicWidth : painter.minIntrinsicWidth) <=
          maxWidth;
  painter.dispose();
  return fits;
}
