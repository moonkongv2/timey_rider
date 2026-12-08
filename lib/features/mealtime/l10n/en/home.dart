// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EnHomeTexts implements HomeTextSet {
  const EnHomeTexts();

  String get subtitle => "Ready for today's mealtime ride?";
  String get heroMissionSubtitle => 'Your rider is waiting for a tasty finish';
  String get todayVehicleTitle => "Today's vehicle";
  String get morningCourse => '15-min Ride';
  String get morningCourseSubtitle => 'A light warm-up';
  String get slowCourse => '35-min Ride';
  String get slowCourseSubtitle => 'Cruise to the finish';
  String get quickCourseTitle => 'Other rides';
  String get customStartButton => 'Start Custom Ride';
  String get customSheetTitle => 'Custom time';
  String get mealSummaryLabel => 'Meals';
  String get stickerKindSummaryLabel => 'Vehicle types';
  String get stickerSummaryLabel => 'Stickers';
  String get openStickerCollection => 'View Sticker Collection';
  String get avatarCtaSubtitle => "Add your child's face to the ride.";
  String get avatarCtaButton => 'Create';
  String get avatarCtaEditButton => 'Edit';
  String get avatarCtaCreateSemantics => 'Create rider image';
  String get avatarCtaEditSemantics => 'Edit rider image';
  String get avatarInlineDefaultState => 'Using default face';
  String get avatarInlineCustomState => 'Custom rider ready';
  String get activeTimerTitle => 'Meal timer in progress';
  String get activeTimerResumeButton => 'Resume';
  String get activeTimerKeepButton => 'Keep timer';
  String get activeTimerCancelButton => 'Cancel timer';
  String get activeTimerCancelDialogTitle => 'Cancel the timer in progress?';
  String get activeTimerCancelDialogMessage =>
      'This meal timer will not be saved to meal records.';
  String get activeTimerNewTimerDialogTitle => 'A timer is already in progress';
  String get activeTimerNewTimerDialogMessage =>
      'Starting a new timer will cancel the current one.';
  String get activeTimerStartNewButton => 'Start new';
  String get activeTimerArrivedSubtitle => 'Mealtime is done';

  String recentCustomMinutes(int minutes) => 'Recent $minutes min';
  String minuteLabel(int minutes) => '$minutes min';
  String activeTimerSubtitle(String remainingTime) => '$remainingTime left';
  String defaultTimerStartLabel(int minutes) =>
      '$minutes-min Regular Ride Start';
  String alternateCourse(int minutes) => '$minutes-min Ride';
  String heroMissionTitle(String childName) =>
      "${_englishPossessive(childName)} Yamyam Mission";
  String alternateCourseSubtitle(int minutes) {
    return switch (minutes) {
      15 => 'A light warm-up',
      25 => 'A steady everyday pace',
      35 => 'Cruise to the finish',
      _ => 'Ride for $minutes min',
    };
  }

  String progressTitle(String childName) => "$childName's meal records";
  String mealCount(int count) => '$count';
  String stickerKindCount(int count) => '$count';
  String stickerCount(int count) => '$count';
}

String _englishPossessive(String name) {
  if (name.endsWith('s') || name.endsWith('S')) {
    return "$name'";
  }
  return "$name's";
}
