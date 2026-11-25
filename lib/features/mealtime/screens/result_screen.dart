import '../../../shared/storage/storage_models.dart';
import '../models/active_meal_timer_session.dart';
import '../../../shared/profile/shared_app_scope.dart';
import '../../../shared/session/session_navigation.dart';
import '../../../app_mode.dart';
import '../services/active_meal_timer_session_store.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../catalogs/vehicle_catalog.dart';
import '../l10n/app_texts.dart';
import '../l10n/text_sets.dart';
import '../models/meal_progress_snapshot.dart';
import '../models/meal_session_result.dart';
import '../models/meal_timer_config.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';
import '../services/local_meal_progress_service.dart';
import '../services/orientation_service.dart';
import '../services/result_audio_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/app/app_help_sheet.dart';
import '../widgets/flying_sticker_animation.dart';
import '../widgets/result_sticker_album_button.dart';
import '../widgets/result_sticker_album_sheet.dart';
import '../widgets/reward_sticker_image.dart';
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
const _compactLandscapeRewardWidth = 228.0;
const _compactLandscapeMessageWidth = 420.0;
const _portraitAlbumButtonClearance = 48.0;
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

List<AppHelpSection> _resultHelpSections(
  ResultTextSet texts,
  bool mealCompleted,
) {
  return [
    AppHelpSection(
      title: texts.resultHelpMeaningTitle(mealCompleted),
      bulletItems: texts.resultHelpMeaningItems(mealCompleted),
    ),
    AppHelpSection(
      title: texts.resultHelpSayTitle(mealCompleted),
      bulletItems: texts.resultHelpSayItems(mealCompleted),
    ),
    AppHelpSection(
      title: texts.resultHelpAvoidTitle(mealCompleted),
      bulletItems: texts.resultHelpAvoidItems(mealCompleted),
    ),
    AppHelpSection(
      title: texts.resultHelpNextCourseTitle(mealCompleted),
      bulletItems: texts.resultHelpNextCourseItems(mealCompleted),
    ),
  ];
}

Future<void> _showResultHelpSheet(
  BuildContext context, {
  required bool mealCompleted,
}) {
  final texts = AppTexts.of(context).result;
  return showAppHelpSheet(
    context: context,
    title: texts.helpTitle(mealCompleted),
    sections: _resultHelpSections(texts, mealCompleted),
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
    required this.mealProgressService,
    required this.onConfigChanged,
    this.recordedSession,
    this.activeSessionStore,
    this.introControllerFactory,
    this.resultAudioService,
    this.orientationService = const SystemOrientationService(),
  });

  final ActiveMealTimerSessionStore? activeSessionStore;
  final RecordedMealSession? recordedSession;
  final MealSessionResult result;
  final MealTimerConfig config;
  final LocalMealProgressService mealProgressService;
  final ValueChanged<MealTimerConfig> onConfigChanged;
  final ResultIntroControllerFactory? introControllerFactory;
  final ResultAudioService? resultAudioService;
  final OrientationService orientationService;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen>
    with WidgetsBindingObserver {
  static const _successImagePath = 'assets/images/result_success.webp';

  VideoPlayerController? _introController;
  late final ResultAudioService _resultAudioService;
  late final bool _ownsResultAudioService;
  late final Future<RecordedMealSession> _recordedSession;
  bool _recording = false;
  Object? _recordError;
  bool _introFinished = false;
  bool _introFallback = false;
  late bool _appResumed;
  bool _routeVisible = false;
  bool _introReady = false;
  bool _introPlaying = false;
  bool _playedCheering = false;
  Future<void> _videoCommands = Future.value();
  Future<void> _audioCommands = Future.value();

  bool _handoffOrientation = false;
  bool _flyingAnimationFinished = false;
  final GlobalKey _albumButtonKey = GlobalKey();

  bool get _canPresent => _appResumed && _routeVisible;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _resultAudioService =
        widget.resultAudioService ?? AudioplayersResultAudioService();
    _ownsResultAudioService = widget.resultAudioService == null;
    unawaited(widget.orientationService.allowMealFlowOrientations());
    _recordedSession = widget.recordedSession != null
        ? Future.value(widget.recordedSession)
        : widget.mealProgressService.recordMealResult(
            widget.result,
            vehicleId: _resolvedVehicleId,
          );
    if (widget.recordedSession == null) {
      _recording = true;
      _recordedSession.then<void>(
        (_) {
          if (!mounted) return;
          setState(() => _recording = false);
          _startIntro();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted) return;
          setState(() {
            _recording = false;
            _recordError = error;
          });
        },
      );
    } else {
      _startIntro();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    if (_routeVisible == visible) return;
    _routeVisible = visible;
    _syncPresentation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    _syncPresentation();
  }

  void _startIntro() {
    if (!widget.result.mealCompleted) {
      _introFinished = true;
      return;
    }

    final introController =
        widget.introControllerFactory?.call(_introVideoPath) ??
        VideoPlayerController.asset(
          _introVideoPath,
          // Playback is controlled here using both app and route visibility.
          videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
        );
    _introController = introController;
    introController.addListener(_handleIntroChanged);
    unawaited(_initializeIntroVideo(introController));
  }

  String get _resolvedVehicleId =>
      VehicleCatalog.findById(widget.config.vehicleId).id;

  String get _introVideoPath =>
      resultVideoAssetPathForVehicle(vehicleId: _resolvedVehicleId);

  void _handleIntroChanged() {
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

    if (value.position >= value.duration) {
      _queueAudio(_resultAudioService.stop);
      setState(() => _introFinished = true);
    }
  }

  Future<void> _initializeIntroVideo(VideoPlayerController controller) async {
    try {
      await controller.initialize();
      if (!mounted || _introController != controller) return;
      await controller.setLooping(false);
      if (!mounted || _introController != controller) return;
      setState(() => _introReady = true);
      _syncPresentation();
    } catch (_) {
      if (mounted && _introController == controller) _showIntroFallback();
    }
  }

  void _queueAudio(Future<void> Function() command) {
    _audioCommands = _audioCommands
        .then((_) => command())
        .catchError((Object _) {});
  }

  void _syncPresentation() {
    if (!_canPresent) _queueAudio(_resultAudioService.stop);
    _videoCommands = _videoCommands
        .then((_) async {
          final controller = _introController;
          if (!mounted ||
              controller == null ||
              !_introReady ||
              _introFinished) {
            return;
          }
          if (!_canPresent) {
            if (_introPlaying) {
              _introPlaying = false;
              await controller.pause();
            }
            return;
          }
          if (_introPlaying) return;
          _introPlaying = true;
          await controller.play();
          if (!mounted || _introController != controller) return;
          _queueAudio(() async {
            if (!mounted ||
                !_canPresent ||
                _introFinished ||
                _playedCheering ||
                !widget.config.soundEnabled) {
              return;
            }
            _playedCheering = true;
            await _resultAudioService.playCrowdCheering();
          });
        })
        .catchError((Object _) {
          if (mounted) _showIntroFallback();
        });
  }

  void _showIntroFallback() {
    _queueAudio(_resultAudioService.stop);
    setState(() {
      _introFallback = true;
      _introFinished = true;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _introController;
    _introController = null;
    if (controller != null) {
      controller.removeListener(_handleIntroChanged);
      unawaited(controller.dispose().catchError((Object _) {}));
    }
    _queueAudio(
      _ownsResultAudioService
          ? _resultAudioService.dispose
          : _resultAudioService.stop,
    );
    if (!_handoffOrientation) {
      unawaited(widget.orientationService.lockPortrait());
    }
    super.dispose();
  }

  void _restart(BuildContext context) async {
    if (SharedAppScope.read(context) != null) {
      final app = SharedAppScope.read(context)!;
      final id = widget.result.sessionId;
      try {
        if (id != null) {
          await acknowledgeUnifiedResult(app, SessionKey(AppMode.mealtime, id));
        }
      } catch (_) {
        if (context.mounted) showSessionSaveFailure(context);
        return;
      }
      if (!context.mounted) return;
      unawaited(
        startUnifiedTimer(
          context,
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(widget.config),
          reuseCourseWithLatestProfile: true,
        ),
      );
      return;
    }
    _handoffOrientation = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TimerScreen(
          activeSessionStore: widget.activeSessionStore,
          config: widget.config,
          mealProgressService: widget.mealProgressService,
          onConfigChanged: widget.onConfigChanged,
          orientationService: widget.orientationService,
        ),
      ),
    );
  }

  Future<void> _goHome(BuildContext context) async {
    final id = widget.result.sessionId;
    if (id != null) {
      try {
        await widget.mealProgressService.acknowledgeResult(id);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppTexts.of(context).common.completionSaveError),
            ),
          );
        }
        return;
      }
    }
    if (!context.mounted) return;
    if (SharedAppScope.read(context) != null) {
      await returnToSessionHome(context, AppMode.mealtime);
      return;
    }
    Navigator.of(context).popUntil(
      (route) => route.settings.name == '/mode/mealtime/home' || route.isFirst,
    );
  }

  void _showResultHelp(bool mealCompleted) {
    _showResultHelpSheet(context, mealCompleted: mealCompleted);
  }

  @override
  Widget build(BuildContext context) {
    final mealCompleted = widget.result.mealCompleted;
    final texts = AppTexts.of(context);
    if (_recording) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_recordError != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _recordError is DeletedMealSessionException
                        ? texts.mealHistory.deletedMealMessage
                        : _recordError is MealProgressDataException
                        ? texts.mealHistory.deleteRecordDataError
                        : texts.common.completionSaveError,
                  ),
                  TextButton(
                    onPressed: () => _goHome(context),
                    child: Text(texts.common.home),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final vehicleId = _resolvedVehicleId;
    final failureRiderAssetPath = failureRiderAssetPathForVehicle(
      vehicleId: vehicleId,
    );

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
          _ResultBackground(mealCompleted: mealCompleted),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompactLandscape =
                      constraints.maxWidth > constraints.maxHeight &&
                      constraints.maxHeight < 430;
                  final isPortraitSuccess =
                      mealCompleted &&
                      constraints.maxHeight >= constraints.maxWidth;
                  if (isCompactLandscape) {
                    return _CompactLandscapeResultLayout(
                      mealCompleted: mealCompleted,
                      recordedSession: _recordedSession,
                      mealProgressService: widget.mealProgressService,
                      orientationService: widget.orientationService,
                      failureRiderAssetPath: failureRiderAssetPath,
                      vehicleId: vehicleId,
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
                            if (isPortraitSuccess)
                              const SizedBox(
                                height: _portraitAlbumButtonClearance,
                              ),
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
                                    if (!mealCompleted) ...[
                                      _FailureRiderImage(
                                        assetPath: failureRiderAssetPath,
                                        maxSize: 240,
                                        fallbackIconSize: 96,
                                      ),
                                      const SizedBox(height: AppSpacing.lg),
                                    ],
                                    Text(
                                      texts.result.title(mealCompleted),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                    if (mealCompleted) ...[
                                      SizedBox(
                                        height: isPortraitSuccess
                                            ? AppSpacing.lg
                                            : AppSpacing.xl,
                                      ),
                                      FutureBuilder<RecordedMealSession>(
                                        future: _recordedSession,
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
                                                  mealProgressService: widget
                                                      .mealProgressService,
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
                                        mealCompleted,
                                        vehicleId: vehicleId,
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
                                        mealCompleted,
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
                              mealCompleted: mealCompleted,
                              onPressed: () => _showResultHelp(mealCompleted),
                            ),
                            Spacer(flex: isPortraitSuccess ? 2 : 1),
                            const SizedBox(height: AppSpacing.lg),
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
                child: FutureBuilder<RecordedMealSession>(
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
          FutureBuilder<RecordedMealSession>(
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
                  if (mounted && _canPresent && widget.config.soundEnabled) {
                    _queueAudio(() async {
                      if (mounted && _canPresent) {
                        await _resultAudioService.playStickerCollect();
                      }
                    });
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
    required this.mealCompleted,
    required this.onPressed,
  });

  final bool mealCompleted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).result;
    final textTheme = Theme.of(context).textTheme;
    final icon = mealCompleted ? Icons.favorite_rounded : Icons.spa_rounded;
    final key = ValueKey(
      mealCompleted
          ? 'completedResultGuardianTipCard'
          : 'incompleteResultGuardianTipCard',
    );

    return Semantics(
      button: true,
      label: texts.parentTipSemanticLabel(mealCompleted),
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
                          texts.parentTipTitle(mealCompleted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          texts.parentTipSubtitle(mealCompleted),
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
    required this.mealCompleted,
    required this.onPressed,
  });

  final bool mealCompleted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).result;
    final key = ValueKey(
      mealCompleted
          ? 'completedResultGuardianTipButton'
          : 'incompleteResultGuardianTipButton',
    );

    return Semantics(
      button: true,
      label: texts.parentTipSemanticLabel(mealCompleted),
      child: ExcludeSemantics(
        child: Tooltip(
          message: texts.parentTipSemanticLabel(mealCompleted),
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
                        mealCompleted
                            ? Icons.favorite_rounded
                            : Icons.spa_rounded,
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
                            texts.parentTipTitle(mealCompleted),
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

class _CompactLandscapeRewardResult extends StatelessWidget {
  const _CompactLandscapeRewardResult({
    required this.recordedSession,
    required this.mealProgressService,
    required this.orientationService,
  });

  final RecordedMealSession? recordedSession;
  final LocalMealProgressService mealProgressService;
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
                  .clamp(0.0, 220.0);

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RewardResultBox(
                rewards: session?.awardedRewards,
                isCompact: true,
                compactBadgeWidth: (constraints.maxWidth - AppSpacing.lg * 2)
                    .clamp(0.0, 196.0),
                compactBadgeHeight: (rewardHeight - AppSpacing.md * 2).clamp(
                  0.0,
                  196.0,
                ),
              ),
              if (hasGoals) ...[
                const SizedBox(height: AppSpacing.sm),
                Flexible(
                  child: SingleChildScrollView(
                    child: _RewardGoalResultBox(
                      updatedGoals: session.updatedRewardGoals,
                      earnedGoals: session.earnedRewardGoals,
                      mealProgressService: mealProgressService,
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
    required this.mealCompleted,
    required this.vehicleId,
  });

  final bool mealCompleted;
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
                  texts.result.title(mealCompleted),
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
                    mealCompleted,
                    vehicleId: vehicleId,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(height: 1.3),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  texts.result.secondaryMessage(mealCompleted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _CompactLandscapeResultTipCard(
                  mealCompleted: mealCompleted,
                  onPressed: () => _showResultHelpSheet(
                    context,
                    mealCompleted: mealCompleted,
                  ),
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
    required this.mealCompleted,
    required this.recordedSession,
    required this.mealProgressService,
    required this.orientationService,
    required this.failureRiderAssetPath,
    required this.vehicleId,
  });

  final bool mealCompleted;
  final Future<RecordedMealSession> recordedSession;
  final LocalMealProgressService mealProgressService;
  final OrientationService orientationService;
  final String failureRiderAssetPath;
  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: mealCompleted
              ? FutureBuilder<RecordedMealSession>(
                  future: recordedSession,
                  builder: (context, snapshot) {
                    return Center(
                      child: _CompactLandscapeRewardResult(
                        recordedSession: snapshot.data,
                        mealProgressService: mealProgressService,
                        orientationService: orientationService,
                      ),
                    );
                  },
                )
              : Center(
                  child: _CompactLandscapeFailureRewardBox(
                    assetPath: failureRiderAssetPath,
                  ),
                ),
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
                mealCompleted: mealCompleted,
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
  const _ResultBackground({required this.mealCompleted});

  final bool mealCompleted;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isLandscape = constraints.maxWidth > constraints.maxHeight;
          final assetPath = mealCompleted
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

class _CompactLandscapeResultLayout extends StatelessWidget {
  const _CompactLandscapeResultLayout({
    required this.mealCompleted,
    required this.recordedSession,
    required this.mealProgressService,
    required this.orientationService,
    required this.failureRiderAssetPath,
    required this.vehicleId,
    required this.onRestart,
    required this.onHome,
  });

  final bool mealCompleted;
  final Future<RecordedMealSession> recordedSession;
  final LocalMealProgressService mealProgressService;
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
                  mealCompleted: mealCompleted,
                  recordedSession: recordedSession,
                  mealProgressService: mealProgressService,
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

class _RewardGoalResultBox extends StatelessWidget {
  const _RewardGoalResultBox({
    required this.updatedGoals,
    required this.earnedGoals,
    required this.mealProgressService,
    required this.orientationService,
    this.isCompact = false,
  });

  final List<RewardGoal> updatedGoals;
  final List<RewardGoal> earnedGoals;
  final LocalMealProgressService mealProgressService;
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
                        mealProgressService: mealProgressService,
                      ),
                    ),
                  );
                  if (context.mounted) {
                    unawaited(orientationService.allowMealFlowOrientations());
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
    this.compactBadgeHeight = 196,
    this.compactBadgeWidth = 196,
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
    this.compactHeight = 196,
    this.compactWidth = 196,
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
        compactWidth.clamp(0.0, 132.0),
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
                  RewardStickerImage(
                    reward: reward,
                    semanticLabel: rewardName,
                    size: stickerSize,
                    framed: false,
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

    final stickerSize = isCondensed ? 132.0 : 144.0;
    return SizedBox(
      width: isCondensed ? 156 : 168,
      child: Stack(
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
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RewardStickerImage(
                  reward: reward,
                  semanticLabel: rewardName,
                  size: stickerSize,
                  framed: false,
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
          ),
        ],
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
