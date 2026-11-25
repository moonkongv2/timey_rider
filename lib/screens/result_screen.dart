import '../shared/storage/storage_models.dart';
import '../models/active_activity_timer_session.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/session/session_navigation.dart';
import '../app_mode.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_texts.dart';
import '../l10n/text_sets.dart';
import '../models/activity_completion_status.dart';
import '../models/activity_progress_snapshot.dart';
import '../models/activity_session_result.dart';
import '../models/activity_timer_config.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';
import '../navigation/app_route_observer.dart';
import '../services/local_activity_progress_service.dart';
import '../services/active_activity_timer_session_store.dart';
import '../services/orientation_service.dart';
import '../services/result_audio_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../widgets/app/app_help_sheet.dart';
import '../widgets/activity_progress_error.dart';
import '../widgets/flying_sticker_animation.dart';
import '../widgets/result_sticker_album_button.dart';
import '../widgets/result_sticker_album_sheet.dart';
import 'reward_goal_screen.dart';
import 'timer_screen.dart';

const _fallbackSuccessVideoPath = 'assets/videos/result_motorcycle_success.mp4';
const _failedResultBackgroundLandscapePath =
    'assets/images/result_failed_bg_landscape.webp';
const _failedResultBackgroundPortraitPath =
    'assets/images/result_failed_bg_portrait.webp';
const _successResultBackgroundLandscapePath =
    'assets/images/result_success_bg_landscape.webp';
const _successResultBackgroundPortraitPath =
    'assets/images/result_success_bg_portrait.webp';
const _failureRiderImageBasePath = 'assets/images/riders';
const _compactLandscapeRewardWidth = 252.0;
const _compactLandscapeMessageWidth = 420.0;
const _resultVideoPathsByVehicle = {
  'motorcycle': 'assets/videos/result_motorcycle_success.mp4',
  'fire_truck': 'assets/videos/result_fire_truck_success.mp4',
  'police_car': 'assets/videos/result_police_car_success.mp4',
  'excavator': 'assets/videos/result_excavator_success.mp4',
  'airplane': 'assets/videos/result_airplane_success.mp4',
  'bus': 'assets/videos/result_bus_success.mp4',
  'supercar': 'assets/videos/result_supercar_success.mp4',
  'train': 'assets/videos/result_train_success.mp4',
  't_rex': 'assets/videos/result_t_rex_success.mp4',
  'shark': 'assets/videos/result_shark_success.mp4',
  'brachio': 'assets/videos/result_brachio_success.mp4',
  'pteranodon': 'assets/videos/result_pteranodon_success.mp4',
};

bool isPositiveResult(ActivityCompletionStatus status) {
  return activityCompletionStatusIsCompleted(status);
}

bool isRewardableResult(ActivityCompletionStatus status) {
  return activityCompletionStatusCanReceiveSticker(status);
}

List<AppHelpSection> _resultHelpSections(
  ResultTextSet texts,
  ActivityCompletionStatus status,
) {
  return [
    AppHelpSection(
      title: texts.resultHelpMeaningTitle(status),
      bulletItems: texts.resultHelpMeaningItems(status),
    ),
    AppHelpSection(
      title: texts.resultHelpSayTitle(status),
      bulletItems: texts.resultHelpSayItems(status),
    ),
    AppHelpSection(
      title: texts.resultHelpAvoidTitle(status),
      bulletItems: texts.resultHelpAvoidItems(status),
    ),
    AppHelpSection(
      title: texts.resultHelpNextCourseTitle(status),
      bulletItems: texts.resultHelpNextCourseItems(status),
    ),
  ];
}

Future<void> _showResultHelpSheet(
  BuildContext context, {
  required ActivityCompletionStatus status,
}) {
  final texts = AppTexts.of(context).result;
  return showAppHelpSheet(
    context: context,
    title: texts.helpTitle(status),
    sections: _resultHelpSections(texts, status),
  );
}

String resultVideoAssetPathForVehicle({required String vehicleId}) {
  return _resultVideoPathsByVehicle[vehicleId] ?? _fallbackSuccessVideoPath;
}

String failureRiderAssetPathForVehicle({required String vehicleId}) {
  return '$_failureRiderImageBasePath/rider_$vehicleId.webp';
}

BoxFit resultIntroMediaFitForSize(Size size) {
  return size.width > size.height ? BoxFit.contain : BoxFit.cover;
}

typedef ResultIntroControllerFactory =
    VideoPlayerController Function(String assetPath);

class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.result,
    required this.config,
    required this.activityProgressService,
    required this.onConfigChanged,
    this.introControllerFactory,
    this.orientationService = const SystemOrientationService(),
    this.resultAudioService,
    this.activeSessionStore = const ActiveActivityTimerSessionStore(),
    this.recordedSession,
  });

  final RecordedActivitySession? recordedSession;
  final ActivitySessionResult result;
  final ActivityTimerConfig config;
  final LocalActivityProgressService activityProgressService;
  final ValueChanged<ActivityTimerConfig> onConfigChanged;
  final ResultIntroControllerFactory? introControllerFactory;
  final OrientationService orientationService;
  final ResultAudioService? resultAudioService;
  final ActiveActivityTimerSessionStore activeSessionStore;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen>
    with WidgetsBindingObserver, RouteAware {
  static const _successImagePath = 'assets/images/result_success.webp';

  VideoPlayerController? _introController;
  Future<RecordedActivitySession>? _recordedSession;
  ActivitySessionResult? _resultForRecording;
  bool _recordFailed = false;
  bool _checking = true;
  bool _saving = false;
  bool _deleted = false;
  Object? _recordError;
  RecordedActivitySession? _savedRecord;
  int _operationGeneration = 0;
  bool? _receiveSticker;
  bool _introFinished = false;
  bool _introFallback = false;
  bool _handoffOrientation = false;
  bool _flyingAnimationFinished = false;
  bool _isAppResumed = true;
  late final ResultAudioService _resultAudioService;
  late final bool _ownsResultAudioService;
  final GlobalKey _albumButtonKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resultAudioService =
        widget.resultAudioService ?? AudioplayersResultAudioService();
    _ownsResultAudioService = widget.resultAudioService == null;
    unawaited(widget.orientationService.allowTimerOrientations());
    unawaited(_prepareResult());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) {
      appRouteObserver.subscribe(this, route);
    }
  }

  bool get _needsStickerChoice {
    return widget.result.receiveSticker == null &&
        activityCompletionStatusIsCompleted(widget.result.completionStatus);
  }

  String get _entryId =>
      widget.result.sessionId ??
      widget.result.endedAt.microsecondsSinceEpoch.toString();

  Future<void> _prepareResult() async {
    final generation = ++_operationGeneration;
    setState(() {
      _checking = true;
      _recordFailed = false;
    });
    try {
      if (await widget.activityProgressService.isActivitySessionDeleted(
        _entryId,
      )) {
        if (!mounted || generation != _operationGeneration) return;
        _deleted = true;
        await _cleanDeletedResult();
        return;
      }
      if (widget.recordedSession != null) {
        _savedRecord = widget.recordedSession;
        setState(() => _checking = false);
        _recordResult(widget.result);
        return;
      }
      final snapshot = await widget.activityProgressService.loadSnapshot();
      if (!mounted || generation != _operationGeneration) return;
      final existing = snapshot.history
          .where((entry) => entry.id == _entryId)
          .firstOrNull;
      setState(() => _checking = false);
      if (existing != null) {
        _recordResult(
          widget.result.copyWith(receiveSticker: existing.rewardIds.isNotEmpty),
        );
      } else if (!_needsStickerChoice) {
        _recordResult(widget.result);
      }
    } catch (error) {
      if (!mounted || generation != _operationGeneration) return;
      setState(() {
        _checking = false;
        _recordFailed = true;
        _recordError = error;
      });
    }
  }

  Future<void> _cleanDeletedResult() async {
    try {
      final sessionId = widget.result.sessionId;
      if (sessionId != null) {
        await widget.activeSessionStore.clearPendingResult(sessionId);
      }
      if (mounted) {
        setState(() {
          _checking = false;
          _saving = false;
          _recordFailed = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _checking = false;
          _saving = false;
          _recordFailed = true;
          _recordError = error;
        });
      }
    }
  }

  void _recordResult(ActivitySessionResult result) {
    if (_saving) return;
    final generation = ++_operationGeneration;
    _receiveSticker =
        result.receiveSticker ??
        activityCompletionStatusCanReceiveSticker(result.completionStatus);
    _resultForRecording = result;
    setState(() {
      _recordFailed = false;
      _saving = true;
    });
    _recordedSession = _persistResult(result);
    _recordedSession!.then<void>(
      (_) {
        if (!mounted || generation != _operationGeneration) return;
        setState(() => _saving = false);
        _startResultMedia();
      },
      onError: (Object error, StackTrace stackTrace) async {
        if (!mounted || generation != _operationGeneration) return;
        if (error is DeletedActivitySessionException) {
          setState(() {
            _deleted = true;
            _saving = false;
            _checking = true;
          });
          await _cleanDeletedResult();
        } else {
          setState(() {
            _saving = false;
            _recordFailed = true;
            _recordError = error;
          });
        }
      },
    );
  }

  void _startResultMedia() {
    if (!mounted || _deleted) return;
    if (_receiveSticker != true) {
      setState(() => _introFinished = true);
      return;
    }
    if (_introController != null) return;
    final factory =
        widget.introControllerFactory ?? VideoPlayerController.asset;
    final controller = factory(_introVideoPath);
    _introController = controller;
    controller.addListener(_handleIntroChanged);
    unawaited(_initializeIntroVideo());
  }

  Future<RecordedActivitySession> _persistResult(
    ActivitySessionResult result,
  ) async {
    // A cleanup retry never writes progress again, but deletion always wins.
    if (await widget.activityProgressService.isActivitySessionDeleted(
      _entryId,
    )) {
      throw DeletedActivitySessionException(_entryId);
    }
    final sessionId = result.sessionId;
    if (_savedRecord == null) {
      if (sessionId != null) {
        final updated = await widget.activeSessionStore
            .updatePendingResultIfSessionMatches(sessionId, result);
        if (!updated) {
          final pending = await widget.activeSessionStore.loadPendingResult();
          if (pending != null && pending.session.sessionId != sessionId) {
            throw StateError('A newer activity is pending.');
          }
        }
      }
      _savedRecord = await widget.activityProgressService.recordActivityResult(
        result,
        vehicleId: widget.config.vehicleId,
      );
    }
    if (sessionId != null) {
      await widget.activeSessionStore.clearPendingResult(sessionId);
    }
    if (await widget.activityProgressService.isActivitySessionDeleted(
      _entryId,
    )) {
      throw DeletedActivitySessionException(_entryId);
    }
    return _savedRecord!;
  }

  void _chooseSticker(bool receiveSticker) {
    if (_recordedSession != null) return;
    _recordResult(widget.result.copyWith(receiveSticker: receiveSticker));
    setState(() {});
  }

  String get _introVideoPath =>
      resultVideoAssetPathForVehicle(vehicleId: widget.config.vehicleId);

  void _handleIntroChanged() {
    if (!mounted) return;
    final controller = _introController;
    if (controller == null) {
      return;
    }

    final value = controller.value;
    if (_introFinished ||
        !value.isInitialized ||
        value.duration == Duration.zero) {
      return;
    }

    if (value.isCompleted || value.position >= value.duration) {
      unawaited(_resultAudioService.stop());
      setState(() => _introFinished = true);
    }
  }

  Future<void> _initializeIntroVideo() async {
    final controller = _introController;
    if (controller == null) {
      return;
    }

    try {
      await controller.initialize();
      if (!mounted || !identical(controller, _introController)) return;
      await controller.setLooping(false);
      if (!mounted || !identical(controller, _introController)) return;
      await controller.play();
      if (!mounted || !identical(controller, _introController)) return;
      if (widget.config.soundEnabled && _isAppResumed) {
        unawaited(_resultAudioService.playCrowdCheering());
      }
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      if (!mounted || !identical(controller, _introController)) return;
      unawaited(_resultAudioService.stop());
      if (mounted) {
        setState(() {
          _introFallback = true;
          _introFinished = true;
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _isAppResumed = true;
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _isAppResumed = false;
        unawaited(_resultAudioService.stop());
        break;
    }
  }

  @override
  void didPushNext() {
    unawaited(_resultAudioService.stop());
  }

  @override
  void dispose() {
    _operationGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    final controller = _introController;
    if (controller != null) {
      controller.removeListener(_handleIntroChanged);
      controller.dispose();
    }
    unawaited(_disposeResultAudioService());
    if (!_handoffOrientation) {
      unawaited(widget.orientationService.lockPortrait());
    }
    super.dispose();
  }

  Future<void> _disposeResultAudioService() async {
    await _resultAudioService.stop();
    if (_ownsResultAudioService) {
      await _resultAudioService.dispose();
    }
  }

  Future<void> _restart(BuildContext context) async {
    try {
      await _recordedSession;
    } catch (_) {
      return;
    }
    if (!context.mounted) return;
    if (SharedAppScope.read(context) != null) {
      final app = SharedAppScope.read(context)!;
      final id = widget.result.sessionId;
      try {
        if (id != null) {
          await acknowledgeUnifiedResult(app, SessionKey(AppMode.daily, id));
        }
      } catch (_) {
        if (context.mounted) showSessionSaveFailure(context);
        return;
      }
      if (!context.mounted) return;
      await startUnifiedTimer(
        context,
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(widget.config),
        reuseCourseWithLatestProfile: true,
      );
      return;
    }
    _handoffOrientation = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TimerScreen(
          config: widget.config,
          activeSessionStore: widget.activeSessionStore,
          activityProgressService: widget.activityProgressService,
          onConfigChanged: widget.onConfigChanged,
          orientationService: widget.orientationService,
        ),
      ),
    );
  }

  void _goHome(BuildContext context) async {
    final shared = SharedAppScope.read(context);
    if (shared != null) {
      try {
        final id = widget.result.sessionId;
        if (id != null) {
          await shared.sessions.command(
            () => shared.database.daily.acknowledge(id, DateTime.now()),
          );
        }
        if (context.mounted) await returnToSessionHome(context, AppMode.daily);
      } catch (_) {
        if (context.mounted) showSessionSaveFailure(context);
      }
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showResultHelp(ActivityCompletionStatus status) {
    _showResultHelpSheet(context, status: status);
  }

  @override
  Widget build(BuildContext context) {
    if (_checking || _saving) {
      return const Scaffold(
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }
    if (_deleted || _recordFailed) {
      final texts = AppTexts.of(context);
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _deleted
                        ? texts.activityHistory.deletedActivityMessage
                        : activityProgressErrorMessage(
                            context,
                            _recordError,
                            saving: true,
                          ),
                    textAlign: TextAlign.center,
                  ),
                  if (_deleted && _recordFailed)
                    Text(
                      activityProgressErrorMessage(
                        context,
                        _recordError,
                        saving: true,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  if (_recordFailed)
                    FilledButton(
                      onPressed: () {
                        if (_deleted) {
                          setState(() => _checking = true);
                          unawaited(_cleanDeletedResult());
                        } else if (_resultForRecording != null) {
                          _recordResult(_resultForRecording!);
                        } else {
                          unawaited(_prepareResult());
                        }
                      },
                      child: Text(texts.common.retry),
                    ),
                  TextButton(
                    onPressed: () => _goHome(context),
                    child: Text(texts.activityHistory.goHomeLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final completionStatus = widget.result.completionStatus;
    final isPositive = isPositiveResult(completionStatus);
    final recordedSession = _recordedSession;
    final receiveSticker = _receiveSticker ?? false;
    final texts = AppTexts.of(context);
    final failureRiderAssetPath = failureRiderAssetPathForVehicle(
      vehicleId: widget.config.vehicleId,
    );

    if (recordedSession == null) {
      return _StickerChoiceScreen(
        title: texts.result.stickerChoiceTitleForStatus(completionStatus),
        message: texts.result.stickerChoiceMessageForStatus(completionStatus),
        getStickerLabel: texts.result.getStickerButton,
        skipStickerLabel: texts.result.skipStickerButton,
        onGetSticker: () => _chooseSticker(true),
        onSkipSticker: () => _chooseSticker(false),
      );
    }

    final introController = _introController;
    if (!_introFinished && introController != null) {
      return _ResultIntroScreen(
        controller: introController,
        fallbackImageAssetPath: _successImagePath,
        showFallback: _introFallback,
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          _ResultBackground(isPositive: isPositive),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompactLandscape =
                      constraints.maxWidth > constraints.maxHeight &&
                      constraints.maxHeight < 430;
                  final isPortraitSuccess =
                      receiveSticker &&
                      constraints.maxHeight >= constraints.maxWidth;
                  if (isCompactLandscape) {
                    return _CompactLandscapeResultLayout(
                      completionStatus: completionStatus,
                      recordedSession: recordedSession,
                      showReward: receiveSticker,
                      activityProgressService: widget.activityProgressService,
                      orientationService: widget.orientationService,
                      failureRiderAssetPath: failureRiderAssetPath,
                      vehicleId: widget.config.vehicleId,
                      onRestart: () => _restart(context),
                      onHome: () => _goHome(context),
                    );
                  }

                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Spacer(),
                            Card(
                              color: AppColors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.card,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xxl),
                                child: Column(
                                  children: [
                                    if (!isPositive) ...[
                                      _FailureRiderImage(
                                        assetPath: failureRiderAssetPath,
                                        maxSize: 240,
                                        fallbackIconSize: 96,
                                      ),
                                      const SizedBox(height: AppSpacing.lg),
                                    ] else if (!receiveSticker) ...[
                                      const _NeutralResultIcon(),
                                      const SizedBox(height: AppSpacing.lg),
                                    ],
                                    Text(
                                      texts.result.title(completionStatus),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                    if (receiveSticker) ...[
                                      SizedBox(
                                        height: isPortraitSuccess
                                            ? AppSpacing.lg
                                            : AppSpacing.xl,
                                      ),
                                      FutureBuilder<RecordedActivitySession>(
                                        future: recordedSession,
                                        builder: (context, snapshot) {
                                          final recordedSession = snapshot.data;

                                          return Column(
                                            children: [
                                              _RewardResultBox(
                                                rewards: recordedSession
                                                    ?.awardedRewards,
                                                isCondensed: isPortraitSuccess,
                                              ),
                                              if (recordedSession != null &&
                                                  (recordedSession
                                                          .updatedRewardGoals
                                                          .isNotEmpty ||
                                                      recordedSession
                                                          .earnedRewardGoals
                                                          .isNotEmpty)) ...[
                                                const SizedBox(
                                                  height: AppSpacing.md,
                                                ),
                                                _RewardGoalResultBox(
                                                  updatedGoals: recordedSession
                                                      .updatedRewardGoals,
                                                  earnedGoals: recordedSession
                                                      .earnedRewardGoals,
                                                  activityProgressService: widget
                                                      .activityProgressService,
                                                  orientationService:
                                                      widget.orientationService,
                                                ),
                                              ],
                                            ],
                                          );
                                        },
                                      ),
                                      SizedBox(
                                        height: isPortraitSuccess
                                            ? AppSpacing.lg
                                            : AppSpacing.xl,
                                      ),
                                    ] else
                                      const SizedBox(height: AppSpacing.lg),
                                    Text(
                                      texts.result.primaryMessage(
                                        completionStatus,
                                        vehicleId: widget.config.vehicleId,
                                      ),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(height: 1.4),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      texts.result.secondaryMessage(
                                        completionStatus,
                                      ),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _ResultGuardianTipCard(
                              completionStatus: completionStatus,
                              onPressed: () =>
                                  _showResultHelp(completionStatus),
                            ),
                            Spacer(flex: isPortraitSuccess ? 2 : 1),
                            FilledButton.icon(
                              onPressed: () => _restart(context),
                              icon: const Icon(Icons.two_wheeler_rounded),
                              label: Text(texts.common.restartRide),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            OutlinedButton.icon(
                              onPressed: () => _goHome(context),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: AppColors.white,
                                side: BorderSide.none,
                              ),
                              icon: const Icon(Icons.home_rounded),
                              label: Text(texts.common.home),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.md,
                  right: AppSpacing.lg,
                ),
                child: FutureBuilder<RecordedActivitySession>(
                  future: _recordedSession,
                  builder: (context, snapshot) {
                    final recordedSession = snapshot.data;
                    if (recordedSession == null) {
                      return const SizedBox.shrink();
                    }

                    final awardedRewards = recordedSession.awardedRewards;
                    final hasAward = awardedRewards.isNotEmpty;
                    bool isNewSticker = false;
                    if (hasAward) {
                      final reward = awardedRewards.first;
                      final item = recordedSession.inventory
                          .where((i) => i.rewardId == reward.id)
                          .firstOrNull;
                      isNewSticker = item != null && item.count == 1;
                    }

                    int displayCount =
                        recordedSession.collectedStickerTypeCount;
                    bool badgeJustUpdated = false;
                    if (hasAward && !_flyingAnimationFinished) {
                      if (isNewSticker) {
                        displayCount = displayCount - 1;
                      }
                    } else if (hasAward && _flyingAnimationFinished) {
                      badgeJustUpdated = true;
                    }

                    return ResultStickerAlbumButton(
                      buttonKey: _albumButtonKey,
                      collectedCount: displayCount,
                      totalCount: recordedSession.totalStickerTypeCount,
                      badgeJustUpdated: badgeJustUpdated,
                      onPressed: () {
                        showResultStickerAlbumSheet(
                          context,
                          inventory: recordedSession.inventory,
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          FutureBuilder<RecordedActivitySession>(
            future: _recordedSession,
            builder: (context, snapshot) {
              final recordedSession = snapshot.data;
              if (recordedSession == null || _flyingAnimationFinished) {
                return const SizedBox.shrink();
              }

              final awardedRewards = recordedSession.awardedRewards;
              if (awardedRewards.isEmpty) {
                return const SizedBox.shrink();
              }

              return FlyingStickerAnimation(
                reward: awardedRewards.first,
                targetKey: _albumButtonKey,
                onAnimationFinished: () {
                  if (!_flyingAnimationFinished &&
                      widget.config.soundEnabled &&
                      _isAppResumed) {
                    unawaited(_resultAudioService.playStickerCollect());
                  }
                  if (mounted) {
                    setState(() {
                      _flyingAnimationFinished = true;
                    });
                  }
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ResultGuardianTipCard extends StatelessWidget {
  const _ResultGuardianTipCard({
    required this.completionStatus,
    required this.onPressed,
  });

  final ActivityCompletionStatus completionStatus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).result;
    final textTheme = Theme.of(context).textTheme;
    final isPositive = isPositiveResult(completionStatus);
    final icon = isPositive ? Icons.favorite_rounded : Icons.spa_rounded;
    final key = ValueKey(
      isPositive
          ? 'completedResultGuardianTipCard'
          : 'incompleteResultGuardianTipCard',
    );

    return Semantics(
      button: true,
      label: texts.parentTipSemanticLabel(completionStatus),
      child: ExcludeSemantics(
        child: Material(
          key: key,
          color: AppColors.surfaceWarm.withValues(alpha: 0.92),
          borderRadius: AppRadius.compactCard,
          child: InkWell(
            onTap: onPressed,
            borderRadius: AppRadius.compactCard,
            child: Container(
              constraints: const BoxConstraints(minHeight: 88),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                borderRadius: AppRadius.compactCard,
                border: Border.all(color: AppColors.borderWarm),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: AppColors.primary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          texts.parentTipLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          texts.parentTipTitle(completionStatus),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          texts.parentTipSubtitle(completionStatus),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.brown500,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactLandscapeResultTipCard extends StatelessWidget {
  const _CompactLandscapeResultTipCard({
    required this.completionStatus,
    required this.onPressed,
  });

  final ActivityCompletionStatus completionStatus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).result;
    final isPositive = isPositiveResult(completionStatus);
    final key = ValueKey(
      isPositive
          ? 'completedResultGuardianTipButton'
          : 'incompleteResultGuardianTipButton',
    );

    return Semantics(
      button: true,
      label: texts.parentTipSemanticLabel(completionStatus),
      child: ExcludeSemantics(
        child: Tooltip(
          message: texts.parentTipSemanticLabel(completionStatus),
          child: Material(
            key: key,
            color: AppColors.surfaceWarm.withValues(alpha: 0.9),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.compactCard,
              side: const BorderSide(color: AppColors.borderWarm),
            ),
            child: InkWell(
              onTap: onPressed,
              borderRadius: AppRadius.compactCard,
              child: Container(
                constraints: const BoxConstraints(minHeight: 68),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.primarySoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isPositive ? Icons.favorite_rounded : Icons.spa_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            texts.parentTipLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            texts.parentTipTitle(completionStatus),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: AppColors.textStrong,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.brown500,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactLandscapeResultActions extends StatelessWidget {
  const _CompactLandscapeResultActions({
    required this.onRestart,
    required this.onHome,
  });

  final VoidCallback onRestart;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        const leftFlex = 5;
        const rightFlex = 6;
        const columnGap = AppSpacing.xxl;
        const buttonGap = AppSpacing.xxl;
        const maxButtonWidth = 340.0;
        final contentWidth = constraints.maxWidth - columnGap;
        final leftColumnWidth =
            contentWidth * leftFlex / (leftFlex + rightFlex);
        final rightColumnWidth =
            contentWidth * rightFlex / (leftFlex + rightFlex);
        final rewardWidth = [
          leftColumnWidth,
          _compactLandscapeRewardWidth,
        ].reduce((a, b) => a < b ? a : b);
        final messageWidth = [
          rightColumnWidth,
          _compactLandscapeMessageWidth,
        ].reduce((a, b) => a < b ? a : b);
        final leftInset = (leftColumnWidth - rewardWidth) / 2;
        final rightInset = (rightColumnWidth - messageWidth) / 2;
        final actionWidth =
            constraints.maxWidth - leftInset - rightInset - buttonGap;
        final buttonWidth = [
          maxButtonWidth,
          actionWidth > 0 ? actionWidth / 2 : 0.0,
        ].reduce((a, b) => a < b ? a : b);

        return Row(
          children: [
            SizedBox(width: leftInset),
            SizedBox(
              width: buttonWidth,
              height: 54,
              child: FilledButton.icon(
                onPressed: onRestart,
                icon: const Icon(Icons.two_wheeler_rounded),
                label: Text(texts.common.restartRide),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: buttonWidth,
              height: 54,
              child: OutlinedButton.icon(
                onPressed: onHome,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.white,
                  side: BorderSide.none,
                ),
                icon: const Icon(Icons.home_rounded),
                label: Text(texts.common.home),
              ),
            ),
            SizedBox(width: rightInset),
          ],
        );
      },
    );
  }
}

class _CompactLandscapeFailureRewardBox extends StatelessWidget {
  const _CompactLandscapeFailureRewardBox({required this.assetPath});

  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('compactLandscapeFailureRewardBox'),
      width: _compactLandscapeRewardWidth,
      child: Center(
        child: _FailureRiderImage(
          assetPath: assetPath,
          maxSize: 220,
          fallbackIconSize: 88,
        ),
      ),
    );
  }
}

class _CompactLandscapeNeutralResultBox extends StatelessWidget {
  const _CompactLandscapeNeutralResultBox();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      key: ValueKey('compactLandscapeNeutralRewardBox'),
      width: _compactLandscapeRewardWidth,
      child: Center(child: _NeutralResultIcon()),
    );
  }
}

class _CompactLandscapeRewardResult extends StatelessWidget {
  const _CompactLandscapeRewardResult({
    required this.recordedSession,
    required this.activityProgressService,
    required this.orientationService,
  });

  final RecordedActivitySession? recordedSession;
  final LocalActivityProgressService activityProgressService;
  final OrientationService orientationService;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('compactLandscapeRewardBox'),
      width: _compactLandscapeRewardWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final session = recordedSession;
          final hasGoals =
              session != null &&
              (session.updatedRewardGoals.isNotEmpty ||
                  session.earnedRewardGoals.isNotEmpty);
          final goalHeight = hasGoals
              ? (constraints.maxHeight * 0.28).clamp(0.0, 88.0)
              : 0.0;
          final rewardHeight =
              (constraints.maxHeight -
                      goalHeight -
                      (hasGoals ? AppSpacing.sm : 0.0))
                  .clamp(0.0, 244.0);

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RewardResultBox(
                rewards: session?.awardedRewards,
                isCompact: true,
                compactBadgeWidth: (constraints.maxWidth - AppSpacing.lg * 2)
                    .clamp(0.0, 220.0),
                compactBadgeHeight: (rewardHeight - AppSpacing.md * 2).clamp(
                  0.0,
                  220.0,
                ),
              ),
              if (hasGoals) ...[
                const SizedBox(height: AppSpacing.sm),
                Flexible(
                  child: SingleChildScrollView(
                    child: _RewardGoalResultBox(
                      updatedGoals: session.updatedRewardGoals,
                      earnedGoals: session.earnedRewardGoals,
                      activityProgressService: activityProgressService,
                      orientationService: orientationService,
                      isCompact: true,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _CompactLandscapeResultMessage extends StatelessWidget {
  const _CompactLandscapeResultMessage({
    required this.completionStatus,
    required this.vehicleId,
  });

  final ActivityCompletionStatus completionStatus;
  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  texts.result.title(completionStatus),
                  textAlign: TextAlign.left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppColors.textStrong,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  texts.result.primaryMessage(
                    completionStatus,
                    vehicleId: vehicleId,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(height: 1.3),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  texts.result.secondaryMessage(completionStatus),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _CompactLandscapeResultTipCard(
                  completionStatus: completionStatus,
                  onPressed: () =>
                      _showResultHelpSheet(context, status: completionStatus),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CompactLandscapeResultContent extends StatelessWidget {
  const _CompactLandscapeResultContent({
    required this.completionStatus,
    required this.recordedSession,
    required this.showReward,
    required this.activityProgressService,
    required this.orientationService,
    required this.failureRiderAssetPath,
    required this.vehicleId,
  });

  final ActivityCompletionStatus completionStatus;
  final Future<RecordedActivitySession> recordedSession;
  final bool showReward;
  final LocalActivityProgressService activityProgressService;
  final OrientationService orientationService;
  final String failureRiderAssetPath;
  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    final isPositive = isPositiveResult(completionStatus);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: showReward
              ? FutureBuilder<RecordedActivitySession>(
                  future: recordedSession,
                  builder: (context, snapshot) {
                    return Center(
                      child: _CompactLandscapeRewardResult(
                        recordedSession: snapshot.data,
                        activityProgressService: activityProgressService,
                        orientationService: orientationService,
                      ),
                    );
                  },
                )
              : !isPositive
              ? Center(
                  child: _CompactLandscapeFailureRewardBox(
                    assetPath: failureRiderAssetPath,
                  ),
                )
              : const Center(child: _CompactLandscapeNeutralResultBox()),
        ),
        const SizedBox(width: AppSpacing.xxl),
        Expanded(
          flex: 6,
          child: Center(
            child: ConstrainedBox(
              key: const ValueKey('compactLandscapeMessageBox'),
              constraints: const BoxConstraints(
                maxWidth: _compactLandscapeMessageWidth,
              ),
              child: _CompactLandscapeResultMessage(
                completionStatus: completionStatus,
                vehicleId: vehicleId,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultBackground extends StatelessWidget {
  const _ResultBackground({required this.isPositive});

  final bool isPositive;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isLandscape = constraints.maxWidth > constraints.maxHeight;
          final assetPath = isPositive
              ? (isLandscape
                    ? _successResultBackgroundLandscapePath
                    : _successResultBackgroundPortraitPath)
              : (isLandscape
                    ? _failedResultBackgroundLandscapePath
                    : _failedResultBackgroundPortraitPath);

          return Opacity(
            opacity: 0.60,
            child: Image.asset(
              assetPath,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const SizedBox.shrink();
              },
            ),
          );
        },
      ),
    );
  }
}

class _StickerChoiceScreen extends StatelessWidget {
  const _StickerChoiceScreen({
    required this.title,
    required this.message,
    required this.getStickerLabel,
    required this.skipStickerLabel,
    required this.onGetSticker,
    required this.onSkipSticker,
  });

  final String title;
  final String message;
  final String getStickerLabel;
  final String skipStickerLabel;
  final VoidCallback onGetSticker;
  final VoidCallback onSkipSticker;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Center(
            child: Card(
              color: AppColors.white.withValues(alpha: 0.92),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.primary,
                      size: 54,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FilledButton.icon(
                      key: const ValueKey('resultGetStickerButton'),
                      onPressed: onGetSticker,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: Text(getStickerLabel),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton(
                      key: const ValueKey('resultSkipStickerButton'),
                      onPressed: onSkipSticker,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.white,
                        side: BorderSide.none,
                      ),
                      child: Text(skipStickerLabel),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactLandscapeResultLayout extends StatelessWidget {
  const _CompactLandscapeResultLayout({
    required this.completionStatus,
    required this.recordedSession,
    required this.showReward,
    required this.activityProgressService,
    required this.orientationService,
    required this.failureRiderAssetPath,
    required this.vehicleId,
    required this.onRestart,
    required this.onHome,
  });

  final ActivityCompletionStatus completionStatus;
  final Future<RecordedActivitySession> recordedSession;
  final bool showReward;
  final LocalActivityProgressService activityProgressService;
  final OrientationService orientationService;
  final String failureRiderAssetPath;
  final String vehicleId;
  final VoidCallback onRestart;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Card(
        key: const ValueKey('compactLandscapeResultCard'),
        margin: EdgeInsets.zero,
        color: AppColors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            children: [
              Expanded(
                child: _CompactLandscapeResultContent(
                  completionStatus: completionStatus,
                  recordedSession: recordedSession,
                  showReward: showReward,
                  activityProgressService: activityProgressService,
                  orientationService: orientationService,
                  failureRiderAssetPath: failureRiderAssetPath,
                  vehicleId: vehicleId,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _CompactLandscapeResultActions(
                onRestart: onRestart,
                onHome: onHome,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FailureRiderImage extends StatelessWidget {
  const _FailureRiderImage({
    required this.assetPath,
    required this.maxSize,
    required this.fallbackIconSize,
  });

  final String assetPath;
  final double maxSize;
  final double fallbackIconSize;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxSize, maxHeight: maxSize),
      child: Image.asset(
        assetPath,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return Icon(
            Icons.sentiment_satisfied_alt_rounded,
            color: AppColors.primary,
            size: fallbackIconSize,
          );
        },
      ),
    );
  }
}

class _NeutralResultIcon extends StatelessWidget {
  const _NeutralResultIcon();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      child: SizedBox(
        width: 132,
        height: 132,
        child: Icon(Icons.timer_rounded, color: AppColors.primary, size: 72),
      ),
    );
  }
}

class _RewardGoalResultBox extends StatelessWidget {
  const _RewardGoalResultBox({
    required this.updatedGoals,
    required this.earnedGoals,
    required this.activityProgressService,
    required this.orientationService,
    this.isCompact = false,
  });

  final List<RewardGoal> updatedGoals;
  final List<RewardGoal> earnedGoals;
  final LocalActivityProgressService activityProgressService;
  final OrientationService orientationService;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final justEarned = earnedGoals.isNotEmpty;
    final goals = [...earnedGoals, ...updatedGoals];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: justEarned ? AppColors.surfaceYellow : AppColors.surfaceWarm,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Text(
              justEarned
                  ? texts.rewards.rewardGoalReadyMessage
                  : texts.rewards.rewardGoalProgressTitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: AppColors.textStrong,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final goal in goals) ...[
              _RewardGoalProgressRow(goal: goal),
              SizedBox(height: isCompact ? AppSpacing.xs : AppSpacing.sm),
            ],
            if (justEarned && !isCompact) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: () async {
                  await orientationService.lockPortrait();
                  if (!context.mounted) {
                    return;
                  }
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RewardGoalScreen(
                        activityProgressService: activityProgressService,
                      ),
                    ),
                  );
                  if (context.mounted) {
                    unawaited(orientationService.allowTimerOrientations());
                  }
                },
                icon: const Icon(Icons.card_giftcard_rounded),
                label: Text(texts.rewards.openRewardGoal),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RewardGoalProgressRow extends StatelessWidget {
  const _RewardGoalProgressRow({required this.goal});

  final RewardGoal goal;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.72),
        borderRadius: AppRadius.compactCard,
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                goal.rewardText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              texts.rewards.rewardGoalProgress(
                goal.filledCount,
                goal.requiredStickerCount,
              ),
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultIntroScreen extends StatelessWidget {
  const _ResultIntroScreen({
    required this.controller,
    required this.fallbackImageAssetPath,
    required this.showFallback,
  });

  final VideoPlayerController controller;
  final String fallbackImageAssetPath;
  final bool showFallback;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('resultIntroScreen'),
      backgroundColor: AppColors.surfaceSoft,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final fit = resultIntroMediaFitForSize(
            Size(constraints.maxWidth, constraints.maxHeight),
          );

          return SizedBox.expand(
            child: ColoredBox(
              color: AppColors.surfaceSoft,
              child: showFallback
                  ? Image.asset(
                      fallbackImageAssetPath,
                      fit: fit,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : !controller.value.isInitialized
                  ? const SizedBox.shrink()
                  : FittedBox(
                      fit: fit,
                      child: SizedBox(
                        width: controller.value.size.width,
                        height: controller.value.size.height,
                        child: VideoPlayer(controller),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _RewardResultBox extends StatelessWidget {
  const _RewardResultBox({
    required this.rewards,
    this.isCompact = false,
    this.isCondensed = false,
    this.compactBadgeHeight = 220,
    this.compactBadgeWidth = 220,
  });

  final List<RewardDefinition>? rewards;
  final bool isCompact;
  final bool isCondensed;
  final double compactBadgeHeight;
  final double compactBadgeWidth;

  @override
  Widget build(BuildContext context) {
    final rewards = this.rewards;
    final texts = AppTexts.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isCompact
            ? AppColors.surfaceYellow.withValues(alpha: 0.72)
            : AppColors.surfaceYellow,
        borderRadius: AppRadius.card,
        border: isCompact ? Border.all(color: AppColors.borderWarm) : null,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact
              ? AppSpacing.lg
              : isCondensed
              ? AppSpacing.lg
              : AppSpacing.xl,
          vertical: isCompact
              ? AppSpacing.md
              : isCondensed
              ? AppSpacing.md
              : AppSpacing.lg,
        ),
        child: rewards == null
            ? Text(
                texts.result.rewardLoading,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              )
            : rewards.isEmpty
            ? Text(
                texts.result.recordSaved,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              )
            : Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                spacing: isCompact
                    ? AppSpacing.md
                    : isCondensed
                    ? AppSpacing.md
                    : AppSpacing.lg,
                runSpacing: isCompact
                    ? AppSpacing.sm
                    : isCondensed
                    ? AppSpacing.md
                    : AppSpacing.lg,
                children: [
                  for (final reward in rewards)
                    _RewardBadge(
                      reward: reward,
                      isCompact: isCompact,
                      isCondensed: isCondensed,
                      compactHeight: compactBadgeHeight,
                      compactWidth: compactBadgeWidth,
                    ),
                ],
              ),
      ),
    );
  }
}

class _RewardBadge extends StatelessWidget {
  const _RewardBadge({
    required this.reward,
    this.isCompact = false,
    this.isCondensed = false,
    this.compactHeight = 220,
    this.compactWidth = 220,
  });

  final RewardDefinition reward;
  final bool isCompact;
  final bool isCondensed;
  final double compactHeight;
  final double compactWidth;

  @override
  Widget build(BuildContext context) {
    final rewardName = reward.labelForLanguage(
      Localizations.localeOf(context).languageCode,
    );

    if (isCompact) {
      final nameStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w900,
        color: AppColors.textPrimary,
      );
      final namePainter = TextPainter(
        text: TextSpan(text: rewardName, style: nameStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: compactWidth);
      final nameHeight = namePainter.height;
      namePainter.dispose();
      final stickerSize = (compactHeight - nameHeight - AppSpacing.sm).clamp(
        0.0,
        compactWidth.clamp(0.0, 160.0),
      );

      return SizedBox(
        width: compactWidth,
        height: compactHeight,
        child: Stack(
          children: [
            const _RewardConfettiDot(
              alignment: Alignment(-0.74, -0.42),
              size: 8,
              color: AppColors.primarySoft,
            ),
            const _RewardConfettiDot(
              alignment: Alignment(0.74, -0.58),
              size: 10,
              color: AppColors.accentBlueSoft,
            ),
            const _RewardConfettiDot(
              alignment: Alignment(-0.56, 0.30),
              size: 7,
              color: AppColors.surfacePink,
            ),
            const _RewardConfettiSparkle(
              alignment: Alignment(0.60, 0.22),
              color: AppColors.orange,
            ),
            Positioned(
              left: 0,
              top: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.white.withValues(alpha: 0.86),
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: AppColors.borderWarm),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Text(
                    '+1',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ResultRewardImage(
                    reward: reward,
                    semanticLabel: rewardName,
                    size: stickerSize,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    rewardName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: isCondensed ? 164 : 180,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              const _RewardConfettiDot(
                alignment: Alignment(-0.84, -0.62),
                size: 6,
                color: AppColors.primarySoft,
              ),
              const _RewardConfettiDot(
                alignment: Alignment(0.84, -0.68),
                size: 8,
                color: AppColors.accentBlueSoft,
              ),
              const _RewardConfettiDot(
                alignment: Alignment(-0.76, 0.60),
                size: 5,
                color: AppColors.surfacePink,
              ),
              const _RewardConfettiSparkle(
                alignment: Alignment(0.80, 0.52),
                color: AppColors.orange,
              ),
              _ResultRewardImage(
                reward: reward,
                semanticLabel: rewardName,
                size: isCondensed ? 132 : 148,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            rewardName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultRewardImage extends StatelessWidget {
  const _ResultRewardImage({
    required this.reward,
    required this.semanticLabel,
    required this.size,
  });

  final RewardDefinition reward;
  final String semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      key: ValueKey('resultRewardImage_${reward.id}'),
      dimension: size,
      child: Center(
        child: Image.asset(
          reward.imageAssetPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) =>
              Text(reward.emoji, style: TextStyle(fontSize: size * 0.56)),
        ),
      ),
    );
  }
}

class _RewardConfettiDot extends StatelessWidget {
  const _RewardConfettiDot({
    required this.alignment,
    required this.size,
    required this.color,
  });

  final Alignment alignment;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: -40,
      right: -40,
      top: -40,
      bottom: -40,
      child: Align(
        alignment: alignment,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.68),
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(dimension: size),
        ),
      ),
    );
  }
}

class _RewardConfettiSparkle extends StatelessWidget {
  const _RewardConfettiSparkle({required this.alignment, required this.color});

  final Alignment alignment;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: -40,
      right: -40,
      top: -40,
      bottom: -40,
      child: Align(
        alignment: alignment,
        child: Icon(
          Icons.auto_awesome_rounded,
          color: color.withValues(alpha: 0.32),
          size: 24,
        ),
      ),
    );
  }
}
