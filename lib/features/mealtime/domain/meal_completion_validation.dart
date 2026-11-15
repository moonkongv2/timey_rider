import '../../../shared/storage/storage_models.dart';
import '../models/meal_completion_status.dart';
import '../models/meal_session_result.dart';

void validateMealCompletion(
  MealSessionResult result, {
  required String sessionId,
  required DateTime startedAt,
  required JsonMap config,
}) {
  final completed =
      result.completionStatus != MealCompletionStatus.notCompleted;
  final selected = config['courseIngredientMode'] == 'manual'
      ? config['selectedCourseIngredientIds']
      : <String>[];
  if (result.sessionId != sessionId ||
      result.startedAt != startedAt ||
      result.targetDuration.inMilliseconds != config['durationMs'] ||
      result.actualDuration.isNegative ||
      result.mealCompleted != completed ||
      result.completedBeforeArrival !=
          (result.actualDuration < result.targetDuration) ||
      (result.completionStatus == MealCompletionStatus.completedBeforeArrival &&
          !result.completedBeforeArrival) ||
      ((result.completionStatus == MealCompletionStatus.completedAtArrival ||
              result.completionStatus ==
                  MealCompletionStatus.completedAfterArrival) &&
          result.completedBeforeArrival) ||
      !sameJson(result.selectedIngredientIds, selected)) {
    throw const StorageConflict('Invalid Meal completion identity or policy');
  }
}

void validateMealHistory(JsonMap entry) {
  try {
    if (entry['targetMs'] is! int ||
        (entry['targetMs'] as int) <= 0 ||
        entry['actualMs'] is! int ||
        (entry['actualMs'] as int) < 0 ||
        entry['completedBeforeArrival'] is! bool ||
        entry['mealCompleted'] is! bool ||
        !MealCompletionStatus.values.any(
          (e) => e.name == entry['completionStatus'],
        ) ||
        entry['selectedIngredientIds'] is! List ||
        (entry['selectedIngredientIds'] as List).any((e) => e is! String) ||
        entry['rewardIds'] is! List ||
        (entry['rewardIds'] as List).any((e) => e is! String) ||
        (entry['rewardIds'] as List).length > 1 ||
        (entry['mealCompleted'] == false &&
            (entry['rewardIds'] as List).isNotEmpty)) {
      throw const FormatException();
    }
    if ((entry['completionStatus'] != MealCompletionStatus.notCompleted.name) !=
        entry['mealCompleted']) {
      throw const FormatException();
    }
  } catch (_) {
    throw const UnifiedDataException('Invalid Mealtime history');
  }
}

void validateMealSettings(JsonMap config) {
  if (!const {
    'off',
    'manual',
    'random',
  }.contains(config['courseIngredientMode'])) {
    throw const UnifiedDataException('Invalid Mealtime ingredient setting');
  }
}
