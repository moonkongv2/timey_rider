import '../../../shared/storage/local_state_database.dart';
import '../../../shared/storage/storage_models.dart';
import '../models/active_meal_timer_session.dart';
import '../models/meal_timer_config.dart';
import '../domain/meal_completion_validation.dart';

/// P3 stores mode settings only. P4 supplies the shared profile snapshot and editor.
class LocalSettingsService {
  LocalSettingsService(this.store);
  final ModeStateStore store;
  Future<MealTimerConfig> loadConfig({JsonMap profile = const {}}) async {
    final settings = Map<String, Object?>.from(
      (await store.load()).payload['settings'] as Map,
    );
    validateMealSettings(settings);
    return ActiveMealTimerSession.decodeConfig({...settings, ...profile});
  }

  Future<void> saveConfig(MealTimerConfig config) => store.saveSettings({
    for (final entry in ActiveMealTimerSession.encodeConfig(config).entries)
      if (!profileFields.contains(entry.key)) entry.key: entry.value,
  });
  Future<bool> loadHasSeenFirstRunOnboarding() async =>
      (await store.load()).payload['onboardingSeen'] as bool;
  Future<void> saveHasSeenFirstRunOnboarding(bool value) =>
      store.saveOnboardingSeen(value);
}
