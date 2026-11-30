import '../../app_mode.dart';

abstract interface class ModeTextSet {
  String get mealtimeTitle;
  String get dailyTitle;
  String get selectorTitle;
  String get selectorSubtitle;
  String get selectorFootnote;
  String get mealtimeDescription;
  String get dailyDescription;
  String get mealtimeAction;
  String get dailyAction;
  String get mealtimeHeaderDescription;
  String get dailyHeaderDescription;
  String get mealtimeBadge;
  String get mealtimeBadgeSemantics;
  String get timerHome;
  String get timerHomeSemantics;
  String get wait;
  String get active;
  String get review;
  String get openTimer;
  String get openPausedTimer;
  String get chooseSticker;
  String get timeIsUp;
  String get replace;
  String get stay;
  String get arrived;
  String get mute;
  String get saveError;
  String get sharedModesGuideTitle;
  List<String> get sharedModesGuideItems;
  List<String> get timerExitGuideItems;
  String results(int count);
  String switchTo(String mode);
  String currentMode(String mode);
  String settingsTitle(String mode);
}

extension ModeTextLabels on ModeTextSet {
  String title(AppMode mode) =>
      mode == AppMode.mealtime ? mealtimeTitle : dailyTitle;
  String description(AppMode mode) =>
      mode == AppMode.mealtime ? mealtimeDescription : dailyDescription;
  String entryAction(AppMode mode) =>
      mode == AppMode.mealtime ? mealtimeAction : dailyAction;
  String headerDescription(AppMode mode) => mode == AppMode.mealtime
      ? mealtimeHeaderDescription
      : dailyHeaderDescription;
  String entrySemantics(AppMode mode) => [
    title(mode),
    description(mode),
    entryAction(mode),
  ].join(' ').replaceAll('\n', ' ');
}
