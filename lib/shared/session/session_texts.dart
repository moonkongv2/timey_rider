import 'package:flutter/widgets.dart';
import '../../app_mode.dart';
import '../l10n/mode_texts.dart';

/// Session navigation uses the same product terms as both mode bundles.
class SessionTexts {
  SessionTexts(BuildContext context) : _mode = ModeTexts.of(context);
  final ModeTextSet _mode;
  String modeTitle(AppMode mode) => _mode.title(mode);
  String results(int count) => _mode.results(count);
  String get active => _mode.active;
  String get review => _mode.review;
  String get replace => _mode.replace;
  String get stay => _mode.stay;
  String get arrived => _mode.arrived;
  String get mute => _mode.mute;
  String get saveError => _mode.saveError;
  String get wait => _mode.wait;
  String get home => _mode.timerHome;
  String get homeSemantics => _mode.timerHomeSemantics;
}
