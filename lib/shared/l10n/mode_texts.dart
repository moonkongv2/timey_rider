import 'package:flutter/widgets.dart';

import 'en/mode.dart';
import 'es/mode.dart';
import 'ja/mode.dart';
import 'ko/mode.dart';
import 'pt_BR/mode.dart';
import 'text_sets.dart';
export 'text_sets.dart';

/// Shared product language; feature-specific timer/reward bundles stay separate.
abstract final class ModeTexts {
  static const ModeTextSet ko = KoModeTexts();
  static const ModeTextSet en = EnModeTexts();
  static const ModeTextSet ja = JaModeTexts();
  static const ModeTextSet es = EsModeTexts();
  static const ModeTextSet ptBr = PtBrModeTexts();
  static ModeTextSet of(BuildContext context) =>
      forLocale(Localizations.localeOf(context));
  static ModeTextSet forLocale(Locale locale) => switch (locale.languageCode) {
    'ko' => ko,
    'ja' => ja,
    'es' => es,
    'pt' => ptBr,
    _ => en,
  };
}
