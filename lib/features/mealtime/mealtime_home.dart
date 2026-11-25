import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/storage/local_state_database.dart';
import '../../shared/storage/storage_models.dart';
import 'l10n/app_texts.dart';
import 'l10n/recovery_texts.dart';
import 'models/meal_timer_config.dart';
import 'models/active_meal_timer_session.dart';
import 'screens/first_run_onboarding_screen.dart';
import 'screens/child_name_setup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/result_screen.dart';
import 'models/meal_session_result.dart';
import 'services/local_meal_progress_service.dart';
import 'services/local_settings_service.dart';
import 'services/result_audio_service.dart';
import '../../shared/profile/shared_app_controller.dart';
import '../../app_mode.dart';

/// A real Meal home on the existing Navigator. The caller owns the database.
/// Profile edits are a caller contract until the shared profile owner arrives in P4.
class MealtimeHome extends StatefulWidget {
  const MealtimeHome({
    super.key,
    required this.database,
    required this.onSwitchMode,
    this.profile = const {},
    this.onProfileChanged,
    this.resultAudioServiceFactory,
    this.sharedController,
  });
  final LocalStateDatabase database;
  final VoidCallback onSwitchMode;
  final JsonMap profile;
  final ValueChanged<JsonMap>? onProfileChanged;
  final ResultAudioService Function()? resultAudioServiceFactory;
  final SharedAppController? sharedController;
  @override
  State<MealtimeHome> createState() => _MealtimeHomeState();
}

class _MealtimeHomeState extends State<MealtimeHome> {
  late final _settings = LocalSettingsService(widget.database.mealtime);
  late final _progress =
      widget.sharedController?.mealProgress ??
      LocalMealProgressService(
        widget.database,
        widget.sharedController?.avatars,
      );
  JsonMap get _profile =>
      widget.sharedController?.presentationProfile ?? widget.profile;
  MealTimerConfig? _config;
  bool _onboardingSeen = false;
  List<StoredOutcome> _outcomes = [];
  Object? _error;
  @override
  void initState() {
    super.initState();
    final shared = widget.sharedController;
    if (shared != null && shared.isReady) {
      // The root already loaded and validated this state. Home sections load
      // live session/progress data without replacing the entire home with a spinner.
      _config = ActiveMealTimerSession.decodeConfig(
        shared.modeConfig(AppMode.mealtime),
      );
      _onboardingSeen = shared.hasSeenMealtimeOnboarding;
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final config = await _settings.loadConfig(profile: _profile);
      final seen = await _settings.loadHasSeenFirstRunOnboarding();
      final pending = await _progress.activeSessions.load();
      if (widget.sharedController == null &&
          pending?.pendingCompletion != null) {
        await _progress.recordMealResult(
          pending!.pendingCompletion!,
          vehicleId: pending.config.vehicleId,
        );
      }
      final outcomes = await widget.database.mealtime.unacknowledgedOutcomes();
      await _progress.loadSnapshot();
      for (final outcome in outcomes) {
        decodeRecordedMeal(outcome.result!);
      }
      if (mounted) {
        setState(() {
          _config = config;
          _outcomes = outcomes;
          _onboardingSeen = seen;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _persistConfig(MealTimerConfig config) async {
    final shared = widget.sharedController;
    if (shared == null) {
      await _settings.saveConfig(config);
      widget.onProfileChanged?.call({
        for (final entry in _encode(config).entries)
          if (profileFields.contains(entry.key)) entry.key: entry.value,
      });
    } else {
      await shared.saveModeConfig(
        AppMode.mealtime,
        _encode(config),
        baseline: _encode(_config!),
      );
    }
    if (mounted) setState(() => _config = config);
  }

  Future<void> _update(MealTimerConfig config) async {
    try {
      await _persistConfig(config);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppTexts.of(context).common.completionSaveError),
            action: SnackBarAction(
              label: AppTexts.of(context).common.retry,
              onPressed: () => unawaited(_update(config)),
            ),
          ),
        );
      }
    }
  }

  Future<void> _review(StoredOutcome outcome) async {
    final recorded = decodeRecordedMeal(outcome.result!);
    final entry = recorded.entry;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: MealSessionResult(
            sessionId: entry.id,
            startedAt: entry.startedAt,
            endedAt: entry.endedAt,
            targetDuration: entry.targetDuration,
            actualDuration: entry.actualDuration,
            completedBeforeArrival: entry.completedBeforeArrival,
            mealCompleted: entry.mealCompleted,
            completionStatus: entry.completionStatus,
            selectedIngredientIds: entry.selectedIngredientIds,
          ),
          config: ActiveMealTimerSession.decodeConfig(
            widget.sharedController?.avatars.resolveProfilePaths(
                  outcome.config!,
                ) ??
                outcome.config!,
          ),
          mealProgressService: _progress,
          recordedSession: recorded,
          resultAudioService: widget.resultAudioServiceFactory?.call(),
          onConfigChanged: (config) => unawaited(
            _update(
              _config!.copyWith(
                motivationVideoEnabled: config.motivationVideoEnabled,
                motivationVideoUseCustomInterval:
                    config.motivationVideoUseCustomInterval,
                motivationVideoInterval: config.motivationVideoInterval,
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) await _load();
  }

  JsonMap _encode(MealTimerConfig config) =>
      ActiveMealTimerSession.encodeConfig(config);
  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => unawaited(_load()),
            child: Text(AppTexts.of(context).common.retry),
          ),
        ),
      );
    }
    if (_config == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final current = widget.sharedController == null
        ? _config!
        : ActiveMealTimerSession.decodeConfig(
            widget.sharedController!.modeConfig(AppMode.mealtime),
          );
    if (!_onboardingSeen) {
      return FirstRunOnboardingScreen(
        onCompleted: () async {
          final shared = widget.sharedController;
          if (shared == null) {
            await _settings.saveHasSeenFirstRunOnboarding(true);
          } else {
            await shared.finishMealtimeOnboarding();
          }
          if (mounted) setState(() => _onboardingSeen = true);
        },
      );
    }
    if (current.childName.trim().isEmpty) {
      return ChildNameSetupScreen(
        onNameSaved: (name) =>
            _persistConfig(current.copyWith(childName: name)),
      );
    }
    return HomeScreen(
      config: current,
      mealProgressService: _progress,
      onConfigChanged: (config) => unawaited(_update(config)),
      onSwitchMode: widget.onSwitchMode,
      pendingResultBanner: widget.sharedController != null || _outcomes.isEmpty
          ? null
          : TextButton.icon(
              key: const ValueKey('mealtimePendingResult'),
              icon: const Icon(Icons.receipt_long),
              onPressed: () => unawaited(_review(_outcomes.first)),
              label: Text(
                mealtimeReviewResultText(
                  Localizations.localeOf(context).languageCode,
                ),
              ),
            ),
    );
  }
}
