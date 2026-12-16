import '../../../shared/audio/audio_interruption_monitor.dart';
import '../../../shared/audio/timer_bgm_lifecycle_coordinator.dart';
import '../../../shared/session/session_texts.dart';
import '../../../shared/widgets/timer_home_button.dart';
import '../../../shared/session/session_audio_lease.dart';
import '../../../app_mode.dart';
import '../../../shared/session/active_session_coordinator.dart';
import '../../../shared/session/coordinated_services.dart';
import '../../../shared/session/presentation_lease.dart';
import '../../../shared/session/session_navigation.dart';
import '../../../shared/storage/storage_models.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalogs/meal_ingredient_catalog.dart';
import '../../../catalogs/motivation_asset_catalog.dart';
import '../../../catalogs/vehicle_catalog.dart';
import '../config/app_feature_flags.dart';
import '../config/meal_timer_policy.dart';
import '../controllers/meal_timer_controller.dart';
import '../controllers/motivation_cue_controller.dart';
import '../controllers/timer_active_session_controller.dart';
import '../controllers/timer_completion_flow_controller.dart';
import '../controllers/timer_lifecycle_controller.dart';
import '../l10n/app_texts.dart';
import '../l10n/text_sets.dart';
import '../models/active_meal_timer_session.dart';
import '../models/meal_ingredient.dart';
import '../models/meal_session_result.dart';
import '../models/meal_progress_snapshot.dart';
import '../models/meal_timer_config.dart';
import '../models/vehicle_avatar_presentation.dart';
import '../services/active_meal_timer_session_store.dart';
import '../services/local_meal_progress_service.dart';
import '../services/motivation_audio_service.dart';
import '../services/orientation_service.dart';
import '../../../services/screen_awake_service.dart';
import '../services/timer_audio_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_shadows.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/duration_format.dart';
import '../utils/motivation_video_schedule.dart' as motivation_schedule;
import '../../../widgets/app/app_help_sheet.dart';
import '../widgets/road_painter.dart';
import '../widgets/road_view.dart';
import '../widgets/timer_control_bar.dart';
import 'result_screen.dart';

const _landscapeCourseCanvasSize = Size(1200, 520);
const _compactLandscapeControlsWidth = 72.0;
const _compactLandscapeControlsRightInset =
    _compactLandscapeControlsWidth + AppSpacing.xl;
const _finishDriveShortSfxMinimumDuration = Duration(milliseconds: 1500);
const _finishDriveLongSfxMinimumDuration = Duration(milliseconds: 2500);
const _finishArrivalHoldDuration = Duration(milliseconds: 1000);

const motivationMinimumVideoInterval = Duration(seconds: 10);
const motivationVoiceStartDelay = Duration(milliseconds: 350);
const _motivationVideoIntervalOptions = [
  Duration(minutes: 3),
  Duration(minutes: 5),
  Duration(minutes: 10),
];

enum _CoursePreviewMode { none, startup, overview }

MealTimerConfig _normalizeMealTimerConfig(MealTimerConfig config) {
  final duration = MealTimerPolicy.normalizeDuration(config.duration);
  if (duration == config.duration) {
    return config;
  }

  return config.copyWith(duration: duration);
}

ActiveMealTimerSession _normalizeActiveSession(ActiveMealTimerSession session) {
  return session.copyWith(config: _normalizeMealTimerConfig(session.config));
}

Duration finishDriveDurationForProgress(double startProgress) {
  final remainingProgress = 1 - startProgress.clamp(0.0, 1.0).toDouble();
  final milliseconds = 800 + (3200 * remainingProgress);
  return Duration(milliseconds: milliseconds.round());
}

String? motivationVideoAssetPathForVehicle({
  required String vehicleId,
  required int milestone,
  int Function(int max)? nextInt,
  bool allowTimedMilestone = false,
}) {
  final isProgressMilestone =
      milestone >= 10 && milestone <= 90 && milestone % 10 == 0;
  if (!allowTimedMilestone && !isProgressMilestone) {
    return null;
  }

  return MotivationAssetCatalog.videoPathForVehicle(
    vehicleId,
    nextInt: nextInt,
  );
}

bool canShowMotivationVideoAt({
  required Duration elapsed,
  required Duration? lastShownAt,
  Duration minimumInterval = motivationMinimumVideoInterval,
}) {
  if (lastShownAt == null) {
    return elapsed >= minimumInterval;
  }

  return elapsed - lastShownAt >= minimumInterval;
}

String? motivationVoiceAssetPathForVehicle({
  required bool soundEnabled,
  required String vehicleId,
  required String languageCode,
  int Function(int max)? nextInt,
}) {
  if (!soundEnabled) {
    return null;
  }

  return MotivationAssetCatalog.voicePathForVehicle(
    vehicleId: vehicleId,
    languageCode: languageCode,
    nextInt: nextInt,
  );
}

int? nextMotivationMilestoneForProgress(
  double progress,
  Set<int> shownMilestones,
) {
  return motivation_schedule.nextMotivationMilestoneForProgress(
    progress,
    shownMilestones,
  );
}

bool usesTimedMotivationSchedule(Duration duration) {
  return motivation_schedule.MotivationVideoSchedule.defaults.usesTimedSchedule(
    duration,
  );
}

int? nextTimedMotivationMilestoneForElapsed({
  required Duration elapsed,
  required Duration duration,
  required Set<int> shownMilestones,
  Duration interval = motivation_schedule.motivationDefaultTimedVideoInterval,
}) {
  return motivation_schedule.nextTimedMotivationMilestoneForElapsed(
    elapsed: elapsed,
    duration: duration,
    shownMilestones: shownMilestones,
    interval: interval,
  );
}

int? nextMotivationMilestoneForTimer({
  required Duration duration,
  required Duration elapsed,
  required double progress,
  required Set<int> shownMilestones,
}) {
  return motivation_schedule.MotivationVideoSchedule.defaults
      .nextMilestoneForTimer(
        duration: duration,
        elapsed: elapsed,
        progress: progress,
        shownMilestones: shownMilestones,
      );
}

String timerArrivalDialogMessage({
  required TimerTextSet texts,
  required String vehicleId,
  required String languageCode,
}) {
  final vehicle = VehicleCatalog.findById(vehicleId);
  final vehicleLabel = vehicle.labelForLanguage(languageCode);
  return texts.arrivalDialogMessage(vehicleLabel);
}

class TimerScreen extends StatefulWidget {
  const TimerScreen({
    super.key,
    required this.config,
    required this.mealProgressService,
    required this.onConfigChanged,
    this.screenAwakeService = const WakelockScreenAwakeService(),
    this.orientationService = const SystemOrientationService(),
    this.activeSessionStore,
    this.motivationMediaAvailable = AppFeatureFlags.motivationMediaAvailable,
    this.motivationAudioService,
    this.timerAudioService,
    this.audioInterruptionMonitor,
    this.restoredSession,
    this.now,
    this.sessionHandle,
  });

  final MealTimerConfig config;
  final LocalMealProgressService mealProgressService;
  final ValueChanged<MealTimerConfig> onConfigChanged;
  final ScreenAwakeService screenAwakeService;
  final OrientationService orientationService;
  final ActiveMealTimerSessionStore? activeSessionStore;
  final bool motivationMediaAvailable;
  final MotivationAudioService? motivationAudioService;
  final TimerAudioService? timerAudioService;
  final AudioInterruptionMonitor? audioInterruptionMonitor;
  final ActiveMealTimerSession? restoredSession;
  final UnifiedSessionHandle? sessionHandle;
  final DateTime Function()? now;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerStatusCopy {
  const _TimerStatusCopy({
    required this.progressMessage,
    required this.timeLabel,
    required this.icon,
    required this.iconBackgroundColor,
  });

  final String progressMessage;
  final String timeLabel;
  final IconData icon;
  final Color iconBackgroundColor;
}

class _TimerScreenState extends State<TimerScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  int? _sessionGeneration;
  PresentationLease? _presentationLease;
  OrientationService get _orientationService =>
      _presentationLease ?? widget.orientationService;
  ScreenAwakeService get _screenAwakeService =>
      _presentationLease ?? widget.screenAwakeService;
  late final MealTimerController _controller;
  late final AnimationController _finishDriveController;
  AnimationController? _previewController;
  _CoursePreviewMode _coursePreviewMode = _CoursePreviewMode.none;
  double _courseOverviewReturnProgress = 0;
  _PreviewMessageState _previewMessageState = _PreviewMessageState.none;
  late final MotivationAudioService _motivationAudioService;
  late final bool _ownsMotivationAudioService;
  late final TimerAudioService _timerAudioService;
  late final bool _ownsTimerAudioService;
  late MealTimerConfig _timerConfig;
  final math.Random _motivationRandom = math.Random();
  bool _arrivalObserved = false;
  bool _arrivalPromptPending = false;
  bool _arrivalPromptScheduled = false;
  bool _completionDialogClosing = false;
  int _arrivalPromptRequest = 0;
  bool _suppressRestoredAlarm = false;
  bool _timerEndAlarmAcknowledged = false;
  bool _timerEndAlarmRequested = false;
  int _timerEndAlarmRequest = 0;
  bool _isDisposing = false;
  int _motivationVoiceGeneration = 0;
  Future<void> _startupAudioStopped = Future.value();
  Future<void> _motivationPlaybackOperation = Future.value();
  Future<void> _arrivalAudioStopped = Future.value();
  Future<void>? _timerEndAlarmStopped;
  bool _exitPromptShown = false;
  bool _exitInFlight = false;
  bool _startFailed = false;
  bool _allowExit = false;
  late final MotivationCueController _motivationCueController;
  Timer? _motivationVoiceTimer;
  Timer? _arrivalPromptTimer;
  Timer? _previewTimer;
  Completer<void>? _previewDelayCompleter;

  Future<void> _delay(Duration duration) {
    _cancelPreviewDelay();
    final completer = Completer<void>();
    _previewDelayCompleter = completer;
    _previewTimer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
      if (_previewDelayCompleter == completer) {
        _previewDelayCompleter = null;
      }
    });
    return completer.future;
  }

  void _cancelPreviewDelay() {
    _previewTimer?.cancel();
    _previewTimer = null;
    final completer = _previewDelayCompleter;
    _previewDelayCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  bool get _isStartupPreviewing =>
      _coursePreviewMode == _CoursePreviewMode.startup;

  bool get _isCourseOverviewing =>
      _coursePreviewMode == _CoursePreviewMode.overview;

  bool get _isCameraPreviewActive =>
      _coursePreviewMode != _CoursePreviewMode.none;

  bool _isFinishDriving = false;
  bool _isAppBackgrounded = false;
  bool _motivationPlaybackInFlight = false;
  late final TimerBgmLifecycleCoordinator _bgmLifecycle;
  Future<void> _rideMuteSave = Future.value();
  var _highestHandledCourseMarkerIndex = -1;
  Animation<double>? _finishDriveAnimation;
  MealSessionResult? _pendingFinishDriveResult;
  ActiveMealTimerSession? _pendingCompletionSession;
  RecordedMealSession? _recordedCompletion;
  bool _isCompleting = false;
  bool _deletedCompletion = false;
  double _finishDriveStartProgress = 0;
  late final String _activeSessionId;
  late final TimerActiveSessionController _activeSessionController;
  final TimerCompletionFlowController _completionFlowController =
      const TimerCompletionFlowController();
  final TimerLifecycleController _lifecycleController =
      TimerLifecycleController();

  ActiveMealTimerSessionStore? _coordinatedStore;
  ActiveMealTimerSessionStore get _activeSessionStore =>
      _coordinatedStore ??
      widget.activeSessionStore ??
      widget.mealProgressService.activeSessions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _isAppBackgrounded =
        lifecycle != null && lifecycle != AppLifecycleState.resumed;
    _timerConfig = _normalizeMealTimerConfig(widget.config);
    _motivationAudioService =
        widget.motivationAudioService ??
        (widget.motivationMediaAvailable
            ? AudioplayersMotivationAudioService()
            : const NoOpMotivationAudioService());
    _ownsMotivationAudioService = widget.motivationAudioService == null;
    final handle = widget.sessionHandle;
    if (handle != null) {
      _sessionGeneration = handle.attach();
      _presentationLease = handle.owner.presentation.acquire();
      _coordinatedStore = CoordinatedMealStore(
        handle.owner,
        handle: handle,
        generation: _sessionGeneration,
      );
    }
    _timerAudioService =
        widget.timerAudioService ??
        (widget.sessionHandle == null
            ? AudioplayersTimerAudioService()
            : SessionAudioLease(
                widget.sessionHandle!.owner,
                _presentationLease!,
              ));
    _ownsTimerAudioService =
        widget.timerAudioService == null && widget.sessionHandle == null;
    final restoredSession = widget.restoredSession == null
        ? null
        : _normalizeActiveSession(widget.restoredSession!);
    if (restoredSession == null) {
      _controller =
          widget.sessionHandle?.meal ??
          MealTimerController(config: _timerConfig, now: widget.now);
      _activeSessionId =
          widget.sessionHandle?.key.sessionId ?? _createActiveSessionId();
      _motivationCueController = MotivationCueController();
    } else {
      _timerConfig = restoredSession.config;
      _activeSessionId = restoredSession.sessionId;
      _motivationCueController = MotivationCueController(
        shownMilestones: restoredSession.shownMotivationMilestones,
        lastShownAt: restoredSession.lastMotivationVideoShownAt,
        scheduleStartedAt: restoredSession.motivationScheduleStartedAt,
      );
      _controller =
          widget.sessionHandle?.meal ??
          MealTimerController.fromSession(
            session: restoredSession,
            now: widget.now,
          );
    }
    _suppressRestoredAlarm = restoredSession != null && _controller.hasArrived;
    _activeSessionController = TimerActiveSessionController(
      timerController: _controller,
      store: _activeSessionStore,
      sessionId: _activeSessionId,
      config: () => _timerConfig,
      shownMotivationMilestones: () => _motivationCueController.shownMilestones,
      lastMotivationVideoShownAt: () => _motivationCueController.lastShownAt,
      motivationScheduleStartedAt: () =>
          _motivationCueController.scheduleStartedAt,
    );
    _controller.addListener(_handleTimerChanged);
    _finishDriveController = AnimationController(vsync: this)
      ..addStatusListener(_handleFinishDriveStatusChanged);
    if (_controller.startedAt != null) {
      unawaited(_persistActiveSession());
    }
    unawaited(
      _lifecycleController.allowMealFlowOrientations(_orientationService),
    );
    _applyScreenAwakeSetting();
    _bgmLifecycle = TimerBgmLifecycleCoordinator(
      monitor:
          widget.audioInterruptionMonitor ??
          PlatformAudioInterruptionMonitor.instance,
      initialLifecycleState: lifecycle,
      startOrResumeBgm: (current) =>
          _timerAudioService.startOrResumeBgm(canStart: current),
      canStartBgm: () {
        final start = _controller.startedAt;
        final now = (handle?.owner.now ?? widget.now ?? DateTime.now)();
        if (start == null ||
            now.difference(start) >=
                _timerConfig.duration + _controller.totalPausedDuration) {
          return false;
        }
        return handle == null ||
            handle.canStartBgm(_sessionGeneration!, _presentationLease!);
      },
      pauseBgm: _pauseTimerBgm,
      stopBgm: _stopTimerBgm,
      readConditions: _readTimerBgmConditions,
      canSampleWithAppAudioStopped: _canSampleQuietBgmState,
      initialExternalAudioYield: _timerConfig.bgmYielded,
      onExternalAudioYieldChanged: (yielded) {
        _timerConfig = _timerConfig.copyWith(bgmYielded: yielded);
        if (handle == null) {
          unawaited(_persistActiveSession());
        } else {
          unawaited(
            handle
                .setBgmYielded(_sessionGeneration!, yielded)
                .catchError((Object _) {}),
          );
        }
      },
      canDeactivateAudioSessionSafely: _canDeactivateAudioSessionSafely,
      serializeCompensation: widget.sessionHandle == null
          ? null
          : (action) => widget.sessionHandle!.owner.presentationAudio(
              _presentationLease!,
              (_) => action(),
            ),
    );
    handle?.owner.addListener(_syncSessionAudioSettings);
    _syncSessionAudioSettings();
    _syncTimerAudioWithState();
    if (restoredSession == null) {
      _startPreviewSequence();
    }
  }

  String _createActiveSessionId() {
    return newUnifiedId();
  }

  Future<void> _startPreviewSequence() async {
    final needsPreview = _timerConfig.duration.inMinutes > 5;

    if (!mounted || _exitInFlight || _isStartupPreviewing) return;
    if (_timerConfig.bgmAudible) _bgmLifecycle.checkBeforeStartupAudio();
    setState(() {
      _startFailed = false;
      _coursePreviewMode = _CoursePreviewMode.startup;
    });

    if (needsPreview) {
      _previewController?.dispose();
      _previewController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2000),
      );
      _previewController!.addListener(() => setState(() {}));

      if (_timerConfig.effectsAudible) {
        unawaited(_timerAudioService.playCourseLoading());
      }

      await _delay(const Duration(milliseconds: 500));
      if (!mounted) return;

      await _previewController!.forward();

      if (!mounted) return;
      await _delay(const Duration(milliseconds: 1200));

      if (!mounted) return;
      _previewController!.duration = const Duration(milliseconds: 1000);
      await _previewController!.reverse();

      unawaited(_timerAudioService.stopCourseLoading());
    }

    if (!mounted) return;

    if (_timerConfig.effectsAudible) {
      unawaited(_timerAudioService.playReadyStartBeep());
    }

    setState(() {
      _previewMessageState = _PreviewMessageState.ready;
    });
    await _delay(const Duration(milliseconds: 770));

    if (!mounted) return;
    setState(() {
      _previewMessageState = _PreviewMessageState.go;
    });
    await _delay(const Duration(milliseconds: 770));

    if (!mounted) return;
    _startupAudioStopped = Future.wait([
      _timerAudioService.stopCourseLoading(),
      _timerAudioService.stopReadyStartBeep(),
    ]);

    setState(() {
      _coursePreviewMode = _CoursePreviewMode.none;
      _previewMessageState = _PreviewMessageState.none;
    });
    if (widget.sessionHandle == null) {
      _controller.start();
    } else {
      try {
        await widget.sessionHandle!.owner.begin(
          widget.sessionHandle!,
          _sessionGeneration!,
        );
      } catch (_) {
        if (mounted) {
          _startFailed = true;
          showSessionSaveFailure(
            context,
            onRetry: () {
              if (mounted &&
                  _startFailed &&
                  ModalRoute.of(context)?.isCurrent == true) {
                unawaited(_startPreviewSequence());
              }
            },
          );
        }
        return;
      }
    }
    _syncTimerAudioWithState();
    unawaited(_persistActiveSession());
  }

  Future<void> _startCourseOverview() async {
    if (!_canStartCourseOverview) {
      return;
    }

    _cancelPreviewDelay();
    _previewController?.dispose();
    _previewController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
      value: _controller.progress.clamp(0.0, 1.0).toDouble(),
    )..addListener(() => setState(() {}));

    setState(() {
      _coursePreviewMode = _CoursePreviewMode.overview;
    });

    try {
      await _previewController!
          .animateTo(1, curve: Curves.easeInOutCubic)
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!_shouldContinueCourseOverview()) {
      return;
    }

    await _delay(const Duration(milliseconds: 450));
    if (!_shouldContinueCourseOverview()) {
      return;
    }

    _courseOverviewReturnProgress = _controller.progress
        .clamp(0.0, 1.0)
        .toDouble();
    _previewController!.duration = const Duration(milliseconds: 800);
    try {
      await _previewController!
          .animateBack(
            _courseOverviewReturnProgress,
            curve: Curves.easeInOutCubic,
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!_shouldContinueCourseOverview()) {
      return;
    }

    _finishCourseOverview();
  }

  bool get _canStartCourseOverview {
    return mounted &&
        _timerConfig.duration.inMinutes > 5 &&
        _controller.startedAt != null &&
        !_isCameraPreviewActive &&
        !_isFinishDriving &&
        (_controller.state == MealTimerState.running ||
            _controller.state == MealTimerState.paused);
  }

  bool get _shouldShowCourseOverviewControl {
    return _timerConfig.duration.inMinutes > 5;
  }

  bool _shouldContinueCourseOverview() {
    if (!mounted || !_isCourseOverviewing) {
      return false;
    }

    if (_controller.state == MealTimerState.arrived ||
        _controller.state == MealTimerState.completed ||
        _isFinishDriving) {
      _cancelCourseOverview();
      return false;
    }

    return true;
  }

  void _finishCourseOverview() {
    if (!_isCourseOverviewing || !mounted) {
      return;
    }

    setState(() {
      _coursePreviewMode = _CoursePreviewMode.none;
    });
  }

  void _cancelCourseOverview() {
    if (!_isCourseOverviewing) {
      return;
    }

    _cancelPreviewDelay();
    _previewController?.stop();
    if (!mounted) {
      _coursePreviewMode = _CoursePreviewMode.none;
      return;
    }

    setState(() {
      _coursePreviewMode = _CoursePreviewMode.none;
    });
  }

  void _syncSessionAudioSettings() {
    final handle = widget.sessionHandle;
    final active = handle?.owner.active;
    if (_isDisposing ||
        handle == null ||
        active?.key != handle.key ||
        !handle.isCurrentView(_sessionGeneration!)) {
      return;
    }
    final audio = active!.effectiveConfig;
    final soundEnabled = audio['soundEnabled'] as bool;
    final bgmEnabled = audio['bgmEnabled'] as bool;
    final endAlarmEnabled = audio['endAlarmEnabled'] as bool;
    if (_timerConfig.soundEnabled == soundEnabled &&
        _timerConfig.bgmEnabled == bgmEnabled &&
        _timerConfig.endAlarmEnabled == endAlarmEnabled) {
      return;
    }
    final effectsWereAudible = _timerConfig.effectsAudible;
    setState(() {
      _timerConfig = _timerConfig.copyWith(
        soundEnabled: soundEnabled,
        bgmEnabled: bgmEnabled,
        endAlarmEnabled: endAlarmEnabled,
      );
    });
    if (effectsWereAudible && !_timerConfig.effectsAudible) {
      _motivationVoiceGeneration++;
      _motivationVoiceTimer?.cancel();
      unawaited(_stopArrivalMotivationAudio());
      unawaited(_timerAudioService.stopEffects());
    }
    _syncTimerAudioWithState();
  }

  @override
  void didUpdateWidget(covariant TimerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _timerConfig = _normalizeMealTimerConfig(
        widget.config.copyWith(
          soundEnabled: widget.sessionHandle == null
              ? null
              : _timerConfig.soundEnabled,
          bgmEnabled: widget.sessionHandle == null
              ? null
              : _timerConfig.bgmEnabled,
          endAlarmEnabled: widget.sessionHandle == null
              ? null
              : _timerConfig.endAlarmEnabled,
          rideMuted: _timerConfig.rideMuted,
          bgmYielded: _timerConfig.bgmYielded,
        ),
      );
      unawaited(_persistActiveSession());
    }
    _syncTimerAudioWithState();
    unawaited(
      _lifecycleController.replaceScreenAwakeServiceIfNeeded(
        oldService: oldWidget.screenAwakeService,
        newService: _screenAwakeService,
      ),
    );
    _applyScreenAwakeSetting();
  }

  @override
  void dispose() {
    _isDisposing = true;
    widget.sessionHandle?.owner.removeListener(_syncSessionAudioSettings);
    _bgmLifecycle.dispose();
    _arrivalPromptPending = false;
    _cancelArrivalPrompt();
    _syncTimerEndAlarm();
    WidgetsBinding.instance.removeObserver(this);
    _motivationVoiceTimer?.cancel();
    _arrivalPromptTimer?.cancel();
    _cancelPreviewDelay();
    unawaited(_disposeTimerAudioService());
    unawaited(_disposeMotivationAudioService());
    unawaited(_lifecycleController.lockPortraitIfNeeded(_orientationService));
    unawaited(
      _lifecycleController.disableScreenAwakeIfNeeded(_screenAwakeService),
    );
    _finishDriveController
      ..removeStatusListener(_handleFinishDriveStatusChanged)
      ..dispose();
    _previewController?.dispose();
    _controller.removeListener(_handleTimerChanged);
    if (widget.sessionHandle == null) {
      _controller.dispose();
    } else {
      widget.sessionHandle!.detach(_sessionGeneration!);
      unawaited(
        widget.sessionHandle!.owner
            .releasePresentation(_presentationLease!)
            .catchError((Object _) {}),
      );
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _isAppBackgrounded = false;
        _bgmLifecycle.onAppLifecycleStateChanged(state);
        _controller.refreshFromClock();
        _syncTimerAudioWithState();
        _resumePreviewAudioIfNeeded();
        unawaited(_persistActiveSession());
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _isAppBackgrounded = true;
        _bgmLifecycle.onAppLifecycleStateChanged(state);
        _syncTimerAudioWithState();
        _stopPreviewAudio();
        unawaited(_persistActiveSession());
        break;
    }
  }

  Future<void> _disposeTimerAudioService() async {
    await _stopAllTimerAudio();
    if (_ownsTimerAudioService) {
      await _timerAudioService.dispose();
    }
  }

  Future<void> _disposeMotivationAudioService() async {
    await _stopArrivalMotivationAudio();
    if (_ownsMotivationAudioService) {
      await _motivationAudioService.dispose();
    }
  }

  void _applyScreenAwakeSetting() {
    unawaited(
      _lifecycleController.applyScreenAwakeSetting(
        screenAwakeService: _screenAwakeService,
        keepScreenAwake: widget.config.keepScreenAwake,
      ),
    );
  }

  void _handleTimerChanged() {
    if (!_arrivalObserved && _controller.state == MealTimerState.arrived) {
      _arrivalObserved = true;
      _arrivalPromptPending = true;
      _motivationVoiceTimer?.cancel();
      _motivationCueController.completeActiveCue();
      unawaited(_stopArrivalMotivationAudio());
      unawaited(_persistActiveSession());
    }
    _syncTimerAudioWithState();
    if (_isFinishDriving) return;

    if (_isCourseOverviewing &&
        (_controller.state == MealTimerState.arrived ||
            _controller.state == MealTimerState.completed)) {
      _cancelCourseOverview();
    }
    _maybeShowMotivationVideo();
  }

  bool get _canShowArrivalPrompt =>
      mounted &&
      !_isDisposing &&
      _arrivalPromptPending &&
      !_isAppBackgrounded &&
      !_exitPromptShown &&
      !_allowExit &&
      !_isCompleting &&
      !_completionDialogClosing &&
      !_isFinishDriving &&
      _controller.state == MealTimerState.arrived;

  void _cancelArrivalPrompt() {
    _arrivalPromptRequest++;
    _arrivalPromptTimer?.cancel();
    _arrivalPromptTimer = null;
    _arrivalPromptScheduled = false;
  }

  void _syncArrivalPrompt() {
    if (!_canShowArrivalPrompt) {
      if (_arrivalPromptScheduled) _cancelArrivalPrompt();
      return;
    }
    if (_arrivalPromptScheduled) return;
    _arrivalPromptScheduled = true;
    final request = ++_arrivalPromptRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (request != _arrivalPromptRequest || !_canShowArrivalPrompt) return;
      _arrivalPromptTimer = Timer(const Duration(milliseconds: 900), () {
        if (request != _arrivalPromptRequest || !_canShowArrivalPrompt) return;
        _arrivalPromptScheduled = false;
        _arrivalPromptTimer = null;
        _arrivalPromptPending = false;
        unawaited(_confirmComplete(showFailureOnDecline: true));
      });
    });
    // A dialog can finish between frames without rebuilding the timer screen.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _syncTimerEndAlarm() {
    if (widget.sessionHandle != null) return;
    final shouldPlay =
        mounted &&
        !_isDisposing &&
        _arrivalObserved &&
        !_suppressRestoredAlarm &&
        !_timerEndAlarmAcknowledged &&
        _timerConfig.endAlarmAudible &&
        !_isAppBackgrounded &&
        !_exitPromptShown &&
        !_allowExit &&
        !_isFinishDriving &&
        _pendingCompletionSession == null &&
        _controller.state == MealTimerState.arrived;
    if (shouldPlay == _timerEndAlarmRequested) return;
    _timerEndAlarmRequested = shouldPlay;
    final request = ++_timerEndAlarmRequest;
    if (shouldPlay) {
      unawaited(_startTimerEndAlarmAfterAudioStops(request));
    } else {
      _timerEndAlarmStopped = _timerAudioService.stopTimerEndAlarm();
      unawaited(_timerEndAlarmStopped);
    }
  }

  Future<void> _startTimerEndAlarmAfterAudioStops(int request) async {
    await _arrivalAudioStopped;
    if (!mounted ||
        !_timerEndAlarmRequested ||
        request != _timerEndAlarmRequest) {
      return;
    }
    await _timerAudioService.startTimerEndAlarm();
  }

  void _acknowledgeTimerEndAlarm() {
    if (widget.sessionHandle != null) {
      unawaited(
        widget.sessionHandle!.owner
            .acknowledgeAlarm(expectedKey: widget.sessionHandle!.key)
            .catchError((Object _) {}),
      );
    }
    if (!_controller.hasArrived) return;
    _timerEndAlarmAcknowledged = true;
    _syncTimerEndAlarm();
  }

  Future<void> _stopArrivalMotivationAudio() {
    final playback = _motivationPlaybackOperation;
    final stopped = _arrivalAudioStopped.then((_) async {
      // A voice may still be loading when the stop is requested.
      await playback;
      try {
        await _motivationAudioService.stop();
      } catch (error, stackTrace) {
        debugPrint('Unable to stop arrival motivation audio: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    return _arrivalAudioStopped = stopped;
  }

  void _maybeShowMotivationVideo() {
    if (!widget.motivationMediaAvailable ||
        !mounted ||
        _controller.state != MealTimerState.running ||
        _isCameraPreviewActive ||
        _isFinishDriving) {
      return;
    }

    final cue = _motivationCueController.maybeActivateCue(
      config: _timerConfig,
      elapsed: _controller.elapsed,
      progress: _controller.progress,
      videoPathForVehicle: motivationVideoAssetPathForVehicle,
      nextInt: _motivationRandom.nextInt,
    );
    if (cue == null) {
      return;
    }

    unawaited(_persistActiveSession());
    setState(() {});
    _scheduleMotivationVoice();
  }

  void _scheduleMotivationVoice() {
    if (!widget.motivationMediaAvailable) {
      return;
    }
    _motivationVoiceTimer?.cancel();
    final generation = _motivationVoiceGeneration;
    _motivationVoiceTimer = Timer(motivationVoiceStartDelay, () async {
      await _arrivalAudioStopped;
      if (!mounted ||
          _isDisposing ||
          generation != _motivationVoiceGeneration) {
        return;
      }
      _maybePlayMotivationVoice();
    });
  }

  void _maybePlayMotivationVoice() {
    if (!widget.motivationMediaAvailable ||
        !_timerConfig.effectsAudible ||
        _controller.state != MealTimerState.running ||
        _isAppBackgrounded) {
      return;
    }

    final languageCode = Localizations.localeOf(context).languageCode;
    final voicePath = motivationVoiceAssetPathForVehicle(
      soundEnabled: _timerConfig.effectsAudible,
      vehicleId: _timerConfig.vehicleId,
      languageCode: languageCode,
      nextInt: _motivationRandom.nextInt,
    );
    if (voicePath == null) {
      return;
    }
    _motivationPlaybackOperation = Future.wait([
      _motivationPlaybackOperation,
      _playMotivationVoice(voicePath),
    ]).then((_) {});
    unawaited(_motivationPlaybackOperation);
  }

  Future<void> _playMotivationVoice(String voicePath) async {
    _motivationPlaybackInFlight = true;
    try {
      await _motivationAudioService.playAsset(voicePath);
    } catch (error, stackTrace) {
      debugPrint('Unable to play motivation voice $voicePath: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _motivationPlaybackInFlight = false;
    }
  }

  void _updateMotivationVideoSettings({
    bool? enabled,
    bool? useCustomInterval,
    Duration? interval,
  }) {
    final nextConfig = _timerConfig.copyWith(
      motivationVideoEnabled: enabled,
      motivationVideoUseCustomInterval: useCustomInterval,
      motivationVideoInterval: interval,
    );
    setState(() {
      _timerConfig = nextConfig;
      _motivationCueController.updateSettings(
        config: nextConfig,
        elapsed: _controller.elapsed,
        progress: _controller.progress,
      );
    });

    if (!nextConfig.motivationVideoEnabled) {
      _motivationVoiceTimer?.cancel();
      unawaited(_motivationAudioService.stop());
    }
    widget.onConfigChanged(nextConfig);
    unawaited(_persistActiveSession());
  }

  Future<void> _openMotivationSettings() async {
    if (!widget.motivationMediaAvailable) {
      return;
    }
    final result = await showModalBottomSheet<_MotivationVideoSettingsResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (context) => _MotivationVideoSettingsSheet(config: _timerConfig),
    );
    if (result == null || !mounted) {
      return;
    }

    _updateMotivationVideoSettings(
      enabled: result.enabled,
      useCustomInterval: result.useCustomInterval,
      interval: result.interval,
    );
  }

  void _toggleSoundEnabled() {
    if (!_timerConfig.hasEnabledAudio) return;
    final muted = !_timerConfig.rideMuted;
    setState(() {
      _timerConfig = _timerConfig.copyWith(rideMuted: muted);
    });
    if (muted) {
      _motivationVoiceGeneration++;
      _motivationVoiceTimer?.cancel();
      unawaited(_stopArrivalMotivationAudio());
      unawaited(_timerAudioService.stopEffects());
    } else {
      _bgmLifecycle.onExplicitUserResume();
    }
    _syncTimerAudioWithState();
    _syncPreviewAudioWithSoundEnabled(_timerConfig.effectsAudible);
    _saveRideMute();
  }

  void _saveRideMute() {
    final handle = widget.sessionHandle;
    if (handle == null) {
      unawaited(_persistActiveSession());
      return;
    }
    _rideMuteSave = handle
        .setRideMuted(_sessionGeneration!, _timerConfig.rideMuted)
        .catchError((Object _) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            showSessionSaveFailure(context, onRetry: _saveRideMute);
          }
        });
  }

  void _handleMotivationVideoFinished() {
    if (!mounted || !_motivationCueController.hasActiveCue) {
      return;
    }

    setState(() {
      _motivationCueController.completeActiveCue();
    });
  }

  Future<void> _confirmExit() async {
    if (!mounted) return;
    final handle = widget.sessionHandle;
    if (handle != null) {
      final route = ModalRoute.of(context);
      final generation = _sessionGeneration!;
      bool isCurrent() =>
          mounted &&
          route?.isCurrent == true &&
          handle.isCurrentView(generation);
      if (_exitInFlight || !isCurrent()) return;
      setState(() => _exitInFlight = true);
      try {
        final saved = await _persistActiveSession(forExit: true);
        if (!mounted ||
            !isCurrent() ||
            saved == TimerSessionSaveResult.conflict) {
          return;
        }
        if (saved == TimerSessionSaveResult.busy) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(SessionTexts(context).wait)));
          return;
        }
        if (saved == TimerSessionSaveResult.failed ||
            !await handle.owner.isPresentationDurableForExit(
              handle,
              generation,
              requireResult:
                  _isFinishDriving ||
                  _pendingCompletionSession != null ||
                  _controller.state == MealTimerState.completed,
            )) {
          if (mounted && isCurrent()) {
            showSessionSaveFailure(
              context,
              onRetry: () {
                if (isCurrent()) unawaited(_confirmExit());
              },
            );
          }
          return;
        }
        if (mounted && isCurrent()) {
          await returnToSessionHome(
            context,
            handle.key.mode,
            isCurrent: isCurrent,
          );
        }
      } catch (_) {
        if (mounted && isCurrent()) {
          showSessionSaveFailure(
            context,
            onRetry: () {
              if (isCurrent()) unawaited(_confirmExit());
            },
          );
        }
      } finally {
        if (mounted) setState(() => _exitInFlight = false);
      }
      return;
    }
    if (_exitPromptShown ||
        _allowExit ||
        _isFinishDriving ||
        _isCompleting ||
        _completionDialogClosing ||
        _pendingCompletionSession != null ||
        !mounted) {
      return;
    }

    _exitPromptShown = true;
    final shouldResumeAfterPrompt =
        _controller.state == MealTimerState.running ||
        _controller.state == MealTimerState.arrived;
    if (shouldResumeAfterPrompt) {
      _controller.pause();
      unawaited(_persistActiveSession());
    }

    final route = ModalRoute.of(context);
    final texts = AppTexts.of(context);
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(texts.timer.exitDialogTitle),
          content: Text(texts.timer.exitDialogMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(texts.timer.exitDialogCancelButton),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(texts.timer.exitDialogConfirmButton),
            ),
          ],
        );
      },
    );

    if (!mounted) {
      return;
    }

    _exitPromptShown = false;
    if (shouldExit == true) {
      _allowExit = true;
      _arrivalPromptPending = false;
      _cancelArrivalPrompt();
      _syncTimerEndAlarm();
      if (!await _clearActiveSession(waitForTimerAudio: false)) return;
      if (!mounted) {
        return;
      }
      final navigator = Navigator.of(context);
      if (route != null && navigator.canPop()) {
        navigator.removeRoute(route);
      }
      return;
    }

    if (shouldResumeAfterPrompt && _controller.isPaused) {
      _controller.resume();
      unawaited(_persistActiveSession());
    }
    _syncTimerAudioWithState();
  }

  Future<void> _confirmComplete({bool showFailureOnDecline = false}) async {
    if (_sessionSaveFailed ||
        _isFinishDriving ||
        _isCompleting ||
        _completionDialogClosing) {
      return;
    }
    setState(() => _isCompleting = true);
    ModalRoute<bool>? completionRoute;
    try {
      if (_pendingCompletionSession != null) {
        await _saveCompletionAndOpenResult();
        return;
      }
      _cancelCourseOverview();
      _cancelArrivalPrompt();

      final texts = AppTexts.of(context);
      final arrivalDialogMessage = timerArrivalDialogMessage(
        texts: texts.timer,
        vehicleId: _timerConfig.vehicleId,
        languageCode: Localizations.localeOf(context).languageCode,
      );
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: !showFailureOnDecline,
        builder: (context) {
          completionRoute = ModalRoute.of<bool>(context);
          void respond(bool value) {
            _controller.refreshFromClock();
            _acknowledgeTimerEndAlarm();
            Navigator.of(context).pop(value);
          }

          return AlertDialog(
            title: Text(texts.timer.completeDialogTitle),
            content: Text(
              showFailureOnDecline
                  ? arrivalDialogMessage
                  : texts.timer.completeDialogMessage,
            ),
            actions: [
              TextButton(
                onPressed: () => respond(false),
                child: Text(texts.common.notYet),
              ),
              FilledButton(
                onPressed: () => respond(true),
                child: Text(texts.common.complete),
              ),
            ],
          );
        },
      );

      if (!mounted) {
        return;
      }

      if (showFailureOnDecline || confirmed != null) {
        _acknowledgeTimerEndAlarm();
      }
      if (confirmed != true) {
        if (_completionFlowController.shouldRecordIncompleteResult(
          confirmed: confirmed,
          showFailureOnDecline: showFailureOnDecline,
        )) {
          final session = _activeSessionController.snapshot();
          final result = _controller.complete(
            mealCompleted: false,
            completionStatus: _completionFlowController
                .completionStatusForIncompleteResult(),
          );
          _arrivalPromptPending = false;
          final stopped = _timerEndAlarmStopped;
          if (stopped != null) await stopped;
          if (!mounted) return;
          await _preserveCompletion(session!, result);
        }
        return;
      }

      final session = _activeSessionController.snapshot();
      final result = _controller.complete(
        completionStatus: _completionFlowController
            .completionStatusForConfirmedResult(
              showFailureOnDecline: showFailureOnDecline,
            ),
      );
      _arrivalPromptPending = false;
      final stopped = _timerEndAlarmStopped;
      if (stopped != null) await stopped;
      if (!mounted) return;
      await _preserveCompletion(session!, result);
    } finally {
      if (mounted) {
        _completionDialogClosing = completionRoute != null;
        setState(() => _isCompleting = false);
        if (completionRoute != null) await completionRoute!.completed;
        if (mounted) {
          _completionDialogClosing = false;
          _syncTimerAudioWithState();
        }
      }
    }
  }

  Future<void> _preserveCompletion(
    ActiveMealTimerSession session,
    MealSessionResult result,
  ) async {
    final recordable = _completionFlowController
        .resultWithSelectedIngredients(result: result, config: _timerConfig)
        .copyWith(sessionId: _activeSessionId);
    _pendingCompletionSession = session.copyWith(pendingCompletion: recordable);
    await _saveCompletionAndOpenResult();
  }

  Future<void> _saveCompletionAndOpenResult() async {
    if (_deletedCompletion) {
      await _finishDeletedMealCleanup();
      return;
    }
    final session = _pendingCompletionSession!;
    final result = session.pendingCompletion!;
    try {
      await _activeSessionStore.save(session);
      _recordedCompletion = await widget.mealProgressService.recordMealResult(
        result,
        vehicleId: session.config.vehicleId,
      );
      await _activeSessionStore.clear();
    } on DeletedMealSessionException {
      _deletedCompletion = true;
      await _finishDeletedMealCleanup();
      return;
    } catch (error, stackTrace) {
      if (error is StorageConflict &&
          await widget.mealProgressService
              .isMealSessionDeleted(session.sessionId)
              .catchError((Object _) => false)) {
        _deletedCompletion = true;
        await _finishDeletedMealCleanup();
        return;
      }
      debugPrint('Unable to persist completed meal: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        final texts = AppTexts.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is MealProgressDataException
                  ? texts.mealHistory.deleteRecordDataError
                  : texts.common.completionSaveError,
            ),
            duration: const Duration(days: 1),
            action: error is MealProgressDataException
                ? null
                : SnackBarAction(
                    label: texts.common.retry,
                    onPressed: () => unawaited(_confirmComplete()),
                  ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    _pendingCompletionSession = null;
    if (_completionFlowController.shouldStartFinishDrive(result)) {
      _startFinishDrive(result);
    } else {
      _openResult(result);
    }
  }

  Future<void> _finishDeletedMealCleanup() async {
    if (!mounted) return;
    try {
      await _activeSessionStore.clear();
      _pendingCompletionSession = null;
      if (mounted) {
        if (widget.sessionHandle != null) {
          await returnToSessionHome(context, AppMode.mealtime);
        } else {
          Navigator.of(context).popUntil(
            (route) =>
                route.settings.name == '/mode/mealtime/home' || route.isFirst,
          );
        }
      }
    } catch (_) {
      if (!mounted) return;
      final texts = AppTexts.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(texts.mealHistory.deleteRecordError),
          action: SnackBarAction(
            label: texts.common.retry,
            onPressed: () => unawaited(_finishDeletedMealCleanup()),
          ),
        ),
      );
    }
  }

  void _startFinishDrive(MealSessionResult result) {
    _motivationVoiceTimer?.cancel();
    unawaited(_motivationAudioService.stop());
    final stopTimerAudio = _stopAllTimerAudio();

    _finishDriveStartProgress = _controller.progress.clamp(0.0, 1.0).toDouble();
    final finishDriveDuration = finishDriveDurationForProgress(
      _finishDriveStartProgress,
    );
    _pendingFinishDriveResult = result;
    _finishDriveController
      ..stop()
      ..duration = finishDriveDuration
      ..reset();
    _finishDriveAnimation =
        Tween<double>(begin: _finishDriveStartProgress, end: 1).animate(
          CurvedAnimation(
            parent: _finishDriveController,
            curve: Curves.easeInOutCubic,
          ),
        );

    setState(() {
      _isFinishDriving = true;
      _motivationCueController.completeActiveCue();
    });
    if (_timerConfig.effectsAudible) {
      unawaited(
        stopTimerAudio.then((_) {
          if (!mounted || !_isFinishDriving || !_timerConfig.effectsAudible) {
            return;
          }
          _playFinishDriveSfx(finishDriveDuration);
        }),
      );
    }
    _finishDriveController.forward();
  }

  void _playFinishDriveSfx(Duration finishDriveDuration) {
    if (finishDriveDuration < _finishDriveShortSfxMinimumDuration) {
      return;
    }

    if (finishDriveDuration < _finishDriveLongSfxMinimumDuration) {
      unawaited(_timerAudioService.playFinishDriveShortSfx());
      return;
    }

    unawaited(_timerAudioService.playFinishDriveLongSfx());
  }

  void _handleFinishDriveStatusChanged(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_isFinishDriving) {
      return;
    }

    unawaited(_completeFinishDrive());
  }

  Future<void> _completeFinishDrive() async {
    final result = _pendingFinishDriveResult;
    _pendingFinishDriveResult = null;
    await _timerAudioService.stopFinishDriveSfx();
    if (!mounted || !_isFinishDriving || result == null) {
      return;
    }

    if (_timerConfig.effectsAudible) {
      unawaited(_timerAudioService.playFinishArrivalSfx());
    }
    await Future<void>.delayed(_finishArrivalHoldDuration);
    if (mounted && _isFinishDriving) {
      _openResult(result);
    }
  }

  void _openResult(MealSessionResult result) {
    if (widget.sessionHandle != null) {
      unawaited(
        _rideMuteSave.then((_) async {
          if (mounted) {
            await reviewUnifiedSession(context, widget.sessionHandle!.key);
          }
        }),
      );
      return;
    }
    _arrivalPromptPending = false;
    _cancelArrivalPrompt();
    _acknowledgeTimerEndAlarm();
    final recordableResult = _completionFlowController
        .resultWithSelectedIngredients(result: result, config: _timerConfig);
    _lifecycleController.handOffOrientation();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          recordedSession: _recordedCompletion,
          result: recordableResult,
          config: _timerConfig,
          mealProgressService: widget.mealProgressService,
          orientationService: _orientationService,
        ),
      ),
    );
  }

  bool _sessionSaveFailed = false;
  Future<TimerSessionSaveResult> _persistActiveSession({
    bool forExit = false,
    bool? retryPaused,
  }) async {
    final handle = widget.sessionHandle;
    if (_isCompleting) return TimerSessionSaveResult.busy;
    if (forExit && handle?.preparing == true) {
      return _startFailed
          ? TimerSessionSaveResult.noSnapshot
          : TimerSessionSaveResult.busy;
    }
    if (_pendingCompletionSession != null ||
        (handle?.owner.pending == true && handle?.owner.handle == handle) ||
        _activeSessionController.snapshot() == null) {
      return TimerSessionSaveResult.noSnapshot;
    }
    try {
      await _activeSessionController.persist();
      if (mounted && _sessionSaveFailed) {
        setState(() => _sessionSaveFailed = false);
      }
      return TimerSessionSaveResult.saved;
    } catch (error) {
      if (error is StorageConflict && handle != null) {
        return TimerSessionSaveResult.conflict;
      }
      if (forExit || !mounted) return TimerSessionSaveResult.failed;
      if (widget.sessionHandle == null) _controller.pause();
      setState(() => _sessionSaveFailed = true);
      unawaited(_stopAllTimerAudio());
      final texts = AppTexts.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(texts.common.completionSaveError),
          duration: const Duration(days: 1),
          action: SnackBarAction(
            label: texts.common.retry,
            onPressed: () {
              if (handle != null) {
                if (!mounted ||
                    ModalRoute.of(context)?.isCurrent != true ||
                    handle.owner.active?.key != handle.key ||
                    !handle.isCurrentView(_sessionGeneration!)) {
                  return;
                }
                if (retryPaused == true) _controller.pause();
                if (retryPaused == false) _controller.resume();
              }
              unawaited(_persistActiveSession(retryPaused: retryPaused));
            },
          ),
        ),
      );
      return TimerSessionSaveResult.failed;
    }
  }

  Future<bool> _clearActiveSession({bool waitForTimerAudio = true}) async {
    final stopTimerAudio = _stopAllTimerAudio();
    try {
      await _activeSessionController.clear();
    } catch (error) {
      if (mounted) {
        _allowExit = false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppTexts.of(context).common.completionSaveError),
          ),
        );
      }
      return false;
    }
    if (waitForTimerAudio) {
      await stopTimerAudio;
    }
    return true;
  }

  void _syncTimerAudioWithState() {
    _syncTimerEndAlarm();
    _syncArrivalPrompt();
    _bgmLifecycle.sync();
  }

  Future<bool> _canSampleQuietBgmState() async {
    await _startupAudioStopped;
    if (!mounted || _isDisposing) return false;
    final handle = widget.sessionHandle;
    if (handle != null) {
      await handle.owner.presentationAudio(_presentationLease!, (_) async {});
    }
    return mounted &&
        !_isDisposing &&
        _motivationVoiceTimer?.isActive != true &&
        !_motivationPlaybackInFlight &&
        !_motivationAudioService.isPlaying &&
        !_motivationCueController.hasActiveCue;
  }

  TimerBgmConditions _readTimerBgmConditions() {
    final state = _controller.state;
    return TimerBgmConditions(
      isDisposing: _isDisposing || !mounted,
      soundEnabled: _timerConfig.bgmAudible,
      isStartupPreviewing: _isStartupPreviewing,
      isFinishDriving: _isFinishDriving,
      isFinalized: _pendingCompletionSession != null || _deletedCompletion,
      isRunning: state == MealTimerState.running,
      isPaused: state == MealTimerState.paused,
      isStoppedState:
          state == MealTimerState.idle ||
          state == MealTimerState.arrived ||
          state == MealTimerState.completed,
    );
  }

  bool _canDeactivateAudioSessionSafely() {
    if (!mounted || _isDisposing) return false;
    if (_controller.state == MealTimerState.arrived ||
        _controller.state == MealTimerState.completed) {
      return false;
    }
    if (_arrivalObserved || _timerEndAlarmRequested) {
      return false;
    }
    if (_isStartupPreviewing ||
        _isFinishDriving ||
        _motivationVoiceTimer?.isActive == true ||
        _motivationPlaybackInFlight ||
        _motivationAudioService.isPlaying) {
      return false;
    }
    final handle = widget.sessionHandle;
    if (handle != null) {
      final lease = _presentationLease;
      if (lease == null || !lease.isCurrent) return false;
      if (handle.owner.unacknowledgedAlarmKey != null ||
          handle.owner.active?.phase == SessionPhase.arrived) {
        return false;
      }
    }
    return true;
  }

  Future<void> _pauseTimerBgm() async {
    try {
      await _timerAudioService.pauseBgm();
    } catch (error, stackTrace) {
      debugPrint('Unable to pause timer BGM: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _stopTimerBgm() async {
    try {
      await _timerAudioService.stopBgm();
    } catch (error, stackTrace) {
      debugPrint('Unable to stop timer BGM: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _stopAllTimerAudio() async {
    try {
      _bgmLifecycle.markStopped();
      await _timerAudioService.stopAll();
    } catch (error, stackTrace) {
      debugPrint('Unable to stop timer audio: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  bool get _isInCourseLoadingPhase =>
      _isStartupPreviewing && _previewMessageState == _PreviewMessageState.none;

  void _syncPreviewAudioWithSoundEnabled(bool enabled) {
    if (!_isStartupPreviewing) return;

    if (!enabled) {
      unawaited(_timerAudioService.stopCourseLoading());
      unawaited(_timerAudioService.stopReadyStartBeep());
      return;
    }

    if (_isInCourseLoadingPhase) {
      unawaited(_timerAudioService.playCourseLoading());
    }
  }

  void _stopPreviewAudio() {
    if (!_isStartupPreviewing) return;
    unawaited(_timerAudioService.stopCourseLoading());
    unawaited(_timerAudioService.stopReadyStartBeep());
  }

  void _resumePreviewAudioIfNeeded() {
    if (!_isStartupPreviewing || !_timerConfig.effectsAudible) return;

    if (_isInCourseLoadingPhase) {
      unawaited(_timerAudioService.playCourseLoading());
    }
  }

  void _handleCourseMarkerPassed(int index) {
    if (index <= _highestHandledCourseMarkerIndex) {
      return;
    }

    _highestHandledCourseMarkerIndex = index;
    if (!_timerConfig.effectsAudible ||
        _controller.state != MealTimerState.running ||
        !mounted ||
        _isAppBackgrounded ||
        _isStartupPreviewing ||
        _isFinishDriving) {
      return;
    }

    final playback = _playCourseMarkerSfx();
    _bgmLifecycle.trackMarkerPlayback(playback);
    unawaited(playback);
  }

  Future<void> _playCourseMarkerSfx() async {
    try {
      await _timerAudioService.playMarkerSfx();
    } catch (error, stackTrace) {
      debugPrint('Unable to play course marker SFX: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  String _runningProgressMessage(TimerTextSet texts, double progress) {
    if (progress < 0.25) {
      return texts.progressJustStarted;
    }
    if (progress < 0.5) {
      return texts.progressGoingWell;
    }
    if (progress < 0.8) {
      return texts.progressPastHalfway;
    }
    if (progress < 1.0) {
      return texts.progressAlmostThere;
    }
    return texts.progressArrived;
  }

  _TimerStatusCopy _timerStatusCopy(
    TimerTextSet texts,
    MealTimerState state,
    double progress,
  ) {
    if (_isFinishDriving) {
      return _TimerStatusCopy(
        progressMessage: texts.finishDriveProgressMessage,
        timeLabel: texts.finishDriveTimeLabel,
        icon: Icons.flag_rounded,
        iconBackgroundColor: AppColors.primarySoft,
      );
    }

    return switch (state) {
      MealTimerState.running => _TimerStatusCopy(
        progressMessage: _runningProgressMessage(texts, progress),
        timeLabel: texts.runningArrivalLabel,
        icon: Icons.directions_rounded,
        iconBackgroundColor: AppColors.surfaceMint,
      ),
      MealTimerState.paused => _TimerStatusCopy(
        progressMessage: texts.pausedProgressMessage,
        timeLabel: texts.pausedTimeLabel,
        icon: Icons.local_cafe_rounded,
        iconBackgroundColor: AppColors.surfaceYellow,
      ),
      MealTimerState.arrived || MealTimerState.completed => _TimerStatusCopy(
        progressMessage: texts.arrivedProgressMessage,
        timeLabel: texts.arrivedTimeLabel,
        icon: Icons.flag_rounded,
        iconBackgroundColor: AppColors.primarySoft,
      ),
      MealTimerState.idle => _TimerStatusCopy(
        progressMessage: texts.idleProgressMessage,
        timeLabel: texts.idleTimeLabel,
        icon: Icons.timer_rounded,
        iconBackgroundColor: AppColors.surfaceWarm,
      ),
    };
  }

  ({AppBar appBar, Widget? titleBelow}) _buildPortraitHeader(
    BuildContext context, {
    required String title,
    required List<Widget> actions,
  }) {
    final theme = Theme.of(context);
    final appBarTheme = theme.appBarTheme;
    final titleStyle = appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge;
    final textScaler = MediaQuery.textScalerOf(context);
    final availableWidth =
        MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    const actionWidth = kMinInteractiveDimension;
    const titleSpacing = AppSpacing.sm;
    final actionsWidth = actionWidth * actions.length;
    final hasHomeButton = widget.sessionHandle != null;
    final leadingWidth = hasHomeButton
        ? kMinInteractiveDimension
        : (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)
        ? appBarTheme.leadingWidth ?? kToolbarHeight
        : 0.0;
    final toolbarHeight = hasHomeButton
        ? kToolbarHeight
        : appBarTheme.toolbarHeight ?? kToolbarHeight;

    final painter = TextPainter(
      text: TextSpan(text: title, style: titleStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      locale: Localizations.localeOf(context),
    )..layout();
    final inlineWidth =
        availableWidth - leadingWidth - actionsWidth - 2 * titleSpacing;
    final showInline =
        painter.width.ceilToDouble() <= inlineWidth &&
        painter.height.ceilToDouble() <= toolbarHeight;
    painter.dispose();

    final titleText = Text(
      title,
      style: titleStyle,
      textAlign: TextAlign.center,
      textScaler: textScaler,
      softWrap: !showInline,
    );
    return (
      appBar: AppBar(
        leading: hasHomeButton
            ? TimerHomeButton(
                onPressed: _confirmExit,
                busy: _exitInFlight,
                iconOnly: true,
              )
            : null,
        leadingWidth: leadingWidth,
        toolbarHeight: toolbarHeight,
        titleSpacing: titleSpacing,
        title: showInline ? titleText : null,
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.brown900,
        elevation: 0,
        actionsPadding: EdgeInsets.zero,
        actions: [
          for (final action in actions)
            SizedBox(width: actionWidth, child: action),
        ],
      ),
      titleBelow: showInline
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xs,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Semantics(header: true, child: titleText),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([_controller, _finishDriveController]),
      builder: (context, _) {
        final vehicle = VehicleCatalog.findById(_timerConfig.vehicleId);
        final vehicleAvatar = _timerConfig.avatarPresentationForVehicle(
          vehicle.id,
        );
        final courseIngredients =
            _timerConfig.courseIngredientMode == CourseIngredientMode.off
            ? const <MealIngredientDefinition>[]
            : MealIngredientCatalog.courseSlotsFor(
                _timerConfig.courseIngredientIds,
                slotCount: MealIngredientCatalog.courseSlotCountForDuration(
                  _timerConfig.duration,
                ),
              );
        final timerProgress = _controller.progress.clamp(0.0, 1.0).toDouble();
        final displayProgress = _isFinishDriving
            ? (_finishDriveAnimation?.value ?? _finishDriveStartProgress)
                  .clamp(0.0, 1.0)
                  .toDouble()
            : timerProgress;
        final timerHasStarted = _controller.startedAt != null;
        final canUseTimerControls =
            !_isCompleting &&
            _pendingCompletionSession == null &&
            timerHasStarted &&
            !_isStartupPreviewing &&
            !_isFinishDriving;
        final cameraDisplayProgress = _isCameraPreviewActive
            ? (_previewController?.value ?? 0.0).clamp(0.0, 1.0).toDouble()
            : displayProgress;
        final vehicleDisplayProgress = _isStartupPreviewing
            ? 0.0
            : displayProgress;

        String? previewMessageText;
        switch (_previewMessageState) {
          case _PreviewMessageState.ready:
            previewMessageText = texts.timer.previewReady;
            break;
          case _PreviewMessageState.go:
            previewMessageText = texts.timer.previewGo;
            break;
          case _PreviewMessageState.none:
            previewMessageText = null;
            break;
        }

        final statusCopy = _timerStatusCopy(
          texts.timer,
          _controller.state,
          displayProgress,
        );
        void handlePauseResume() {
          if (!canUseTimerControls || _sessionSaveFailed) {
            return;
          }
          _cancelCourseOverview();
          final wasPaused = _controller.isPaused;
          if (wasPaused) {
            _bgmLifecycle.onExplicitUserResume();
            _controller.resume();
          } else {
            _controller.pause();
          }
          unawaited(_persistActiveSession(retryPaused: !wasPaused));
        }

        final isScreenLandscape =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        final displayedRemaining = _isFinishDriving
            ? Duration.zero
            : _controller.remaining;
        final onMotivationSettings = widget.motivationMediaAvailable
            ? _openMotivationSettings
            : null;
        final handleTimerSoundToggle = _timerConfig.hasEnabledAudio
            ? _toggleSoundEnabled
            : null;
        final soundToggleIcon =
            _timerConfig.hasEnabledAudio && !_timerConfig.rideMuted
            ? Icons.volume_up_rounded
            : Icons.volume_off_rounded;
        final onCourseOverview = _canStartCourseOverview
            ? _startCourseOverview
            : null;

        final portraitHeader = isScreenLandscape
            ? null
            : _buildPortraitHeader(
                context,
                title: texts.timer.courseTitle,
                actions: [
                  IconButton(
                    key: const ValueKey('timerSoundToggleButton'),
                    tooltip: texts.settings.rideSound,
                    icon: Icon(soundToggleIcon),
                    onPressed: handleTimerSoundToggle,
                  ),
                  if (_shouldShowCourseOverviewControl)
                    IconButton(
                      key: const ValueKey('courseOverviewButton'),
                      tooltip: texts.timer.courseOverviewButton,
                      icon: const Icon(Icons.route_rounded),
                      onPressed: onCourseOverview,
                    ),
                  if (onMotivationSettings != null)
                    IconButton(
                      key: const ValueKey('motivationSettingsButton'),
                      tooltip: texts.settings.motivationVideoEnabled,
                      icon: const Icon(Icons.video_settings_rounded),
                      onPressed: onMotivationSettings,
                    ),
                ],
              );

        return PopScope(
          canPop: _allowExit,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              _confirmExit();
            }
          },
          child: Scaffold(
            backgroundColor: AppColors.cream,
            appBar: portraitHeader?.appBar,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isLandscape = isScreenLandscape;

                  final reservesCompactControlsSpace =
                      isLandscape &&
                      constraints.maxHeight - AppSpacing.xs - AppSpacing.md <
                          430;
                  final baseRoadView = RoadView(
                    cameraProgress: cameraDisplayProgress,
                    vehicleProgress: vehicleDisplayProgress,
                    vehicle: vehicle,
                    avatar: vehicleAvatar,
                    motivationVideoAssetPath:
                        _isCameraPreviewActive || _isFinishDriving
                        ? null
                        : widget.motivationMediaAvailable
                        ? _motivationCueController.activeVideoPath
                        : null,
                    motivationVideoMilestone:
                        _isCameraPreviewActive || _isFinishDriving
                        ? null
                        : widget.motivationMediaAvailable
                        ? _motivationCueController.activeMilestone
                        : null,
                    onMotivationVideoFinished: _handleMotivationVideoFinished,
                    showVehicle: !isLandscape,
                    showMotivationVideo:
                        widget.motivationMediaAvailable &&
                        !isLandscape &&
                        !_isCameraPreviewActive,
                    ingredients: courseIngredients,
                    ingredientClearProgress: vehicleDisplayProgress,
                    onCourseMarkerPassed: _handleCourseMarkerPassed,
                    isRoadMotionActive:
                        _isFinishDriving ||
                        _controller.state == MealTimerState.running,
                    courseDuration: _timerConfig.duration,
                  );

                  final roadView = Stack(
                    fit: StackFit.expand,
                    children: [
                      baseRoadView,
                      if (previewMessageText != null)
                        ClipRRect(
                          borderRadius: AppRadius.hero,
                          child: Container(
                            color: Colors.black38,
                            alignment: Alignment.center,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: animation,
                                      child: child,
                                    ),
                                  ),
                              child: Text(
                                previewMessageText,
                                key: ValueKey(previewMessageText),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.white,
                                  fontSize: 40,
                                  fontWeight: FontWeight.w900,
                                  shadows: [
                                    Shadow(
                                      blurRadius: 12,
                                      color: AppColors.black,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                  final landscapeVehicleLayer = isLandscape
                      ? RoadVehicleLayer(
                          cameraProgress: cameraDisplayProgress,
                          vehicleProgress: vehicleDisplayProgress,
                          vehicle: vehicle,
                          avatar: vehicleAvatar,
                          courseDuration: _timerConfig.duration,
                        )
                      : null;
                  final landscapeMotivationVideoLayer =
                      !_isFinishDriving &&
                          widget.motivationMediaAvailable &&
                          !_isCameraPreviewActive &&
                          isLandscape &&
                          _motivationCueController.activeVideoPath != null &&
                          _motivationCueController.activeMilestone != null
                      ? RoadMotivationVideoLayer(
                          assetPath: _motivationCueController.activeVideoPath!,
                          milestone: _motivationCueController.activeMilestone!,
                          reservedRightInset: reservesCompactControlsSpace
                              ? _compactLandscapeControlsRightInset
                              : 0,
                          onFinished: _handleMotivationVideoFinished,
                        )
                      : null;
                  final remainingTimeCard = _timerConfig.showRemainingTime
                      ? _RemainingTimeCard(
                          label: statusCopy.timeLabel,
                          remaining: displayedRemaining,
                          icon: statusCopy.icon,
                          iconBackgroundColor: statusCopy.iconBackgroundColor,
                          semanticLabel: texts.timer.remainingTimeSemanticLabel(
                            statusCopy.timeLabel,
                            formatDuration(displayedRemaining),
                          ),
                          isCompact: isLandscape,
                        )
                      : null;

                  if (isLandscape) {
                    return _LandscapeTimerLayout(
                      progressCard: _ProgressMessageCard(
                        message: statusCopy.progressMessage,
                        progress: displayProgress,
                        isCompact: true,
                      ),
                      remainingTimeBadge: _timerConfig.showRemainingTime
                          ? _RemainingTimeBadge(
                              label: statusCopy.timeLabel,
                              remaining: displayedRemaining,
                              icon: statusCopy.icon,
                              iconBackgroundColor:
                                  statusCopy.iconBackgroundColor,
                              semanticLabel: texts.timer
                                  .remainingTimeSemanticLabel(
                                    statusCopy.timeLabel,
                                    formatDuration(displayedRemaining),
                                  ),
                            )
                          : null,
                      roadView: roadView,
                      vehicleLayer: landscapeVehicleLayer,
                      motivationVideoLayer: landscapeMotivationVideoLayer,
                      onBack: _confirmExit,
                      homeControl: widget.sessionHandle == null
                          ? null
                          : TimerHomeButton(
                              onPressed: _confirmExit,
                              busy: _exitInFlight,
                            ),
                      onMotivationSettings: onMotivationSettings,
                      onSoundToggle: handleTimerSoundToggle,
                      soundToggleIcon: soundToggleIcon,
                      soundToggleLabel: texts.settings.rideSound,
                      showCourseOverviewControl:
                          _shouldShowCourseOverviewControl,
                      onCourseOverview: _shouldShowCourseOverviewControl
                          ? onCourseOverview
                          : null,
                      courseOverviewLabel: texts.timer.courseOverviewButton,
                      controls: TimerControlBar(
                        isPaused: _controller.isPaused,
                        onPauseResume: canUseTimerControls
                            ? handlePauseResume
                            : null,
                        onComplete: canUseTimerControls
                            ? _confirmComplete
                            : null,
                      ),
                      compactControls: _CompactLandscapeControls(
                        isPaused: _controller.isPaused,
                        onMotivationSettings: onMotivationSettings,
                        onSoundToggle: handleTimerSoundToggle,
                        soundToggleIcon: soundToggleIcon,
                        soundToggleLabel: texts.settings.rideSound,
                        showCourseOverviewControl:
                            _shouldShowCourseOverviewControl,
                        onCourseOverview: _shouldShowCourseOverviewControl
                            ? onCourseOverview
                            : null,
                        courseOverviewLabel: texts.timer.courseOverviewButton,
                        onPauseResume: canUseTimerControls
                            ? handlePauseResume
                            : null,
                        onComplete: canUseTimerControls
                            ? _confirmComplete
                            : null,
                      ),
                    );
                  }

                  final titleBelow = portraitHeader?.titleBelow;
                  return CustomScrollView(
                    primary: false,
                    slivers: [
                      if (titleBelow != null)
                        SliverToBoxAdapter(child: titleBelow),
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.xl,
                            AppSpacing.xs,
                            AppSpacing.xl,
                            AppSpacing.xl,
                          ),
                          child: Column(
                            children: [
                              _ProgressMessageCard(
                                message: statusCopy.progressMessage,
                                progress: displayProgress,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Expanded(
                                // Give the scroll view a minimum road height
                                // without asking RoadView for intrinsic size.
                                child: SizedBox(height: 160, child: roadView),
                              ),
                              if (remainingTimeCard != null) ...[
                                const SizedBox(height: AppSpacing.md),
                                remainingTimeCard,
                              ],
                              const SizedBox(height: AppSpacing.md),
                              TimerControlBar(
                                isPaused: _controller.isPaused,
                                onPauseResume: canUseTimerControls
                                    ? handlePauseResume
                                    : null,
                                onComplete: canUseTimerControls
                                    ? _confirmComplete
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LandscapeTimerLayout extends StatelessWidget {
  const _LandscapeTimerLayout({
    required this.progressCard,
    required this.remainingTimeBadge,
    required this.roadView,
    required this.vehicleLayer,
    required this.motivationVideoLayer,
    required this.onBack,
    this.homeControl,
    required this.onMotivationSettings,
    required this.onSoundToggle,
    required this.soundToggleIcon,
    required this.soundToggleLabel,
    required this.showCourseOverviewControl,
    required this.onCourseOverview,
    required this.courseOverviewLabel,
    required this.controls,
    required this.compactControls,
  });

  final Widget progressCard;
  final Widget? remainingTimeBadge;
  final Widget roadView;
  final Widget? vehicleLayer;
  final Widget? motivationVideoLayer;
  final VoidCallback onBack;
  final Widget? homeControl;
  final VoidCallback? onMotivationSettings;
  final VoidCallback? onSoundToggle;
  final IconData soundToggleIcon;
  final String soundToggleLabel;
  final bool showCourseOverviewControl;
  final VoidCallback? onCourseOverview;
  final String courseOverviewLabel;
  final Widget controls;
  final Widget compactControls;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactLandscape = constraints.maxHeight < 430;
          final courseViewportHeight = (constraints.maxHeight - AppSpacing.xl)
              .clamp(360.0, 620.0)
              .toDouble();
          final courseCanvas = _LandscapeCourseCanvas(
            progressCard: progressCard,
            remainingTimeBadge: remainingTimeBadge,
            roadView: roadView,
            vehicleLayer: vehicleLayer,
            motivationVideoLayer: motivationVideoLayer,
            onBack: onBack,
            showBack: homeControl == null,
            onMotivationSettings: onMotivationSettings,
            onSoundToggle: onSoundToggle,
            soundToggleIcon: soundToggleIcon,
            soundToggleLabel: soundToggleLabel,
            showCourseOverviewControl: showCourseOverviewControl,
            onCourseOverview: onCourseOverview,
            courseOverviewLabel: courseOverviewLabel,
            compactControls: isCompactLandscape ? compactControls : null,
          );

          final Widget content;
          if (isCompactLandscape) {
            content = Center(child: courseCanvas);
          } else {
            content = SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: courseViewportHeight,
                    child: Center(child: courseCanvas),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  controls,
                  const SizedBox(height: AppSpacing.md),
                ],
              ),
            );
          }
          if (homeControl == null) return content;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              homeControl!,
              const SizedBox(height: AppSpacing.xs),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }
}

class _CompactLandscapeControls extends StatelessWidget {
  const _CompactLandscapeControls({
    required this.isPaused,
    required this.onMotivationSettings,
    required this.onSoundToggle,
    required this.soundToggleIcon,
    required this.soundToggleLabel,
    required this.showCourseOverviewControl,
    required this.onCourseOverview,
    required this.courseOverviewLabel,
    required this.onPauseResume,
    required this.onComplete,
  });

  final bool isPaused;
  final VoidCallback? onMotivationSettings;
  final VoidCallback? onSoundToggle;
  final IconData soundToggleIcon;
  final String soundToggleLabel;
  final bool showCourseOverviewControl;
  final VoidCallback? onCourseOverview;
  final String courseOverviewLabel;
  final VoidCallback? onPauseResume;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return Column(
      key: const ValueKey('compactLandscapeControls'),
      mainAxisSize: MainAxisSize.min,
      children: [
        _CompactLandscapeButton(
          key: const ValueKey('timerSoundToggleButton'),
          label: soundToggleLabel,
          icon: soundToggleIcon,
          onPressed: onSoundToggle,
          variant: _CompactLandscapeButtonVariant.outline,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (showCourseOverviewControl) ...[
          _CompactLandscapeButton(
            key: const ValueKey('courseOverviewButton'),
            label: courseOverviewLabel,
            icon: Icons.route_rounded,
            onPressed: onCourseOverview,
            variant: _CompactLandscapeButtonVariant.outline,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (onMotivationSettings != null) ...[
          _CompactLandscapeButton(
            key: const ValueKey('motivationSettingsButton'),
            label: texts.settings.motivationVideoEnabled,
            icon: Icons.video_settings_rounded,
            onPressed: onMotivationSettings,
            variant: _CompactLandscapeButtonVariant.outline,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        _CompactLandscapeButton(
          label: isPaused ? texts.timer.resumeButton : texts.timer.pauseButton,
          icon: isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
          onPressed: onPauseResume,
          variant: _CompactLandscapeButtonVariant.outline,
        ),
        const SizedBox(height: AppSpacing.sm),
        _CompactLandscapeButton(
          label: texts.timer.completeMealButton,
          icon: Icons.check_circle_rounded,
          onPressed: onComplete,
          variant: _CompactLandscapeButtonVariant.primary,
        ),
      ],
    );
  }
}

enum _CompactLandscapeButtonVariant { primary, outline }

class _CompactLandscapeButton extends StatelessWidget {
  const _CompactLandscapeButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.variant,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final _CompactLandscapeButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    final isPrimary = variant == _CompactLandscapeButtonVariant.primary;
    final backgroundColor = isEnabled
        ? isPrimary
              ? AppColors.buttonPrimary
              : AppColors.white.withValues(alpha: 0.94)
        : AppColors.brown300.withValues(alpha: 0.30);
    final foregroundColor = isEnabled
        ? isPrimary
              ? AppColors.onButtonPrimary
              : AppColors.brown700
        : AppColors.brown500.withValues(alpha: 0.56);
    final border = isPrimary
        ? null
        : Border.all(color: AppColors.borderSoft, width: 1.4);
    return Semantics(
      label: label,
      button: true,
      child: Tooltip(
        message: label,
        child: SizedBox(
          height: 62,
          width: 62,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: AppRadius.card,
              border: border,
              boxShadow: isEnabled ? AppShadows.buttonSoft : null,
            ),
            child: Material(
              color: AppColors.transparent,
              borderRadius: AppRadius.card,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: Icon(icon, color: foregroundColor, size: 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LandscapeCourseCanvas extends StatelessWidget {
  const _LandscapeCourseCanvas({
    required this.progressCard,
    required this.remainingTimeBadge,
    required this.roadView,
    required this.vehicleLayer,
    required this.motivationVideoLayer,
    required this.onBack,
    this.showBack = true,
    required this.onMotivationSettings,
    required this.onSoundToggle,
    required this.soundToggleIcon,
    required this.soundToggleLabel,
    required this.showCourseOverviewControl,
    required this.onCourseOverview,
    required this.courseOverviewLabel,
    this.compactControls,
  });

  final Widget progressCard;
  final Widget? remainingTimeBadge;
  final Widget roadView;
  final Widget? vehicleLayer;
  final Widget? motivationVideoLayer;
  final VoidCallback onBack;
  final bool showBack;
  final VoidCallback? onMotivationSettings;
  final VoidCallback? onSoundToggle;
  final IconData soundToggleIcon;
  final String soundToggleLabel;
  final bool showCourseOverviewControl;
  final VoidCallback? onCourseOverview;
  final String courseOverviewLabel;
  final Widget? compactControls;

  @override
  Widget build(BuildContext context) {
    final roadBounds = createRoadBounds(_landscapeCourseCanvasSize);

    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: _landscapeCourseCanvasSize.width,
        height: _landscapeCourseCanvasSize.height,
        child: Stack(
          children: [
            Positioned.fill(child: roadView),
            if (remainingTimeBadge == null)
              Positioned(
                left: roadBounds.left,
                top: AppSpacing.md,
                right: _landscapeCourseCanvasSize.width - roadBounds.right,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 588),
                    child: progressCard,
                  ),
                ),
              )
            else
              Positioned(
                left: roadBounds.left,
                right:
                    _landscapeCourseCanvasSize.width -
                    roadBounds.right +
                    360 +
                    AppSpacing.md,
                top: AppSpacing.md,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 588),
                    child: progressCard,
                  ),
                ),
              ),
            Positioned(
              left: AppSpacing.md,
              top: AppSpacing.md,
              child: Row(
                children: [
                  if (showBack)
                    _LandscapeIconButton(
                      label: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      icon: Icons.arrow_back_rounded,
                      onPressed: onBack,
                    ),
                  if (compactControls == null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _LandscapeIconButton(
                      key: const ValueKey('timerSoundToggleButton'),
                      label: soundToggleLabel,
                      icon: soundToggleIcon,
                      onPressed: onSoundToggle,
                    ),
                  ],
                  if (compactControls == null && showCourseOverviewControl) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _LandscapeIconButton(
                      key: const ValueKey('courseOverviewButton'),
                      label: courseOverviewLabel,
                      icon: Icons.route_rounded,
                      onPressed: onCourseOverview,
                    ),
                  ],
                  if (compactControls == null &&
                      onMotivationSettings != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _LandscapeIconButton(
                      key: const ValueKey('motivationSettingsButton'),
                      label: AppTexts.of(
                        context,
                      ).settings.motivationVideoEnabled,
                      icon: Icons.video_settings_rounded,
                      onPressed: onMotivationSettings!,
                    ),
                  ],
                ],
              ),
            ),
            if (remainingTimeBadge != null)
              Positioned(
                right: _landscapeCourseCanvasSize.width - roadBounds.right,
                top: AppSpacing.md,
                child: remainingTimeBadge!,
              ),
            if (vehicleLayer != null) Positioned.fill(child: vehicleLayer!),
            if (motivationVideoLayer != null)
              Positioned.fill(child: motivationVideoLayer!),
            if (compactControls != null)
              Positioned(
                right: AppSpacing.xl,
                top: 0,
                bottom: 0,
                child: Center(
                  child: SizedBox(
                    width: _compactLandscapeControlsWidth,
                    child: compactControls!,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LandscapeIconButton extends StatelessWidget {
  const _LandscapeIconButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceWarm.withValues(alpha: 0.92),
        borderRadius: AppRadius.pill,
        border: Border.all(color: AppColors.borderSoft),
        boxShadow: AppShadows.surface,
      ),
      child: IconButton(
        tooltip: label,
        icon: Icon(icon),
        color: onPressed == null
            ? AppColors.brown500.withValues(alpha: 0.56)
            : AppColors.brown700,
        iconSize: 24,
        onPressed: onPressed,
      ),
    );
  }
}

class _MotivationVideoSettingsResult {
  const _MotivationVideoSettingsResult({
    required this.enabled,
    required this.useCustomInterval,
    required this.interval,
  });

  final bool enabled;
  final bool useCustomInterval;
  final Duration interval;
}

class _MotivationVideoSettingsSheet extends StatefulWidget {
  const _MotivationVideoSettingsSheet({required this.config});

  final MealTimerConfig config;

  @override
  State<_MotivationVideoSettingsSheet> createState() =>
      _MotivationVideoSettingsSheetState();
}

class _MotivationVideoSettingsSheetState
    extends State<_MotivationVideoSettingsSheet> {
  late bool _enabled = widget.config.motivationVideoEnabled;
  late bool _useCustomInterval = widget.config.motivationVideoUseCustomInterval;
  late Duration _interval = _normalizedInterval(
    widget.config.motivationVideoInterval,
  );

  static Duration _normalizedInterval(Duration interval) {
    if (_motivationVideoIntervalOptions.contains(interval)) {
      return interval;
    }

    return _motivationVideoIntervalOptions.first;
  }

  void _showMotivationVideoHelp() {
    final texts = AppTexts.of(context).settings;
    showAppHelpSheet(
      context: context,
      title: texts.motivationVideoHelpTitle,
      bodyParagraphs: texts.motivationVideoHelpBodyParagraphs,
      bulletItems: texts.motivationVideoHelpBulletItems,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final screenSize = MediaQuery.sizeOf(context);
    final isLandscape = screenSize.width > screenSize.height;
    final maxSheetHeight = isLandscape
        ? screenSize.height * 0.78
        : math.max(
            240.0,
            screenSize.height - bottomPadding - AppSpacing.md * 2,
          );
    final sheetBottomPadding = isLandscape
        ? math.max(AppSpacing.sm, bottomPadding)
        : AppSpacing.md + bottomPadding;
    final contentVerticalPadding = isLandscape ? AppSpacing.xs : AppSpacing.sm;
    final sectionBottomPadding = isLandscape ? AppSpacing.sm : AppSpacing.lg;
    final actionBottomPadding = isLandscape ? AppSpacing.sm : AppSpacing.lg;
    final selectedMinutes = _interval.inMinutes;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          sheetBottomPadding,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: AppRadius.card,
              boxShadow: AppShadows.surface,
            ),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: AppRadius.card,
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: contentVerticalPadding,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          isLandscape ? AppSpacing.sm : AppSpacing.md,
                          AppSpacing.sm,
                          AppSpacing.xs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                texts.settings.motivationVideoHelpSummary,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: AppColors.textSecondary,
                                      height: 1.3,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            IconButton(
                              key: const ValueKey(
                                'timerMotivationVideoHelpButton',
                              ),
                              tooltip: texts.settings.motivationVideoHelpTitle,
                              onPressed: _showMotivationVideoHelp,
                              icon: const Icon(Icons.help_outline_rounded),
                              color: AppColors.brown700,
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                      SwitchListTile(
                        key: const ValueKey('motivationVideoEnabledSwitch'),
                        dense: isLandscape,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        title: Text(texts.settings.motivationVideoEnabled),
                        value: _enabled,
                        onChanged: (value) {
                          setState(() => _enabled = value);
                        },
                      ),
                      SwitchListTile(
                        key: const ValueKey(
                          'motivationVideoCustomIntervalSwitch',
                        ),
                        dense: isLandscape,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        title: Text(
                          texts.settings.motivationVideoCustomInterval,
                        ),
                        value: _useCustomInterval,
                        onChanged: _enabled
                            ? (value) {
                                setState(() => _useCustomInterval = value);
                              }
                            : null,
                      ),
                      if (_enabled && _useCustomInterval)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.sm,
                            AppSpacing.lg,
                            sectionBottomPadding,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                texts.settings.motivationVideoInterval,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              SegmentedButton<int>(
                                key: const ValueKey(
                                  'motivationVideoIntervalSegmentedButton',
                                ),
                                segments: [
                                  for (final interval
                                      in _motivationVideoIntervalOptions)
                                    ButtonSegment(
                                      value: interval.inMinutes,
                                      label: Text(
                                        texts.settings
                                            .motivationVideoIntervalSegmentLabel(
                                              interval.inMinutes,
                                            ),
                                      ),
                                    ),
                                ],
                                selected: {selectedMinutes},
                                onSelectionChanged: (selected) {
                                  if (selected.isEmpty) {
                                    return;
                                  }
                                  final interval = Duration(
                                    minutes: selected.first,
                                  );
                                  setState(() => _interval = interval);
                                },
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xs,
                          AppSpacing.lg,
                          actionBottomPadding,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            TextButton(
                              key: const ValueKey(
                                'motivationSettingsCancelButton',
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text(texts.common.cancel),
                            ),
                            FilledButton(
                              key: const ValueKey(
                                'motivationSettingsApplyButton',
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(120, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xl,
                                ),
                              ),
                              onPressed: () {
                                Navigator.of(context).pop(
                                  _MotivationVideoSettingsResult(
                                    enabled: _enabled,
                                    useCustomInterval: _useCustomInterval,
                                    interval: _interval,
                                  ),
                                );
                              },
                              child: Text(texts.common.apply),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressMessageCard extends StatelessWidget {
  const _ProgressMessageCard({
    required this.message,
    required this.progress,
    this.isCompact = false,
  });

  final String message;
  final double progress;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final iconSize = isCompact ? 40.0 : 36.0;
    final compactProgressMinWidth = isCompact ? 180.0 : 0.0;
    final messageStyle = textTheme.titleMedium?.copyWith(
      color: AppColors.brown900,
      fontSize: isCompact ? 23 : null,
      fontWeight: FontWeight.w800,
    );

    if (isCompact) {
      return DecoratedBox(
        key: const ValueKey('timerProgressMessageCard'),
        decoration: BoxDecoration(
          color: AppColors.surfaceWarm,
          borderRadius: AppRadius.card,
          border: Border.all(color: AppColors.borderWarm),
          boxShadow: AppShadows.surface,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surfaceYellow.withValues(alpha: 0.78),
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: AppColors.white),
                ),
                child: SizedBox(
                  width: iconSize,
                  height: iconSize,
                  child: const Center(
                    child: Text(
                      '🏁',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 26, height: 1),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxMessageWidth = math.max(
                      0.0,
                      constraints.maxWidth -
                          AppSpacing.md -
                          compactProgressMinWidth,
                    );
                    return Row(
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: maxMessageWidth,
                          ),
                          child: Text(
                            message,
                            key: const ValueKey('timerProgressMessageText'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: messageStyle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: AppRadius.pill,
                            child: LinearProgressIndicator(
                              key: const ValueKey('timerProgressIndicator'),
                              value: progress,
                              minHeight: 7,
                              backgroundColor: AppColors.borderSoft,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceWarm,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.surface,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? AppSpacing.md : AppSpacing.md,
          vertical: isCompact ? AppSpacing.md : AppSpacing.sm,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surfaceYellow.withValues(alpha: 0.78),
                borderRadius: AppRadius.pill,
                border: Border.all(color: AppColors.white),
              ),
              child: SizedBox(
                width: iconSize,
                height: iconSize,
                child: Center(
                  child: Text(
                    '🏁',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: isCompact ? 26 : 20, height: 1),
                  ),
                ),
              ),
            ),
            SizedBox(width: isCompact ? AppSpacing.sm : AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: messageStyle),
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: AppRadius.pill,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: isCompact ? 7 : 6,
                      backgroundColor: AppColors.borderSoft,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemainingTimeBadge extends StatelessWidget {
  const _RemainingTimeBadge({
    required this.label,
    required this.remaining,
    required this.icon,
    required this.iconBackgroundColor,
    required this.semanticLabel,
  });

  final String label;
  final Duration remaining;
  final IconData icon;
  final Color iconBackgroundColor;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final formattedRemaining = formatDuration(remaining);

    return Semantics(
      label: semanticLabel,
      container: true,
      child: SizedBox(
        key: const ValueKey('remainingTimeBadge'),
        width: 360,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceWarm.withValues(alpha: 0.68),
            borderRadius: AppRadius.pill,
            border: Border.all(color: AppColors.white.withValues(alpha: 0.72)),
            boxShadow: AppShadows.surface,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: iconBackgroundColor,
                    borderRadius: AppRadius.pill,
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(icon, color: AppColors.brown700, size: 26),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: AppColors.textStrong,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  formattedRemaining,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.textStrong,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemainingTimeCard extends StatelessWidget {
  const _RemainingTimeCard({
    required this.label,
    required this.remaining,
    required this.icon,
    required this.iconBackgroundColor,
    required this.semanticLabel,
    this.isCompact = false,
  });

  final String label;
  final Duration remaining;
  final IconData icon;
  final Color iconBackgroundColor;
  final String semanticLabel;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final formattedRemaining = formatDuration(remaining);

    final style = (isCompact ? textTheme.titleMedium : textTheme.titleLarge)
        ?.copyWith(
          color: AppColors.textStrong,
          fontWeight: FontWeight.w900,
          height: 1.04,
        );
    final labelText = Text(
      label,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final timeText = Text(formattedRemaining, style: style);
    final spacing = isCompact ? AppSpacing.xs : AppSpacing.sm;
    final largeText = MediaQuery.textScalerOf(context).scale(16) >= 24;

    return Semantics(
      label: semanticLabel,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceWarm,
          borderRadius: AppRadius.card,
          border: Border.all(color: AppColors.borderSoft),
          boxShadow: AppShadows.surface,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: isCompact ? 48 : 52),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: iconBackgroundColor,
                    borderRadius: AppRadius.pill,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: Icon(icon, color: AppColors.brown700, size: 22),
                  ),
                ),
                SizedBox(width: isCompact ? AppSpacing.sm : AppSpacing.md),
                Flexible(
                  child: largeText
                      ? Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [labelText, timeText],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: labelText),
                            SizedBox(width: spacing),
                            timeText,
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _PreviewMessageState { none, ready, go }
