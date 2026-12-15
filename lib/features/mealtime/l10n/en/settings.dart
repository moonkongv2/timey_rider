// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EnSettingsTexts implements SettingsTextSet {
  const EnSettingsTexts();

  String get title => 'Settings';
  String get showRemainingTime => 'Show remaining time';
  String get soundEnabled => 'Sound effects and cheers';
  @override
  String get bgmEnabled => 'Background music';
  @override
  String get endAlarmEnabled => 'Timer end alarm';
  @override
  String get activeTimerAudioHint =>
      'Sound changes also apply to your current timer.';
  @override
  String get rideSound => 'Ride audio';
  String get motivationVideoEnabled => 'Motivation videos';
  String get motivationVideoCustomInterval => 'Use custom video interval';
  String get motivationVideoInterval => 'Motivation video interval';
  String get motivationVideoHelpTitle => 'Motivation video guide';
  String get motivationVideoHelpSummary =>
      'Motivation videos are short cheers during meals and do not affect rewards.';
  List<String> get motivationVideoHelpBodyParagraphs => const [
    'Motivation videos are short cheers that can appear during a meal to support the child’s pacing.',
    'They do not decide success, incomplete results, or sticker rewards.',
  ];
  List<String> get motivationVideoHelpBulletItems => const [
    'For courses up to 30 minutes, videos appear at every 10% progress step by default, such as 10%, 20%, and 30%.',
    'Very short custom courses may skip some steps so videos do not overlap too often.',
    'Courses longer than 30 minutes or custom interval mode may use time-based scheduling.',
    'Custom intervals can be set to 3, 5, or 10 minutes.',
    'Timer sounds and video display settings can behave separately.',
    'The app spaces videos out so they do not overlap too frequently.',
  ];
  String get keepScreenAwake => 'Keep screen awake';
  String get keepScreenAwakeSubtitle =>
      'Applies while the meal timer is running.';
  String get courseIngredientModeTitle => 'Road ingredients';
  String get courseIngredientModeOff => 'Off';
  String get courseIngredientModeManual => 'Manual';
  String get courseIngredientModeRandom => 'Auto';
  String get courseIngredientModeDescription =>
      'Only manually chosen ingredients are saved to meal records. Auto selections appear on the road only.';
  String get defaultMealDuration => 'Default meal time';
  String get vehicleSelection => 'Choose vehicle';
  String get childNameTitle => "Child's name";
  String get childNameFieldLabel => 'Name';
  String get childNameSetupTitle => 'Who is riding today?';
  String get childNameSetupSubtitle => "Enter your child's name first.";
  String get saveChildName => 'Save name';
  String get childNameRequiredMessage => "Enter your child's name.";
  String get childNameSavedMessage => 'Name saved.';
  String get avatarSettingsTitle => 'Rider image settings';
  String get avatarDefaultState => 'Using default image';
  String get avatarCustomState => 'Using custom rider';
  String get avatarSettingsButton => 'Open rider image settings';
  String get helpSupportTitle => 'Help & Support';
  String get userGuide => 'User Guide';
  String get restorePurchase => 'Restore Purchase';
  String get contactSupport => 'Contact Support';
  String get aboutTitle => 'About';
  String get privacyPolicy => 'Privacy Policy';
  String get appVersion => 'App Version';

  String durationSegmentLabel(int minutes) => '$minutes min';
  String motivationVideoIntervalSegmentLabel(int minutes) => '$minutes min';
}
