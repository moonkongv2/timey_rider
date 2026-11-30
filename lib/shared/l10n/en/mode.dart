// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EnModeTexts implements ModeTextSet {
  const EnModeTexts();

  String get mealtimeTitle => "Mealtime";
  String get dailyTitle => "Daily Activities";
  String get selectorTitle => "What shall we\nride through today?";
  String get selectorSubtitle => "A little adventure in every routine.";
  String get selectorFootnote => "Your rider comes with you in either mode.";
  String get mealtimeDescription =>
      "Choose ingredients.\nEnjoy mealtime together.";
  String get dailyDescription =>
      "Make brushing, tidying,\nreading and play a ride.";
  String get mealtimeAction => "Start Mealtime";
  String get dailyAction => "Start Daily Activities";
  String get mealtimeHeaderDescription =>
      "Choose ingredients and enjoy your own course.";
  String get dailyHeaderDescription =>
      "From brushing to reading, at your own pace.";
  String get mealtimeBadge => "Yamyam";
  String get mealtimeBadgeSemantics =>
      "Yamyam, the Mealtime mode in Timey Rider";
  String get timerHome => "Home";
  String get timerHomeSemantics => "Go home without canceling the timer";
  String get wait => "Please wait a moment.";
  String get active => "A timer is already active";
  String get review => "Review timer or result";
  String get openTimer => "Open timer";
  String get openPausedTimer => "Open paused timer";
  String get chooseSticker => "Choose a sticker";
  String get timeIsUp => "Time is up";
  String get replace => "Cancel it and start a new timer";
  String get stay => "Stay here";
  String get arrived => "Time is up. Review your result.";
  String get mute => "Silence alarm";
  String get saveError => "Could not save. Please try again.";
  String get sharedModesGuideTitle => "Two modes, one Timey Rider";

  List<String> get sharedModesGuideItems => const [
    "Use the two mode buttons on Home to switch directly. Switching does not cancel a timer or discard a result.",
    "Only one timer can run across both modes. Review the active timer or its result before starting another.",
    "Your rider and Vehicle Pack are shared. Stickers, history, and reward goals stay separate for each mode. Purchases and restore require a parent check.",
  ];

  List<String> get timerExitGuideItems => const [
    "Tap Home in a timer to return to its mode home without canceling it.",
    "A running timer keeps counting. A paused timer stays paused. Open it again from the shared timer banner.",
    "If saving fails, you stay on the timer screen. Use the error message to try again. Leaving does not mark an unreviewed result as reviewed.",
  ];

  String results(int count) =>
      count == 1 ? "1 result to review" : "$count results to review";

  String switchTo(String mode) => "Switch to $mode";

  String currentMode(String mode) => "Current mode: $mode";

  String settingsTitle(String mode) => "$mode settings";
}
