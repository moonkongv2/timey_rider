// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EnUserGuideTexts implements UserGuideTextSet {
  const EnUserGuideTexts();

  String get title => 'Parent Guide';
  String get subtitle =>
      'Review ingredients, motivation videos, and sticker rules.';
  String get introTitle => 'Parent Guide';
  String get introBody =>
      'Use this guide to understand the meal flow and app rules before starting a Yamyam ride. This guide is for parents and other caregivers helping with mealtime.';
  String get basicFlowTitle => startCourseTitle;
  String get ingredientsTitle => roadIngredientsTitle;
  String get motivationTitle => 'Motivation videos';
  String get resultRewardsTitle => completionTitle;
  String get historyTitle => historyRewardsTitle;
  String get guardianTipsTitle => 'Parent tips';

  String get whatIsYamyamTitle => 'What is Mealtime mode?';
  List<String> get whatIsYamyamItems => const [
    'Mealtime is the Yamyam mode in Timey Rider. It turns meals into a playful course ride.',
    'Children choose a vehicle and follow the course for the set meal time to pace the meal.',
    'At the end, you confirm whether the meal was completed.',
  ];

  String get startCourseTitle => 'Starting a meal course';
  List<String> get startCourseItems => const [
    'After setting the child name, choose a vehicle from the home screen.',
    'Start a 15, 25, or 35 minute course, or choose a custom time.',
    'Depending on settings, ingredients can be selected before the course or shown automatically.',
    'Pausing during the timer is not a failure; it is just a short break in the meal flow.',
  ];

  String get roadIngredientsTitle => 'Road ingredients';
  List<String> get roadIngredientsItems => const [
    'Ingredients are visual cues that help the child think about today’s food.',
    'They are not nutrition scoring and do not decide success or incomplete results.',
    'Off: no ingredients are shown on the road.',
    'Manual: choose up to 5 ingredients before starting. Manually chosen ingredients are saved in meal history.',
    'Auto: the app shows random ingredients on the road. They are not saved in history.',
    'Only manually chosen ingredients are saved to meal records.',
  ];

  List<String> get motivationItems => const [
    'Motivation videos are short cheers that can appear during a meal.',
    'They do not affect rewards, success, or incomplete results.',
    'For courses up to 30 minutes, videos appear at every 10% progress step by default, such as 10%, 20%, and 30%.',
    'Very short custom courses may skip some steps so videos do not overlap too often.',
    'Long courses or custom interval mode may use time-based scheduling.',
    'You can choose 3, 5, or 10 minute intervals.',
    'If sound is off, the video may appear without voice playback.',
  ];

  String get completionTitle => 'Complete, incomplete, and stickers';
  List<String> get completionItems => const [
    'When you confirm the meal is finished, it is recorded as complete.',
    'A completed meal earns 1 sticker for the selected vehicle.',
    'If the planned time ends and the meal is not finished, tap “Not yet.” The meal is recorded as incomplete.',
    'Incomplete meals are saved in history but do not earn stickers.',
    'The child-facing result keeps a next-try tone instead of harsh failure wording.',
  ];

  String get historyRewardsTitle => 'Meal history and reward goals';
  List<String> get historyRewardsItems => const [
    'Meal history shows target time, actual time, and completion status. It also shows earned stickers and manually chosen ingredients.',
    'Earned stickers collect in the sticker collection screen.',
    'If reward goals are active, stickers can fill goal slots.',
    'Deleting a meal record keeps its earned stickers and rewards by default.',
    'If the meal has linked stickers or reward board slots, you can select “Also remove stickers earned from this meal” to remove them from the collection and linked reward boards.',
    'Unused rewards return to an in-progress state if they fall below their goal after removal. Rewards already used stay unchanged.',
    'If you delete only the record, you cannot later use that record to remove its stickers.',
    'You can create a new reward goal when fewer than two are in progress. Removing stickers can return earned rewards to an in-progress state, bringing the total above two. Future completed meals fill all active boards.',
  ];

  String get exitResumeTitle => 'Leaving and resuming during a timer';
  List<String> get exitResumeItems => const [
    'Using back during a timer asks for confirmation first.',
    'Pausing is not a failure; the meal can continue after a short break.',
    'When an active timer is saved, the home screen may show an in-progress card. Use that card to resume or cancel when it appears.',
  ];

  List<String> get guardianTipsItems => const [
    'Praise the meal rhythm first, not only the sticker.',
    'Set the default meal time to a pace that fits the child instead of making the goal too short.',
    'Treat incomplete results as records for the next try, not as punishment.',
  ];
}
