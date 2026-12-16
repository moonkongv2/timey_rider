import '../shared/audio/audio_interruption_monitor.dart';
import '../shared/audio/timer_bgm_lifecycle_coordinator.dart';
import '../shared/storage/storage_models.dart';
import '../shared/session/session_texts.dart';
import '../shared/widgets/timer_home_button.dart';
import '../shared/session/session_audio_lease.dart';
import '../shared/session/active_session_coordinator.dart';
import '../shared/session/coordinated_services.dart';
import '../shared/session/presentation_lease.dart';
import '../shared/session/session_navigation.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalogs/activity_catalog.dart';
import '../catalogs/activity_marker_catalog.dart';
import '../catalogs/motivation_asset_catalog.dart';
import '../catalogs/vehicle_catalog.dart';
import '../config/app_feature_flags.dart';
import '../controllers/activity_timer_controller.dart';
import '../l10n/app_texts.dart';
import '../l10n/text_sets.dart';
import '../models/active_activity_timer_session.dart';
import '../models/activity.dart';
import '../models/activity_completion_status.dart';
import '../models/activity_marker.dart';
import '../models/activity_session_result.dart';
import '../models/pending_activity_result.dart';
import '../models/activity_timer_config.dart';
import '../models/vehicle_avatar_presentation.dart';
import '../services/active_activity_timer_session_store.dart';
import '../services/local_activity_progress_service.dart';
import '../services/motivation_audio_service.dart';
import '../services/orientation_service.dart';
import '../services/screen_awake_service.dart';
import '../services/timer_audio_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../utils/duration_format.dart';
import '../utils/motivation_video_schedule.dart' as motivation_schedule;
import '../widgets/app/app_help_sheet.dart';
import '../widgets/road_painter.dart';
import '../widgets/road_view.dart';
import '../widgets/timer_control_bar.dart';
import 'result_screen.dart';

const _landscapeCourseCanvasSize = Size(1200, 520);
const _compactLandscapeControlsWidth = 72.0;
const _compactLandscapeControlsRightInset =
    _compactLandscapeControlsWidth + AppSpacing.xl;
const _longCoursePreviewThreshold = Duration(minutes: 5);
const _startupPreviewMessageDelay = Duration(milliseconds: 770);
const _finishDriveShortSfxThreshold = Duration(milliseconds: 1500);
const _finishDriveLongSfxThreshold = Duration(milliseconds: 2500);
const _finishArrivalHoldDuration = Duration(seconds: 1);
const motivationMinimumVideoInterval = Duration(seconds: 10);
const motivationVoiceStartDelay = Duration(milliseconds: 350);
const _motivationVideoIntervalOptions = [
  Duration(minutes: 3),
  Duration(minutes: 5),
  Duration(minutes: 10),
];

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
  required String activityLabel,
}) {
  final vehicle = VehicleCatalog.findById(vehicleId);
  final vehicleLabel = vehicle.labelForLanguage(languageCode);
  return texts.arrivalDialogMessage(vehicleLabel, activityLabel);
}

class TimerScreen extends StatefulWidget {
  const TimerScreen({
    super.key,
    required this.config,
    required this.activityProgressService,
    required this.onConfigChanged,
    this.screenAwakeService = const WakelockScreenAwakeService(),
    this.orientationService = const SystemOrientationService(),
    this.activeSessionStore = const ActiveActivityTimerSessionStore(),
    this.motivationAudioService,
    this.timerAudioService,
    this.audioInterruptionMonitor,
    this.motivationMediaAvailable = AppFeatureFlags.motivationMediaAvailable,
    this.restoredSession,
    this.now,
    this.sessionHandle,
  });

  final ActivityTimerConfig config;
  final LocalActivityProgressService activityProgressService;
  final ValueChanged<ActivityTimerConfig> onConfigChanged;
  final ScreenAwakeService screenAwakeService;
  final OrientationService orientationService;
  final ActiveActivityTimerSessionStore activeSessionStore;
  final MotivationAudioService? motivationAudioService;
  final TimerAudioService? timerAudioService;
  final AudioInterruptionMonitor? audioInterruptionMonitor;
  final bool motivationMediaAvailable;
  final ActiveActivityTimerSession? restoredSession;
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

enum _CoursePreviewMode { none, startup, overview }

class _TimerScreenState extends State<TimerScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  ActiveActivityTimerSessionStore? _coordinatedStore;
  ActiveActivityTimerSessionStore get _activeSessionStore =>
      _coordinatedStore ?? widget.activeSessionStore;
  int? _sessionGeneration;
  PresentationLease? _presentationLease;
  OrientationService get _orientationService =>
      _presentationLease ?? widget.orientationService;
  ScreenAwakeService get _screenAwakeService =>
      _presentationLease ?? widget.screenAwakeService;
  late final ActivityTimerController _controller;
  late final AnimationController _finishDriveController;
  AnimationController? _previewController;
  _CoursePreviewMode _coursePreviewMode = _CoursePreviewMode.none;
  _PreviewMessageState _previewMessageState = _PreviewMessageState.none;
  late final MotivationAudioService _motivationAudioService;
  late final bool _ownsMotivationAudioService;
  late final TimerAudioService _timerAudioService;
  late final bool _ownsTimerAudioService;
  late ActivityTimerConfig _timerConfig;
  final math.Random _motivationRandom = math.Random();
  final Set<int> _shownMotivationMilestones = {};
  bool _arrivalPromptShown = false;
  bool _timerEndAlarmPending = false;
  bool _timerEndAlarmRequested = false;
  int _timerEndAlarmRequest = 0;
  int _motivationVoiceGeneration = 0;
  Future<void> _startupAudioStopped = Future.value();
  Future<void> _motivationPlaybackOperation = Future.value();
  Future<void> _arrivalAudioStopped = Future.value();
  Future<void>? _timerEndAlarmStopped;
  bool _arrivalAcknowledged = false;
  bool _arrivalPanelVisible = false;
  bool _screenAwakeEnabled = false;
  bool _exitPromptShown = false;
  bool _exitInFlight = false;
  bool _startFailed = false;
  bool _allowExit = false;
  int? _activeMotivationMilestone;
  String? _activeMotivationVideoPath;
  Duration? _lastMotivationVideoShownAt;
  Duration _motivationScheduleStartedAt = Duration.zero;
  Timer? _motivationVoiceTimer;
  Timer? _arrivalPromptTimer;
  Timer? _previewTimer;
  Completer<void>? _previewDelayCompleter;
  bool _isFinishDriving = false;
  bool _finishDriveArrivedHolding = false;
  bool _activeSessionFinalized = false;
  bool _completionInFlight = false;
  Animation<double>? _finishDriveAnimation;
  ActivitySessionResult? _pendingFinishDriveResult;
  ActivitySessionResult? _completionAwaitingPersistence;
  double _finishDriveStartProgress = 0;
  DateTime? _arrivalCompletedAt;
  Duration? _arrivalActualDuration;
  bool _handoffOrientation = false;
  bool _isAppResumed = true;
  bool _isDisposing = false;
  bool _courseLoadingPreviewActive = false;
  bool _courseLoadingAudioPlaying = false;
  bool _readyStartBeepPlayed = false;
  bool _readyStartBeepPlaying = false;
  bool _motivationPlaybackInFlight = false;
  late final TimerBgmLifecycleCoordinator _bgmLifecycle;
  Future<void> _rideMuteSave = Future.value();
  int _highestHandledCourseMarkerIndex = -1;
  late final String _activeSessionId;

  ActivityDefinition get _activity =>
      ActivityCatalog.findById(_timerConfig.activityId);

  bool get _isAwaitingArrivalAcknowledgement =>
      !_isFinishDriving &&
      !_arrivalAcknowledged &&
      _controller.state == ActivityTimerState.arrived;

  bool get _isStartupPreviewing =>
      _coursePreviewMode == _CoursePreviewMode.startup;

  bool get _isCourseOverviewing =>
      _coursePreviewMode == _CoursePreviewMode.overview;

  bool get _isCameraPreviewActive =>
      _coursePreviewMode != _CoursePreviewMode.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isAppResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _timerConfig = widget.config;
    _motivationAudioService =
        widget.motivationAudioService ??
        (widget.motivationMediaAvailable
            ? AudioplayersMotivationAudioService()
            : const NoopMotivationAudioService());
    _ownsMotivationAudioService = widget.motivationAudioService == null;
    final handle = widget.sessionHandle;
    if (handle != null) {
      _sessionGeneration = handle.attach();
      _presentationLease = handle.owner.presentation.acquire();
      _coordinatedStore = CoordinatedDailyStore(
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
    final restoredSession = widget.restoredSession;
    if (restoredSession == null) {
      _controller =
          widget.sessionHandle?.daily ??
          ActivityTimerController(config: widget.config, now: widget.now);
      _activeSessionId =
          widget.sessionHandle?.key.sessionId ?? _createActiveSessionId();
    } else {
      _timerConfig = restoredSession.config;
      _shownMotivationMilestones.addAll(
        restoredSession.shownMotivationMilestones,
      );
      _lastMotivationVideoShownAt = restoredSession.lastMotivationVideoShownAt;
      _motivationScheduleStartedAt =
          restoredSession.motivationScheduleStartedAt;
      _activeSessionId = restoredSession.sessionId;
      _controller =
          widget.sessionHandle?.daily ??
          ActivityTimerController.fromSession(
            session: restoredSession,
            now: widget.now,
          );
      if (_controller.state == ActivityTimerState.arrived) {
        _arrivalPromptShown = true;
        _arrivalPanelVisible = true;
        _captureArrivalSnapshot();
      }
    }
    _controller.addListener(_handleTimerChanged);
    _finishDriveController = AnimationController(vsync: this)
      ..addStatusListener(_handleFinishDriveStatusChanged);
    unawaited(_persistActiveSession());
    unawaited(_orientationService.allowTimerOrientations());
    _applyScreenAwakeSetting();
    _bgmLifecycle = TimerBgmLifecycleCoordinator(
      monitor:
          widget.audioInterruptionMonitor ??
          PlatformAudioInterruptionMonitor.instance,
      initialLifecycleState: WidgetsBinding.instance.lifecycleState,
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
      pauseBgm: () => _timerAudioService.pauseBgm(),
      stopBgm: () => _timerAudioService.stopBgm(),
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
    _syncTimerBgm();
    if (restoredSession == null) {
      _startPreviewSequence();
    }
  }

  String _createActiveSessionId() {
    return (widget.now ?? DateTime.now)().microsecondsSinceEpoch.toString();
  }

  Future<void> _startPreviewSequence() async {
    if (!mounted || _exitInFlight || _isStartupPreviewing) return;
    if (_timerConfig.bgmAudible) _bgmLifecycle.checkBeforeStartupAudio();
    try {
      final needsPreview = _timerConfig.duration > _longCoursePreviewThreshold;
      _readyStartBeepPlayed = false;

      setState(() {
        _startFailed = false;
        _coursePreviewMode = _CoursePreviewMode.startup;
      });

      if (needsPreview) {
        final previewController = _ensurePreviewController(
          const Duration(milliseconds: 2000),
        );
        _setCourseLoadingPreviewActive(true);

        await _safeDelay(const Duration(milliseconds: 500));
        if (!mounted || !_isStartupPreviewing) return;

        await previewController.forward().orCancel;

        if (!mounted || !_isStartupPreviewing) return;
        await _safeDelay(const Duration(milliseconds: 1200));

        if (!mounted || !_isStartupPreviewing) return;
        previewController.duration = const Duration(milliseconds: 1000);
        await previewController.reverse().orCancel;
        _setCourseLoadingPreviewActive(false);
        unawaited(_stopCourseLoadingAudio());
      }

      if (!mounted || !_isStartupPreviewing) return;
      _playReadyStartBeep();
      setState(() {
        _previewMessageState = _PreviewMessageState.ready;
      });
      await _safeDelay(_startupPreviewMessageDelay);

      if (!mounted || !_isStartupPreviewing) return;
      setState(() {
        _previewMessageState = _PreviewMessageState.go;
      });
      await _safeDelay(_startupPreviewMessageDelay);

      if (!mounted || !_isStartupPreviewing) return;
      _startupAudioStopped = _stopStartupPreviewAudio();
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
      _syncTimerBgm();
      unawaited(_persistActiveSession());
    } on TickerCanceled {
      return;
    } finally {
      _courseLoadingPreviewActive = false;
      if (!_isStartupPreviewing) {
        unawaited(_stopStartupPreviewAudio());
      } else {
        _syncCourseLoadingAudio();
      }
    }
  }

  AnimationController _ensurePreviewController(Duration duration) {
    final existingController = _previewController;
    if (existingController != null) {
      existingController
        ..stop()
        ..duration = duration
        ..reset();
      return existingController;
    }

    final controller = AnimationController(vsync: this, duration: duration)
      ..addListener(() {
        if (mounted) {
          setState(() {});
        }
      });
    _previewController = controller;
    return controller;
  }

  Future<void> _startCourseOverviewPreview() async {
    if (!mounted ||
        _controller.startedAt == null ||
        _controller.state == ActivityTimerState.arrived ||
        _controller.state == ActivityTimerState.completed ||
        _isStartupPreviewing ||
        _isCourseOverviewing ||
        _isFinishDriving) {
      return;
    }

    _cancelPreviewDelay();
    _previewController?.dispose();
    final previewController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1600),
          value: _controller.progress.clamp(0.0, 1.0).toDouble(),
        )..addListener(() {
          if (mounted) {
            setState(() {});
          }
        });
    _previewController = previewController;

    setState(() {
      _coursePreviewMode = _CoursePreviewMode.overview;
      _previewMessageState = _PreviewMessageState.none;
    });

    try {
      await previewController
          .animateTo(1, curve: Curves.easeInOutCubic)
          .orCancel;
    } on TickerCanceled {
      return;
    }

    if (!_shouldContinueCourseOverviewPreview()) {
      return;
    }

    await _safeDelay(const Duration(milliseconds: 450));
    if (!_shouldContinueCourseOverviewPreview()) {
      return;
    }

    final returnProgress = _controller.progress.clamp(0.0, 1.0).toDouble();
    previewController.duration = const Duration(milliseconds: 800);
    try {
      await previewController
          .animateBack(returnProgress, curve: Curves.easeInOutCubic)
          .orCancel;
    } on TickerCanceled {
      return;
    }

    if (!_shouldContinueCourseOverviewPreview()) {
      return;
    }

    _resetCourseOverviewPreview();
  }

  bool _shouldContinueCourseOverviewPreview() {
    if (!mounted || !_isCourseOverviewing) {
      return false;
    }
    if (_controller.state == ActivityTimerState.arrived ||
        _controller.state == ActivityTimerState.completed ||
        _isFinishDriving) {
      _cancelCourseOverviewPreview();
      return false;
    }
    return true;
  }

  void _cancelCourseOverviewPreview() {
    if (!_isCourseOverviewing) {
      return;
    }
    _cancelPreviewDelay();
    _previewController?.stop();
    _resetCourseOverviewPreview();
  }

  void _resetCourseOverviewPreview() {
    if (!mounted) {
      _coursePreviewMode = _CoursePreviewMode.none;
      return;
    }
    setState(() {
      _coursePreviewMode = _CoursePreviewMode.none;
    });
  }

  Future<void> _safeDelay(Duration duration) async {
    _cancelPreviewDelay();
    final completer = Completer<void>();
    late final Timer timer;
    timer = Timer(duration, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
      if (_previewTimer == timer) {
        _previewTimer = null;
      }
      if (_previewDelayCompleter == completer) {
        _previewDelayCompleter = null;
      }
    });
    _previewTimer = timer;
    _previewDelayCompleter = completer;
    await completer.future;
  }

  void _cancelPreviewDelay() {
    _previewTimer?.cancel();
    _previewTimer = null;
    final completer = _previewDelayCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _previewDelayCompleter = null;
  }

  void _setCourseLoadingPreviewActive(bool active) {
    if (_courseLoadingPreviewActive == active) {
      return;
    }
    _courseLoadingPreviewActive = active;
    _syncCourseLoadingAudio();
  }

  void _syncCourseLoadingAudio() {
    final shouldPlay =
        !_isDisposing &&
        _isStartupPreviewing &&
        _courseLoadingPreviewActive &&
        _timerConfig.effectsAudible &&
        _isAppResumed;
    if (shouldPlay == _courseLoadingAudioPlaying) {
      return;
    }
    _courseLoadingAudioPlaying = shouldPlay;

    if (shouldPlay) {
      unawaited(_timerAudioService.playCourseLoading());
    } else {
      unawaited(_timerAudioService.stopCourseLoading());
    }
  }

  void _playReadyStartBeep() {
    if (_readyStartBeepPlayed ||
        !_timerConfig.effectsAudible ||
        !_isAppResumed) {
      return;
    }
    _readyStartBeepPlayed = true;
    _readyStartBeepPlaying = true;
    unawaited(_timerAudioService.playReadyStartBeep());
  }

  Future<void> _stopCourseLoadingAudio() async {
    if (!_courseLoadingAudioPlaying) {
      return;
    }
    _courseLoadingAudioPlaying = false;
    await _timerAudioService.stopCourseLoading();
  }

  Future<void> _stopReadyStartBeepAudio() async {
    if (!_readyStartBeepPlaying) {
      return;
    }
    _readyStartBeepPlaying = false;
    await _timerAudioService.stopReadyStartBeep();
  }

  Future<void> _stopStartupPreviewAudio() async {
    _courseLoadingPreviewActive = false;
    await Future.wait([_stopCourseLoadingAudio(), _stopReadyStartBeepAudio()]);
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
      unawaited(_stopStartupPreviewAudio());
      unawaited(_timerAudioService.stopEffects());
    }
    _syncTimerBgm();
  }

  @override
  void didUpdateWidget(covariant TimerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _timerConfig = widget.config.copyWith(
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
      );
      unawaited(_persistActiveSession());
      _syncTimerBgm();
      _syncCourseLoadingAudio();
      if (!_timerConfig.effectsAudible) {
        unawaited(_stopReadyStartBeepAudio());
      }
    }
    if (oldWidget.screenAwakeService != _screenAwakeService &&
        _screenAwakeEnabled) {
      unawaited(oldWidget.screenAwakeService.setEnabled(false));
      _screenAwakeEnabled = false;
    }
    _applyScreenAwakeSetting();
  }

  @override
  void dispose() {
    _isDisposing = true;
    widget.sessionHandle?.owner.removeListener(_syncSessionAudioSettings);
    _previewController?.stop();
    _coursePreviewMode = _CoursePreviewMode.none;
    _courseLoadingPreviewActive = false;
    unawaited(_stopStartupPreviewAudio());
    _syncTimerBgm();
    _bgmLifecycle.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _cancelPreviewDelay();
    _motivationVoiceTimer?.cancel();
    _arrivalPromptTimer?.cancel();
    unawaited(_disposeMotivationAudioService());
    unawaited(_disposeTimerAudioService());
    if (!_handoffOrientation) {
      unawaited(_orientationService.lockPortrait());
    }
    if (_screenAwakeEnabled) {
      unawaited(_screenAwakeService.setEnabled(false));
    }
    _previewController?.dispose();
    _finishDriveController
      ..removeStatusListener(_handleFinishDriveStatusChanged)
      ..dispose();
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
        _isAppResumed = true;
        _bgmLifecycle.onAppLifecycleStateChanged(state);
        _controller.refreshFromClock();
        unawaited(_persistActiveSession());
        _syncTimerBgm();
        _syncCourseLoadingAudio();
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _isAppResumed = false;
        _bgmLifecycle.onAppLifecycleStateChanged(state);
        unawaited(_persistActiveSession());
        _syncTimerBgm();
        _syncCourseLoadingAudio();
        unawaited(_stopReadyStartBeepAudio());
        if (_isFinishDriving) {
          unawaited(_timerAudioService.stopFinishDriveSfx());
        }
        break;
    }
  }

  Future<void> _disposeMotivationAudioService() async {
    await _stopArrivalMotivationAudio();
    if (_ownsMotivationAudioService) {
      await _motivationAudioService.dispose();
    }
  }

  Future<void> _disposeTimerAudioService() async {
    if (_ownsTimerAudioService) {
      await _timerAudioService.dispose();
    } else {
      await _timerAudioService.stopAll();
    }
  }

  void _syncTimerEndAlarm() {
    if (widget.sessionHandle != null) return;
    final shouldPlay =
        _timerEndAlarmPending &&
        _controller.state == ActivityTimerState.arrived &&
        !_arrivalAcknowledged &&
        _timerConfig.endAlarmAudible &&
        _isAppResumed &&
        !_isDisposing &&
        !_activeSessionFinalized &&
        !_exitPromptShown &&
        !_isFinishDriving;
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
    _timerEndAlarmPending = false;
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

  void _syncTimerBgm() {
    _syncTimerEndAlarm();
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
        _activeMotivationVideoPath == null;
  }

  TimerBgmConditions _readTimerBgmConditions() {
    final state = _controller.state;
    return TimerBgmConditions(
      isDisposing: _isDisposing,
      soundEnabled: _timerConfig.bgmAudible,
      isStartupPreviewing: _isStartupPreviewing,
      isFinishDriving: _isFinishDriving,
      isFinalized: _activeSessionFinalized,
      isRunning: state == ActivityTimerState.running,
      isPaused: state == ActivityTimerState.paused,
      isStoppedState:
          state == ActivityTimerState.idle ||
          state == ActivityTimerState.arrived ||
          state == ActivityTimerState.completed,
    );
  }

  bool _canDeactivateAudioSessionSafely() {
    if (!mounted || _isDisposing) return false;
    if (_controller.state == ActivityTimerState.arrived ||
        _controller.state == ActivityTimerState.completed) {
      return false;
    }
    if (_timerEndAlarmPending || _timerEndAlarmRequested) {
      return false;
    }
    if (_isStartupPreviewing ||
        _courseLoadingAudioPlaying ||
        _readyStartBeepPlaying ||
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

  void _applyScreenAwakeSetting() {
    final shouldKeepAwake = widget.config.keepScreenAwake;
    if (_screenAwakeEnabled == shouldKeepAwake) {
      return;
    }
    _screenAwakeEnabled = shouldKeepAwake;
    unawaited(_screenAwakeService.setEnabled(shouldKeepAwake));
  }

  void _handleTimerChanged() {
    _syncTimerBgm();
    if (_isFinishDriving) {
      return;
    }

    if (_controller.state != ActivityTimerState.arrived) {
      _maybeShowMotivationVideo();
    }

    if (_arrivalPromptShown ||
        _controller.state != ActivityTimerState.arrived ||
        !mounted) {
      return;
    }

    _cancelCourseOverviewPreview();
    _arrivalPromptShown = true;
    _timerEndAlarmPending = true;
    _motivationVoiceTimer?.cancel();
    _activeMotivationMilestone = null;
    _activeMotivationVideoPath = null;
    unawaited(_stopArrivalMotivationAudio());
    _syncTimerEndAlarm();
    _captureArrivalSnapshot();
    unawaited(_persistActiveSession());
    _arrivalPromptTimer?.cancel();
    _arrivalPromptTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted ||
          _isFinishDriving ||
          _arrivalAcknowledged ||
          _controller.state != ActivityTimerState.arrived) {
        return;
      }
      setState(() {
        _arrivalPanelVisible = true;
      });
    });
  }

  void _maybeShowMotivationVideo() {
    if (!widget.motivationMediaAvailable ||
        !mounted ||
        _controller.state != ActivityTimerState.running ||
        _isFinishDriving ||
        _activeMotivationMilestone != null) {
      return;
    }

    final motivationSchedule =
        motivation_schedule.MotivationVideoSchedule.fromConfig(_timerConfig);
    final usesTimedSchedule = motivationSchedule.usesTimedSchedule(
      _timerConfig.duration,
    );
    final milestone = motivationSchedule.nextMilestoneForTimer(
      duration: _timerConfig.duration,
      elapsed: _controller.elapsed,
      progress: _controller.progress,
      shownMilestones: _shownMotivationMilestones,
      scheduleStartedAt: _motivationScheduleStartedAt,
    );
    if (milestone == null) {
      return;
    }
    if (!canShowMotivationVideoAt(
      elapsed: _controller.elapsed,
      lastShownAt: _lastMotivationVideoShownAt,
    )) {
      return;
    }

    final videoPath = motivationVideoAssetPathForVehicle(
      vehicleId: _timerConfig.vehicleId,
      milestone: milestone,
      nextInt: _motivationRandom.nextInt,
      allowTimedMilestone: usesTimedSchedule,
    );
    if (videoPath == null) {
      return;
    }

    _shownMotivationMilestones.add(milestone);
    _lastMotivationVideoShownAt = _controller.elapsed;
    unawaited(_persistActiveSession());
    setState(() {
      _activeMotivationMilestone = milestone;
      _activeMotivationVideoPath = videoPath;
    });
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
        _controller.state != ActivityTimerState.running ||
        !_isAppResumed) {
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
    _motivationPlaybackOperation = _playMotivationVoice(voicePath);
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
    final schedule = motivation_schedule.MotivationVideoSchedule.fromConfig(
      nextConfig,
    );

    setState(() {
      _timerConfig = nextConfig;
      _motivationScheduleStartedAt = _controller.elapsed;
      _lastMotivationVideoShownAt = _controller.elapsed;
      _shownMotivationMilestones
        ..clear()
        ..addAll(_shownMilestonesForCurrentSchedule(schedule));
      if (!nextConfig.motivationVideoEnabled) {
        _activeMotivationMilestone = null;
        _activeMotivationVideoPath = null;
      }
    });

    if (!nextConfig.motivationVideoEnabled) {
      _motivationVoiceTimer?.cancel();
      unawaited(_motivationAudioService.stop());
    }
    widget.onConfigChanged(nextConfig);
    unawaited(_persistActiveSession());
  }

  void _toggleTimerSound() {
    if (!_timerConfig.hasEnabledAudio) return;
    final muted = !_timerConfig.rideMuted;
    setState(() {
      _timerConfig = _timerConfig.copyWith(rideMuted: muted);
    });

    if (muted) {
      _motivationVoiceGeneration++;
      _motivationVoiceTimer?.cancel();
      unawaited(_stopArrivalMotivationAudio());
      unawaited(_stopReadyStartBeepAudio());
      unawaited(_timerAudioService.stopEffects());
    } else {
      _bgmLifecycle.onExplicitUserResume();
    }
    _syncTimerBgm();
    _syncCourseLoadingAudio();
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

  Iterable<int> _shownMilestonesForCurrentSchedule(
    motivation_schedule.MotivationVideoSchedule schedule,
  ) {
    if (schedule.usesTimedSchedule(_timerConfig.duration)) {
      return const [];
    }

    final reachedPercent = (_controller.progress * 100).floor();
    return [
      for (var milestone = 10; milestone <= 90; milestone += 10)
        if (reachedPercent >= milestone) milestone,
    ];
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

  void _handleMotivationVideoFinished() {
    if (!mounted || _activeMotivationMilestone == null) {
      return;
    }

    setState(() {
      _activeMotivationMilestone = null;
      _activeMotivationVideoPath = null;
    });
  }

  void _handleCourseMarkerPassed(int markerIndex) {
    if (markerIndex <= _highestHandledCourseMarkerIndex) {
      return;
    }
    _highestHandledCourseMarkerIndex = markerIndex;

    if (!_timerConfig.effectsAudible ||
        _controller.state != ActivityTimerState.running ||
        !mounted ||
        _isStartupPreviewing ||
        _isFinishDriving ||
        !_isAppResumed) {
      return;
    }

    final playback = _timerAudioService.playMarkerSfx();
    _bgmLifecycle.trackMarkerPlayback(playback);
    unawaited(playback);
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
                  _activeSessionFinalized ||
                  _isFinishDriving ||
                  _controller.state == ActivityTimerState.completed ||
                  _completionAwaitingPersistence != null,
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
    if (_exitPromptShown || _allowExit || _isFinishDriving || !mounted) {
      return;
    }

    _cancelCourseOverviewPreview();
    _exitPromptShown = true;
    final shouldResumeAfterPrompt =
        _controller.state == ActivityTimerState.running ||
        _controller.state == ActivityTimerState.arrived;
    if (shouldResumeAfterPrompt) {
      _controller.pause();
      _syncTimerBgm();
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
      _activeSessionFinalized = true;
      _syncTimerBgm();
      await _clearActiveSession();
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
      _syncTimerBgm();
      unawaited(_persistActiveSession());
    }
  }

  Future<void> _confirmComplete() async {
    if (!mounted || _completionInFlight || _isFinishDriving) return;
    final pending = _completionAwaitingPersistence;
    if (pending != null) {
      await _runCompletion(() async {
        if (await _persistCompletedResult(pending) && mounted) {
          _openResult(pending);
        }
      });
      return;
    }
    if (_activeSessionFinalized ||
        _controller.startedAt == null ||
        _isStartupPreviewing) {
      return;
    }
    _cancelCourseOverviewPreview();
    if (_isAwaitingArrivalAcknowledgement) {
      _arrivalPromptTimer?.cancel();
      setState(() {
        _arrivalPanelVisible = true;
      });
      return;
    }
    _arrivalPromptTimer?.cancel();
    await _runCompletion(_confirmCompletionDialog);
  }

  Future<void> _confirmCompletionDialog() async {
    final texts = AppTexts.of(context);
    final activity = _activity;
    final languageCode = Localizations.localeOf(context).languageCode;
    final activityLabel = activity.labelForLanguage(languageCode);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(texts.timer.completeDialogTitle(activityLabel)),
          content: Text(texts.timer.completeDialogMessage(activityLabel)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(texts.common.notYet),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(texts.common.complete),
            ),
          ],
        );
      },
    );

    if (!mounted) {
      return;
    }

    if (confirmed != null && _controller.state == ActivityTimerState.arrived) {
      _acknowledgeTimerEndAlarm();
    }
    if (confirmed != true) {
      return;
    }

    final completionStatus = _controller.state == ActivityTimerState.arrived
        ? ActivityCompletionStatus.completedAfterEnd
        : ActivityCompletionStatus.completedBeforeEnd;
    _activeSessionFinalized = true;
    final result = _controller.complete(completionStatus: completionStatus);
    _syncTimerBgm();
    await _saveCompletionAndContinue(result);
  }

  Future<void> _acknowledgeArrival() async {
    if (_isFinishDriving ||
        _arrivalAcknowledged ||
        _controller.state != ActivityTimerState.arrived) {
      return;
    }
    await _completeArrivalFromPanel(completed: true);
  }

  Future<void> _completeArrivalFromPanel({required bool completed}) =>
      _runCompletion(() async {
        if (_activeSessionFinalized ||
            _isFinishDriving ||
            _arrivalAcknowledged ||
            _controller.state != ActivityTimerState.arrived) {
          return;
        }

        _acknowledgeTimerEndAlarm();
        _cancelCourseOverviewPreview();
        _arrivalPromptTimer?.cancel();
        _captureArrivalSnapshot();
        setState(() {
          _arrivalAcknowledged = true;
          _arrivalPanelVisible = false;
        });

        final completionStatus =
            _activity.completionMode ==
                ActivityCompletionMode.timeEndsAutomatically
            ? ActivityCompletionStatus.timeEnded
            : completed
            ? ActivityCompletionStatus.completedAtEnd
            : ActivityCompletionStatus.needsMoreTime;
        _activeSessionFinalized = true;
        final result = _completeArrival(completionStatus: completionStatus);
        _syncTimerBgm();
        await _saveCompletionAndContinue(result);
      });

  Future<void> _runCompletion(Future<void> Function() complete) async {
    if (_completionInFlight || !mounted) return;
    setState(() => _completionInFlight = true);
    try {
      await complete();
    } finally {
      if (mounted) setState(() => _completionInFlight = false);
    }
  }

  Future<void> _saveCompletionAndContinue(ActivitySessionResult result) async {
    final alarmStopped = _timerEndAlarmStopped;
    if (alarmStopped != null) {
      await alarmStopped;
      if (!mounted) return;
    }
    if (!await _persistCompletedResult(result)) return;
    if (!mounted) return;
    if (result.completedBeforeEnd) {
      _startFinishDrive(result);
    } else {
      _openResult(result);
    }
  }

  void _captureArrivalSnapshot() {
    if (_arrivalCompletedAt != null && _arrivalActualDuration != null) {
      return;
    }

    final startedAt = _controller.startedAt;
    _arrivalActualDuration = _timerConfig.duration;
    _arrivalCompletedAt = startedAt == null
        ? (widget.now ?? DateTime.now)()
        : startedAt
              .add(_controller.totalPausedDuration)
              .add(_timerConfig.duration);
  }

  ActivitySessionResult _completeArrival({
    required ActivityCompletionStatus completionStatus,
  }) {
    _captureArrivalSnapshot();
    return _controller.complete(
      completionStatus: completionStatus,
      endedAt: _arrivalCompletedAt,
      actualDuration: _arrivalActualDuration,
    );
  }

  void _startFinishDrive(ActivitySessionResult result) {
    _cancelCourseOverviewPreview();
    _motivationVoiceTimer?.cancel();
    unawaited(_motivationAudioService.stop());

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
      _finishDriveArrivedHolding = false;
      _activeMotivationMilestone = null;
      _activeMotivationVideoPath = null;
    });
    _syncTimerBgm();
    _playFinishDriveSfx(finishDriveDuration);
    _finishDriveController.forward();
  }

  void _handleFinishDriveStatusChanged(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_isFinishDriving) {
      return;
    }

    unawaited(_completeFinishDrive());
  }

  void _playFinishDriveSfx(Duration finishDriveDuration) {
    if (!_timerConfig.effectsAudible || !_isAppResumed) {
      return;
    }
    if (finishDriveDuration < _finishDriveShortSfxThreshold) {
      return;
    }
    if (finishDriveDuration < _finishDriveLongSfxThreshold) {
      unawaited(_timerAudioService.playFinishDriveShortSfx());
      return;
    }
    unawaited(_timerAudioService.playFinishDriveLongSfx());
  }

  Future<void> _completeFinishDrive() async {
    final result = _pendingFinishDriveResult;
    if (result == null || !mounted || !_isFinishDriving) {
      return;
    }

    unawaited(_timerAudioService.stopFinishDriveSfx());
    if (_timerConfig.effectsAudible && _isAppResumed) {
      unawaited(_timerAudioService.playFinishArrivalSfx());
    }
    setState(() {
      _finishDriveArrivedHolding = true;
    });

    await _safeDelay(_finishArrivalHoldDuration);
    if (!mounted || !_isFinishDriving || _pendingFinishDriveResult != result) {
      return;
    }

    _pendingFinishDriveResult = null;
    _openResult(result);
  }

  Future<bool> _persistCompletedResult(ActivitySessionResult result) async {
    try {
      await _activeSessionStore.savePendingResult(
        PendingActivityResult(
          session: ActiveActivityTimerSession(
            sessionId: _activeSessionId,
            startedAt: result.startedAt,
            config: _timerConfig,
            state: ActiveActivityTimerSessionState.arrived,
          ),
          result: _resultWithSelectedMarkers(
            result,
          ).copyWith(sessionId: _activeSessionId),
        ),
      );
      _completionAwaitingPersistence = null;
      return true;
    } catch (error) {
      _completionAwaitingPersistence = result;
      debugPrint('Unable to persist completed activity: $error');
      if (mounted) {
        final texts = AppTexts.of(context).common;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(texts.saveFailureMessage),
            action: SnackBarAction(
              label: texts.retry,
              onPressed: _confirmComplete,
            ),
          ),
        );
      }
      return false;
    }
  }

  void _openResult(ActivitySessionResult result) {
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
    _acknowledgeTimerEndAlarm();
    final recordableResult = _resultWithSelectedMarkers(
      result,
    ).copyWith(sessionId: _activeSessionId);
    _handoffOrientation = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          result: recordableResult,
          activeSessionStore: _activeSessionStore,
          config: _timerConfig,
          activityProgressService: widget.activityProgressService,
          orientationService: _orientationService,
        ),
      ),
    );
  }

  ActivitySessionResult _resultWithSelectedMarkers(
    ActivitySessionResult result,
  ) {
    if (_timerConfig.markerMode != ActivityMarkerMode.manual &&
        _timerConfig.markerMode != ActivityMarkerMode.activityDefault) {
      return result.copyWith(selectedMarkerIds: const []);
    }
    return result.copyWith(selectedMarkerIds: _timerConfig.selectedMarkerIds);
  }

  ActiveActivityTimerSession? _activeSessionSnapshot() {
    final startedAt = _controller.startedAt;
    if (_activeSessionFinalized ||
        _isFinishDriving ||
        startedAt == null ||
        _controller.state == ActivityTimerState.completed) {
      return null;
    }

    return ActiveActivityTimerSession(
      sessionId: _activeSessionId,
      startedAt: startedAt,
      config: _timerConfig,
      state: switch (_controller.state) {
        ActivityTimerState.paused => ActiveActivityTimerSessionState.paused,
        ActivityTimerState.arrived => ActiveActivityTimerSessionState.arrived,
        _ => ActiveActivityTimerSessionState.running,
      },
      totalPausedDuration: _controller.totalPausedDuration,
      pausedAt: _controller.pausedAt,
      shownMotivationMilestones: Set.unmodifiable(_shownMotivationMilestones),
      lastMotivationVideoShownAt: _lastMotivationVideoShownAt,
      motivationScheduleStartedAt: _motivationScheduleStartedAt,
    );
  }

  Future<TimerSessionSaveResult> _persistActiveSession({
    bool forExit = false,
    bool? retryPaused,
  }) async {
    final handle = widget.sessionHandle;
    if (forExit &&
        (_completionInFlight || _completionAwaitingPersistence != null)) {
      return TimerSessionSaveResult.busy;
    }
    if (forExit && handle?.preparing == true) {
      return _startFailed
          ? TimerSessionSaveResult.noSnapshot
          : TimerSessionSaveResult.busy;
    }
    if (_activeSessionFinalized ||
        (handle?.owner.pending == true && handle?.owner.handle == handle)) {
      return TimerSessionSaveResult.noSnapshot;
    }
    final session = _activeSessionSnapshot();
    if (session == null) return TimerSessionSaveResult.noSnapshot;
    try {
      await _activeSessionStore.save(session);
      return TimerSessionSaveResult.saved;
    } catch (error, stackTrace) {
      if (error is StorageConflict && handle != null) {
        return TimerSessionSaveResult.conflict;
      }
      if (!forExit && handle != null && mounted) {
        showSessionSaveFailure(
          context,
          onRetry: () {
            if (!mounted ||
                ModalRoute.of(context)?.isCurrent != true ||
                handle.owner.active?.key != handle.key ||
                !handle.isCurrentView(_sessionGeneration!)) {
              return;
            }
            if (retryPaused == true) _controller.pause();
            if (retryPaused == false) _controller.resume();
            unawaited(_persistActiveSession(retryPaused: retryPaused));
          },
        );
      }
      debugPrint('Unable to save active activity timer session: $error');
      debugPrintStack(stackTrace: stackTrace);
      return TimerSessionSaveResult.failed;
    }
  }

  Future<void> _clearActiveSession() async {
    try {
      await _activeSessionStore.clear();
    } catch (error, stackTrace) {
      debugPrint('Unable to clear active activity timer session: $error');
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
    ActivityTimerState state,
    double progress,
  ) {
    if (_isFinishDriving && !_finishDriveArrivedHolding) {
      return _TimerStatusCopy(
        progressMessage: texts.finishDriveProgressMessage,
        timeLabel: texts.finishDriveTimeLabel,
        icon: Icons.flag_rounded,
        iconBackgroundColor: AppColors.primarySoft,
      );
    }

    return switch (state) {
      ActivityTimerState.running => _TimerStatusCopy(
        progressMessage: _runningProgressMessage(texts, progress),
        timeLabel: texts.remainingTimeLabel,
        icon: Icons.directions_rounded,
        iconBackgroundColor: AppColors.surfaceMint,
      ),
      ActivityTimerState.paused => _TimerStatusCopy(
        progressMessage: texts.pausedProgressMessage,
        timeLabel: texts.pausedTimeLabel,
        icon: Icons.local_cafe_rounded,
        iconBackgroundColor: AppColors.surfaceYellow,
      ),
      ActivityTimerState.arrived ||
      ActivityTimerState.completed => _TimerStatusCopy(
        progressMessage: texts.arrivedProgressMessage,
        timeLabel: texts.arrivedTimeLabel,
        icon: Icons.flag_rounded,
        iconBackgroundColor: AppColors.primarySoft,
      ),
      ActivityTimerState.idle => _TimerStatusCopy(
        progressMessage: texts.idleProgressMessage,
        timeLabel: texts.idleTimeLabel,
        icon: Icons.timer_rounded,
        iconBackgroundColor: AppColors.surfaceWarm,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([
        _controller,
        _finishDriveController,
        if (_previewController != null) _previewController!,
      ]),
      builder: (context, _) {
        final activity = _activity;
        final vehicle = VehicleCatalog.findById(_timerConfig.vehicleId);
        final vehicleAvatar = _timerConfig.avatarPresentationForVehicle(
          vehicle.id,
        );
        final courseMarkers = _timerConfig.markerMode == ActivityMarkerMode.off
            ? const <ActivityMarkerDefinition>[]
            : ActivityMarkerCatalog.courseSlotsFor(
                _timerConfig.markerIds,
                slotCount: ActivityMarkerCatalog.courseSlotCountForDuration(
                  _timerConfig.duration,
                ),
              );
        final timerProgress = _controller.progress.clamp(0.0, 1.0).toDouble();
        final displayProgress = _isFinishDriving
            ? (_finishDriveAnimation?.value ?? _finishDriveStartProgress)
                  .clamp(0.0, 1.0)
                  .toDouble()
            : timerProgress;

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
          if (_isFinishDriving) {
            return;
          }
          _cancelCourseOverviewPreview();
          final wasPaused = _controller.isPaused;
          if (wasPaused) {
            _bgmLifecycle.onExplicitUserResume();
            _controller.resume();
          } else {
            _controller.pause();
          }
          unawaited(_persistActiveSession(retryPaused: !wasPaused));
        }

        final isAwaitingArrivalAcknowledgement =
            _isAwaitingArrivalAcknowledgement;
        final timerHasStarted = _controller.startedAt != null;
        final canUseTimerControls =
            timerHasStarted && !_isStartupPreviewing && !_isFinishDriving;
        final shouldShowArrivalPanel =
            isAwaitingArrivalAcknowledgement && _arrivalPanelVisible;
        final languageCode = Localizations.localeOf(context).languageCode;
        final activityLabel = activity.labelForLanguage(languageCode);
        final vehicleLabel = vehicle.labelForLanguage(languageCode);
        final arrivalPanel = shouldShowArrivalPanel
            ? _ArrivalActionPanel(
                title: texts.timer.arrivedProgressMessage,
                message:
                    _activity.completionMode ==
                        ActivityCompletionMode.timeEndsAutomatically
                    ? texts.timer.arrivalReachedMessage(vehicleLabel)
                    : timerArrivalDialogMessage(
                        texts: texts.timer,
                        vehicleId: _timerConfig.vehicleId,
                        languageCode: languageCode,
                        activityLabel: activityLabel,
                      ),
                primaryLabel:
                    _activity.completionMode ==
                        ActivityCompletionMode.timeEndsAutomatically
                    ? texts.timer.arrivalResultButton
                    : texts.common.complete,
                secondaryLabel:
                    _activity.completionMode ==
                        ActivityCompletionMode.timeEndsAutomatically
                    ? null
                    : texts.common.notYet,
                onPrimary: _acknowledgeArrival,
                onSecondary:
                    _activity.completionMode ==
                        ActivityCompletionMode.timeEndsAutomatically
                    ? null
                    : () => _completeArrivalFromPanel(completed: false),
              )
            : null;
        final completeLabel = isAwaitingArrivalAcknowledgement
            ? texts.timer.arrivalConfirmButton
            : texts.common.complete;
        final retryCompletion = _completionAwaitingPersistence != null;
        final handleComplete =
            !canUseTimerControls ||
                _completionInFlight ||
                (_activeSessionFinalized && !retryCompletion)
            ? null
            : isAwaitingArrivalAcknowledgement && !retryCompletion
            ? () {
                _arrivalPromptTimer?.cancel();
                setState(() {
                  _arrivalPanelVisible = true;
                });
              }
            : _confirmComplete;
        final handlePauseResumeAction =
            !canUseTimerControls ||
                _completionInFlight ||
                _activeSessionFinalized ||
                isAwaitingArrivalAcknowledgement
            ? null
            : handlePauseResume;
        final handleMotivationSettings = widget.motivationMediaAvailable
            ? _openMotivationSettings
            : null;
        final handleTimerSoundToggle = _timerConfig.hasEnabledAudio
            ? _toggleTimerSound
            : null;
        final isRideAudioEnabled =
            _timerConfig.hasEnabledAudio && !_timerConfig.rideMuted;
        final canShowCourseOverview =
            _timerConfig.duration > _longCoursePreviewThreshold &&
            timerHasStarted &&
            _controller.state != ActivityTimerState.arrived &&
            _controller.state != ActivityTimerState.completed &&
            !_isStartupPreviewing &&
            !_isFinishDriving;
        final handleCourseOverview = !canShowCourseOverview
            ? null
            : _isCourseOverviewing
            ? null
            : _startCourseOverviewPreview;

        final orientation = MediaQuery.orientationOf(context);
        final isLandscape = orientation == Orientation.landscape;
        final displayedRemaining = _isFinishDriving
            ? Duration.zero
            : _controller.remaining;

        return PopScope(
          canPop: _allowExit,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              _confirmExit();
            }
          },
          child: Scaffold(
            backgroundColor: AppColors.cream,
            appBar: isLandscape
                ? null
                : AppBar(
                    leading: widget.sessionHandle == null
                        ? null
                        : TimerHomeButton(
                            onPressed: _confirmExit,
                            busy: _exitInFlight,
                          ),
                    toolbarHeight: widget.sessionHandle == null
                        ? null
                        : TimerHomeButton.preferredHeight(context),
                    leadingWidth: widget.sessionHandle == null
                        ? null
                        : TimerHomeButton.preferredWidth(context),
                    title: Text(texts.timer.missionTitle),
                    backgroundColor: AppColors.cream,
                    foregroundColor: AppColors.brown900,
                    elevation: 0,
                    actions: [
                      IconButton(
                        key: const ValueKey('timerSoundToggleButton'),
                        tooltip: texts.settings.rideSound,
                        icon: Icon(
                          isRideAudioEnabled
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                        ),
                        onPressed: handleTimerSoundToggle,
                      ),
                      if (handleMotivationSettings != null)
                        IconButton(
                          key: const ValueKey('motivationSettingsButton'),
                          tooltip: texts.settings.motivationVideoEnabled,
                          icon: const Icon(Icons.video_settings_rounded),
                          onPressed: handleMotivationSettings,
                        ),
                      if (canShowCourseOverview)
                        IconButton(
                          key: const ValueKey('courseOverviewButton'),
                          tooltip: texts.timer.viewCourseButton,
                          icon: const Icon(Icons.map_rounded),
                          onPressed: handleCourseOverview,
                        ),
                    ],
                  ),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final reservesCompactControlsSpace =
                      isLandscape &&
                      constraints.maxHeight - AppSpacing.xs - AppSpacing.md <
                          430;
                  final baseRoadView = RoadView(
                    cameraProgress: cameraDisplayProgress,
                    vehicleProgress: vehicleDisplayProgress,
                    vehicle: vehicle,
                    avatar: vehicleAvatar,
                    motivationVideoAssetPath: _isFinishDriving
                        ? null
                        : _activeMotivationVideoPath,
                    motivationVideoMilestone: _isFinishDriving
                        ? null
                        : _activeMotivationMilestone,
                    onMotivationVideoFinished: _handleMotivationVideoFinished,
                    showVehicle: !isLandscape,
                    showMotivationVideo: !isLandscape,
                    markers: courseMarkers,
                    markerClearProgress: vehicleDisplayProgress,
                    onCourseMarkerPassed: _handleCourseMarkerPassed,
                    isRoadMotionActive:
                        _isFinishDriving ||
                        _controller.state == ActivityTimerState.running,
                    courseDuration: _timerConfig.duration,
                    orientation: orientation,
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
                          orientation: orientation,
                        )
                      : null;
                  final landscapeMotivationVideoLayer =
                      !_isFinishDriving &&
                          isLandscape &&
                          _activeMotivationVideoPath != null &&
                          _activeMotivationMilestone != null
                      ? RoadMotivationVideoLayer(
                          assetPath: _activeMotivationVideoPath!,
                          milestone: _activeMotivationMilestone!,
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
                      arrivalPanel: arrivalPanel,
                      onBack: _confirmExit,
                      homeControl: widget.sessionHandle == null
                          ? null
                          : TimerHomeButton(
                              onPressed: _confirmExit,
                              busy: _exitInFlight,
                            ),
                      isSoundEnabled: isRideAudioEnabled,
                      onSoundToggle: handleTimerSoundToggle,
                      onMotivationSettings: handleMotivationSettings,
                      showCourseOverview: canShowCourseOverview,
                      onCourseOverview: handleCourseOverview,
                      controls:
                          arrivalPanel ??
                          TimerControlBar(
                            isPaused: _controller.isPaused,
                            completeLabel: completeLabel,
                            onPauseResume: handlePauseResumeAction,
                            onComplete: handleComplete,
                          ),
                      compactControls: _CompactLandscapeControls(
                        isPaused: _controller.isPaused,
                        completeLabel: completeLabel,
                        isSoundEnabled: isRideAudioEnabled,
                        onSoundToggle: handleTimerSoundToggle,
                        onMotivationSettings: handleMotivationSettings,
                        showCourseOverview: canShowCourseOverview,
                        onCourseOverview: handleCourseOverview,
                        onPauseResume: handlePauseResumeAction,
                        onComplete: handleComplete,
                      ),
                    );
                  }

                  return Padding(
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
                        Expanded(child: roadView),
                        if (remainingTimeCard != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          remainingTimeCard,
                        ],
                        const SizedBox(height: AppSpacing.md),
                        arrivalPanel ??
                            TimerControlBar(
                              isPaused: _controller.isPaused,
                              completeLabel: completeLabel,
                              onPauseResume: handlePauseResumeAction,
                              onComplete: handleComplete,
                            ),
                      ],
                    ),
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
    required this.arrivalPanel,
    required this.onBack,
    this.homeControl,
    required this.isSoundEnabled,
    required this.onSoundToggle,
    required this.onMotivationSettings,
    required this.showCourseOverview,
    required this.onCourseOverview,
    required this.controls,
    required this.compactControls,
  });

  final Widget progressCard;
  final Widget? remainingTimeBadge;
  final Widget roadView;
  final Widget? vehicleLayer;
  final Widget? motivationVideoLayer;
  final Widget? arrivalPanel;
  final VoidCallback onBack;
  final Widget? homeControl;
  final bool isSoundEnabled;
  final VoidCallback? onSoundToggle;
  final VoidCallback? onMotivationSettings;
  final bool showCourseOverview;
  final VoidCallback? onCourseOverview;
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
            arrivalPanel: isCompactLandscape ? arrivalPanel : null,
            onBack: onBack,
            showBack: homeControl == null,
            isSoundEnabled: isSoundEnabled,
            onSoundToggle: onSoundToggle,
            onMotivationSettings: onMotivationSettings,
            showCourseOverview: showCourseOverview,
            onCourseOverview: onCourseOverview,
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
    required this.completeLabel,
    required this.isSoundEnabled,
    required this.onSoundToggle,
    required this.onMotivationSettings,
    required this.showCourseOverview,
    required this.onCourseOverview,
    required this.onPauseResume,
    required this.onComplete,
  });

  final bool isPaused;
  final String completeLabel;
  final bool isSoundEnabled;
  final VoidCallback? onSoundToggle;
  final VoidCallback? onMotivationSettings;
  final bool showCourseOverview;
  final VoidCallback? onCourseOverview;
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
          label: texts.settings.rideSound,
          icon: isSoundEnabled
              ? Icons.volume_up_rounded
              : Icons.volume_off_rounded,
          onPressed: onSoundToggle,
          variant: _CompactLandscapeButtonVariant.outline,
        ),
        const SizedBox(height: AppSpacing.sm),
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
        if (showCourseOverview) ...[
          _CompactLandscapeButton(
            key: const ValueKey('courseOverviewButton'),
            label: texts.timer.viewCourseButton,
            icon: Icons.map_rounded,
            onPressed: onCourseOverview,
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
          label: completeLabel,
          icon: Icons.check_circle_rounded,
          onPressed: onComplete,
          variant: _CompactLandscapeButtonVariant.primary,
        ),
      ],
    );
  }
}

class _ArrivalActionPanel extends StatelessWidget {
  const _ArrivalActionPanel({
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final titleStyle = textTheme.titleMedium?.copyWith(
      color: AppColors.brown900,
      fontSize: isLandscape ? 22 : null,
      fontWeight: FontWeight.w900,
    );
    final messageStyle = textTheme.bodyMedium?.copyWith(
      color: AppColors.brown700,
      fontSize: isLandscape ? 18 : null,
      fontWeight: FontWeight.w700,
      height: 1.35,
    );
    final buttonTextStyle = textTheme.titleMedium?.copyWith(
      fontSize: isLandscape ? 18 : null,
      fontWeight: FontWeight.w900,
    );
    final buttonStyle = isLandscape
        ? const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(56)),
          )
        : null;

    return DecoratedBox(
      key: const ValueKey('arrivalActionPanel'),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.96),
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm, width: 1.3),
        boxShadow: AppShadows.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.flag_rounded,
                  color: AppColors.primary,
                  size: isLandscape ? 30 : null,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(title, style: titleStyle)),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(message, style: messageStyle),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                if (secondaryLabel != null && onSecondary != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('arrivalSecondaryButton'),
                      style: buttonStyle,
                      onPressed: onSecondary,
                      child: Text(secondaryLabel!, style: buttonTextStyle),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('arrivalPrimaryButton'),
                    style: buttonStyle,
                    onPressed: onPrimary,
                    child: Text(
                      primaryLabel,
                      style: buttonTextStyle?.copyWith(
                        color: AppColors.onButtonPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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
    required this.arrivalPanel,
    required this.onBack,
    this.showBack = true,
    required this.isSoundEnabled,
    required this.onSoundToggle,
    required this.onMotivationSettings,
    required this.showCourseOverview,
    required this.onCourseOverview,
    this.compactControls,
  });

  final Widget progressCard;
  final Widget? remainingTimeBadge;
  final Widget roadView;
  final Widget? vehicleLayer;
  final Widget? motivationVideoLayer;
  final Widget? arrivalPanel;
  final VoidCallback onBack;
  final bool showBack;
  final bool isSoundEnabled;
  final VoidCallback? onSoundToggle;
  final VoidCallback? onMotivationSettings;
  final bool showCourseOverview;
  final VoidCallback? onCourseOverview;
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
                      label: AppTexts.of(context).settings.rideSound,
                      icon: isSoundEnabled
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      onPressed: onSoundToggle,
                    ),
                    if (onMotivationSettings != null) ...[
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
                    if (showCourseOverview) ...[
                      const SizedBox(width: AppSpacing.sm),
                      _LandscapeIconButton(
                        key: const ValueKey('courseOverviewButton'),
                        label: AppTexts.of(context).timer.viewCourseButton,
                        icon: Icons.map_rounded,
                        onPressed: onCourseOverview,
                      ),
                    ],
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
            if (arrivalPanel != null)
              Positioned(
                left: roadBounds.left + 180,
                right:
                    _landscapeCourseCanvasSize.width -
                    roadBounds.right +
                    _compactLandscapeControlsRightInset,
                bottom: AppSpacing.md,
                child: arrivalPanel!,
              ),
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
        color: AppColors.brown700,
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

  final ActivityTimerConfig config;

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
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(
                  message,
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style:
                              (isCompact
                                      ? textTheme.titleMedium
                                      : textTheme.titleLarge)
                                  ?.copyWith(
                                    color: AppColors.textStrong,
                                    fontWeight: FontWeight.w900,
                                    height: 1.04,
                                  ),
                        ),
                      ),
                      SizedBox(
                        width: isCompact ? AppSpacing.xs : AppSpacing.sm,
                      ),
                      Text(
                        formattedRemaining,
                        style:
                            (isCompact
                                    ? textTheme.titleMedium
                                    : textTheme.titleLarge)
                                ?.copyWith(
                                  color: AppColors.textStrong,
                                  fontWeight: FontWeight.w900,
                                  height: 1.04,
                                ),
                      ),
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
