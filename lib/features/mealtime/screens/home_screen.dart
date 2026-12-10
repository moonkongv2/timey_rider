import '../../../shared/session/session_navigation.dart';
import '../../../shared/session/mode_session_card.dart';
import '../../../shared/session/session_texts.dart';
import '../../../shared/profile/shared_app_scope.dart';
import '../../../shared/storage/storage_models.dart';
import '../../../app_mode.dart';
import '../../../shared/widgets/mode_home_header.dart';
import '../mealtime_access.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../catalogs/meal_ingredient_catalog.dart';
import '../catalogs/meal_course_catalog.dart';
import '../../../catalogs/vehicle_catalog.dart';
import '../catalogs/vehicle_unlock_catalog.dart';
import '../config/app_feature_flags.dart';
import '../config/meal_timer_policy.dart';
import '../l10n/app_texts.dart';
import '../models/active_meal_timer_session.dart';
import '../models/meal_progress_snapshot.dart';
import '../models/meal_timer_config.dart';
import '../../../models/purchase_entitlement.dart';
import '../models/vehicle_avatar_presentation.dart';
import '../../../navigation/app_route_observer.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';
import '../../../models/vehicle.dart';
import '../services/active_meal_timer_session_store.dart';
import '../services/local_meal_progress_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_shadows.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/duration_format.dart';
import '../utils/text_layout.dart';
import '../utils/vehicle_entitlement_config.dart';
import '../../../widgets/app/app_bouncy_button.dart';
import '../../../widgets/app/app_metric_tile.dart';
import '../widgets/avatar/avatar_composite_preview.dart';
import '../widgets/meal_ingredient_picker_sheet.dart';
import '../widgets/reward_sticker_image.dart';
import '../widgets/vehicle_selection_card.dart';
import 'avatar_setup_screen.dart';
import 'meal_history_screen.dart';
import 'reward_goal_screen.dart';
import 'settings_screen.dart';
import 'sticker_collection_screen.dart';
import 'timer_screen.dart';

const _homeLogoAssetPath = 'assets/images/yamyam_logo_eng.webp';
const _settingsIconAssetPath = 'assets/images/icon_setting_rgba.webp';

const _unscopedPurchaseEntitlement = PurchaseEntitlement(
  vehiclePackUnlocked: false,
);

MealTimerConfig _normalizeMealTimerConfig(MealTimerConfig config) {
  final duration = MealTimerPolicy.normalizeDuration(config.duration);
  if (duration == config.duration) {
    return config;
  }

  return config.copyWith(duration: duration);
}

double _normalizedMealMinutes(Duration duration) {
  return MealTimerPolicy.normalizeMinutes(duration.inMinutes).toDouble();
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.config,
    required this.mealProgressService,
    required this.onConfigChanged,
    this.activeSessionStore,
    this.onSwitchMode,
    this.pendingResultBanner,
    this.motivationMediaAvailable = AppFeatureFlags.motivationMediaAvailable,
    this.avatarImageBuilder,
    this.now,
  });

  final VoidCallback? onSwitchMode;
  final Widget? pendingResultBanner;
  final MealTimerConfig config;
  final LocalMealProgressService mealProgressService;
  final ValueChanged<MealTimerConfig> onConfigChanged;
  final ActiveMealTimerSessionStore? activeSessionStore;
  final bool motivationMediaAvailable;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  late MealTimerConfig _config = _normalizeMealTimerConfig(widget.config);
  late double _customMinutes = _normalizedMealMinutes(_config.duration);
  late Future<ActiveMealTimerSession?> _activeSessionFuture;
  late Future<MealProgressSnapshot> _progressSnapshotFuture;
  bool _isRouteVisible = true;
  bool _isOpeningTimer = false;
  final Map<String, bool> _customAvatarFileExistsByPath = {};
  String? _selectedVehicleCustomAvatarPath;
  bool _selectedVehicleCustomAvatarExists = false;
  int _customAvatarFileCheckRequestId = 0;

  ActiveMealTimerSessionStore get _activeSessionStore =>
      widget.activeSessionStore ?? widget.mealProgressService.activeSessions;

  @override
  void initState() {
    super.initState();
    _activeSessionFuture = _loadActiveSession();
    _progressSnapshotFuture = _loadProgressAfterActiveSession();
    _syncSelectedVehicleCustomAvatarExists(notify: false);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _config = _normalizeMealTimerConfig(widget.config);
    }
    if (oldWidget.config.duration != _config.duration) {
      _customMinutes = _normalizedMealMinutes(_config.duration);
    }
    if (oldWidget.activeSessionStore != widget.activeSessionStore ||
        oldWidget.mealProgressService != widget.mealProgressService) {
      _refreshHomeData();
    }
    if (oldWidget.config != widget.config) {
      _syncSelectedVehicleCustomAvatarExists();
    }
  }

  void _refreshHomeData({bool? isRouteVisible}) {
    setState(() {
      if (isRouteVisible != null) {
        _isRouteVisible = isRouteVisible;
      }
      _activeSessionFuture = _loadActiveSession();
      _progressSnapshotFuture = _loadProgressAfterActiveSession();
    });
  }

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  PurchaseEntitlement get _listenedPurchaseEntitlement {
    return MealtimeAccess.maybeOf(context)?.entitlement ??
        _unscopedPurchaseEntitlement;
  }

  PurchaseEntitlement get _readPurchaseEntitlement {
    return MealtimeAccess.read(context)?.entitlement ??
        _unscopedPurchaseEntitlement;
  }

  MealTimerConfig _configWithEffectiveVehicle(MealTimerConfig config) {
    return configWithEffectiveVehicle(
      config,
      entitlement: _readPurchaseEntitlement,
    );
  }

  ActiveMealTimerSession _sessionWithEffectiveVehicle(
    ActiveMealTimerSession session,
  ) {
    return session;
  }

  Future<MealProgressSnapshot> _loadProgressAfterActiveSession() async {
    await _activeSessionFuture;
    return widget.mealProgressService.loadSnapshot();
  }

  Future<ActiveMealTimerSession?> _loadActiveSession() async {
    if (SharedAppScope.read(context) != null) return null;
    final session = await _activeSessionStore.load();
    if (session?.pendingCompletion != null) {
      try {
        await widget.mealProgressService.recordMealResult(
          session!.pendingCompletion!,
          vehicleId: session.config.vehicleId,
        );
      } on DeletedMealSessionException {
        // A late completion must not recreate a deleted meal.
      }
      await _activeSessionStore.clear();
      return null;
    }
    return session;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPushNext() {
    if (_isRouteVisible) {
      setState(() => _isRouteVisible = false);
    }
  }

  @override
  void didPopNext() {
    _refreshHomeData(isRouteVisible: true);
  }

  Future<void> _updateConfig(MealTimerConfig config) async {
    final shared = SharedAppScope.read(context);
    if (shared != null) {
      try {
        await shared.saveModeConfig(
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(config),
          baseline: ActiveMealTimerSession.encodeConfig(_config),
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppTexts.of(context).common.completionSaveError),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
    }
    final normalizedConfig = _normalizeMealTimerConfig(config);
    setState(() {
      if (_config.duration != normalizedConfig.duration) {
        _customMinutes = _normalizedMealMinutes(normalizedConfig.duration);
      }
      _config = normalizedConfig;
    });
    _syncSelectedVehicleCustomAvatarExists();
    if (shared == null) widget.onConfigChanged(normalizedConfig);
  }

  String? _selectedVehicleCustomAvatarPathForConfig(MealTimerConfig config) {
    final effectiveConfig = _configWithEffectiveVehicle(config);
    final avatar = effectiveConfig.avatarPresentationForVehicle(
      effectiveConfig.vehicleId,
    );
    if (!avatar.isCustom) {
      return null;
    }

    final path = avatar.imagePath?.trim();
    return path == null || path.isEmpty ? null : path;
  }

  void _syncSelectedVehicleCustomAvatarExists({bool notify = true}) {
    final path = _selectedVehicleCustomAvatarPathForConfig(_config);
    if (_selectedVehicleCustomAvatarPath == path) {
      return;
    }

    _selectedVehicleCustomAvatarPath = path;
    _customAvatarFileCheckRequestId += 1;
    final requestId = _customAvatarFileCheckRequestId;
    final cachedExists = path == null
        ? false
        : _customAvatarFileExistsByPath[path] ?? false;
    if (_selectedVehicleCustomAvatarExists != cachedExists) {
      if (notify && mounted) {
        setState(() {
          _selectedVehicleCustomAvatarExists = cachedExists;
        });
      } else {
        _selectedVehicleCustomAvatarExists = cachedExists;
      }
    }

    if (path == null || _customAvatarFileExistsByPath.containsKey(path)) {
      return;
    }

    unawaited(_resolveSelectedVehicleCustomAvatarExists(path, requestId));
  }

  Future<void> _resolveSelectedVehicleCustomAvatarExists(
    String path,
    int requestId,
  ) async {
    bool exists;
    try {
      exists = await File(path).exists();
    } catch (_) {
      exists = false;
    }

    if (!mounted ||
        requestId != _customAvatarFileCheckRequestId ||
        _selectedVehicleCustomAvatarPath != path) {
      return;
    }

    _customAvatarFileExistsByPath[path] = exists;
    if (_selectedVehicleCustomAvatarExists == exists) {
      return;
    }

    setState(() {
      _selectedVehicleCustomAvatarExists = exists;
    });
  }

  void _updateTimerRuntimeConfig(MealTimerConfig config) {
    _updateConfig(
      _config.copyWith(
        motivationVideoEnabled: config.motivationVideoEnabled,
        motivationVideoUseCustomInterval:
            config.motivationVideoUseCustomInterval,
        motivationVideoInterval: config.motivationVideoInterval,
      ),
    );
  }

  Future<void> _startTimer(int minutes) async {
    if (_isOpeningTimer) return;
    _isOpeningTimer = true;
    try {
      final normalizedMinutes = MealTimerPolicy.normalizeMinutes(minutes);
      final shouldStartNewTimer =
          SharedAppScope.read(context) != null ||
          await _resolveActiveSessionBeforeNewTimer();
      if (!mounted || !shouldStartNewTimer) {
        return;
      }

      final courseIngredientSelection =
          await _courseIngredientSelectionForStart();
      if (!mounted || courseIngredientSelection == null) {
        return;
      }

      final config = _configWithEffectiveVehicle(_config).copyWith(
        duration: Duration(minutes: normalizedMinutes),
        courseIngredientIds: courseIngredientSelection.courseIngredientIds,
        selectedCourseIngredientIds:
            courseIngredientSelection.selectedCourseIngredientIds,
      );
      if (SharedAppScope.read(context) != null) {
        await startUnifiedTimer(
          context,
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(config),
        );
        if (mounted) _refreshHomeData();
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TimerScreen(
            config: config,
            mealProgressService: widget.mealProgressService,
            activeSessionStore: _activeSessionStore,
            motivationMediaAvailable: widget.motivationMediaAvailable,
            onConfigChanged: _updateTimerRuntimeConfig,
          ),
        ),
      );
      if (mounted) {
        _refreshHomeData();
      }
    } finally {
      _isOpeningTimer = false;
    }
  }

  Future<bool> _resolveActiveSessionBeforeNewTimer() async {
    ActiveMealTimerSession? activeSession;
    try {
      activeSession = await _loadActiveSession();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppTexts.of(context).common.completionSaveError),
          ),
        );
      }
      return false;
    }
    if (!mounted) {
      return false;
    }
    if (activeSession == null) {
      _refreshHomeData();
      return true;
    }

    final texts = AppTexts.of(context);
    final choice = await showDialog<_ActiveTimerStartChoice>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(texts.home.activeTimerNewTimerDialogTitle),
          content: Text(texts.home.activeTimerNewTimerDialogMessage),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(_ActiveTimerStartChoice.cancel);
              },
              child: Text(texts.common.cancel),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop(_ActiveTimerStartChoice.startNew);
              },
              child: Text(texts.home.activeTimerStartNewButton),
            ),
          ],
        );
      },
    );

    if (!mounted) {
      return false;
    }

    switch (choice) {
      case _ActiveTimerStartChoice.startNew:
        await _activeSessionStore.clear();
        if (mounted) {
          _refreshHomeData();
        }
        return mounted;
      case _ActiveTimerStartChoice.cancel:
      case null:
        return false;
    }
  }

  Widget _buildActiveSessionCard() {
    final shared = SharedAppScope.maybeOf(context);
    if (shared != null && shared.isReady) {
      return ModeSessionCard(
        owner: shared.sessions,
        onRecovered: () {
          if (mounted) _refreshHomeData();
        },
        mode: AppMode.mealtime,
        builder: (context, session, handle, onOpen) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          child: _ActiveTimerResumeCardContainer(
            session: handle.mealSnapshot(),
            now: shared.sessions.now,
            isRouteVisible: _isRouteVisible,
            onPressed: onOpen,
            onCancel: () => _cancelActiveTimer(session.key.sessionId),
            unified: true,
          ),
        ),
      );
    }
    return FutureBuilder<ActiveMealTimerSession?>(
      future: _activeSessionFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton(
            onPressed: _refreshHomeData,
            child: Text(AppTexts.of(context).common.completionSaveError),
          );
        }
        final activeSession = snapshot.data;
        if (activeSession == null) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          child: _ActiveTimerResumeCardContainer(
            session: activeSession,
            now: _now,
            isRouteVisible: _isRouteVisible,
            onPressed: () => _resumeActiveTimer(activeSession),
            onCancel: () => _cancelActiveTimer(activeSession.sessionId),
          ),
        );
      },
    );
  }

  Future<void> _resumeActiveTimer(ActiveMealTimerSession session) async {
    if (_isOpeningTimer) return;
    _isOpeningTimer = true;
    try {
      final effectiveSession = _sessionWithEffectiveVehicle(session);
      final normalizedSession = effectiveSession.copyWith(
        config: _normalizeMealTimerConfig(effectiveSession.config),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TimerScreen(
            config: normalizedSession.config,
            restoredSession: normalizedSession,
            mealProgressService: widget.mealProgressService,
            activeSessionStore: _activeSessionStore,
            motivationMediaAvailable: widget.motivationMediaAvailable,
            onConfigChanged: _updateTimerRuntimeConfig,
          ),
        ),
      );
      if (mounted) {
        _refreshHomeData();
      }
    } finally {
      _isOpeningTimer = false;
    }
  }

  Future<void> _cancelActiveTimer(String sessionId) async {
    final texts = AppTexts.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          scrollable: true,
          title: Text(texts.home.activeTimerCancelDialogTitle),
          content: Text(texts.home.activeTimerCancelDialogMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(texts.home.activeTimerKeepButton),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(texts.home.activeTimerCancelButton),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    final sessions = SharedAppScope.read(context)?.sessions;
    final key = SessionKey(AppMode.mealtime, sessionId);
    try {
      if (sessions == null) {
        await _activeSessionStore.clear();
      } else {
        await sessions.cancel(key);
      }
    } catch (error) {
      if (mounted && (sessions == null || error is! StorageConflict)) {
        showSessionSaveFailure(
          context,
          onRetry: sessions == null
              ? null
              : () {
                  if (mounted &&
                      ModalRoute.of(context)?.isCurrent == true &&
                      sessions.active?.key == key &&
                      !sessions.pending) {
                    unawaited(_cancelActiveTimer(sessionId));
                  }
                },
        );
      }
    } finally {
      if (mounted) _refreshHomeData();
    }
  }

  Future<_CourseIngredientSelection?>
  _courseIngredientSelectionForStart() async {
    switch (_config.courseIngredientMode) {
      case CourseIngredientMode.off:
        return const _CourseIngredientSelection(
          courseIngredientIds: [],
          selectedCourseIngredientIds: [],
        );
      case CourseIngredientMode.random:
        return _CourseIngredientSelection(
          courseIngredientIds: MealIngredientCatalog.randomSelectionIds(),
          selectedCourseIngredientIds: const [],
        );
      case CourseIngredientMode.manual:
        final ingredientResult =
            await showModalBottomSheet<MealIngredientPickerResult>(
              context: context,
              isScrollControlled: true,
              backgroundColor: AppColors.transparent,
              builder: (_) => const MealIngredientPickerSheet(),
            );
        if (ingredientResult == null) {
          return null;
        }
        return switch (ingredientResult) {
          RandomMealIngredients() => _CourseIngredientSelection(
            courseIngredientIds: MealIngredientCatalog.randomSelectionIds(),
            selectedCourseIngredientIds: const [],
          ),
          SelectedMealIngredients(:final ingredientIds) =>
            _CourseIngredientSelection(
              courseIngredientIds: ingredientIds,
              selectedCourseIngredientIds: ingredientIds,
            ),
        };
    }
  }

  Future<void> _openCustomMinutesSheet() async {
    final texts = AppTexts.of(context);
    var sheetMinutes = MealTimerPolicy.normalizeMinutes(
      _customMinutes.round(),
    ).toDouble();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updateSheetMinutes(double value) {
              final minutes = value.clamp(
                MealTimerPolicy.minMinutes.toDouble(),
                MealTimerPolicy.maxMinutes.toDouble(),
              );
              setState(() => _customMinutes = minutes);
              setSheetState(() => sheetMinutes = minutes);
            }

            void adjustSheetMinutes(int delta) {
              updateSheetMinutes((sheetMinutes.round() + delta).toDouble());
            }

            return SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.56,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceWarm,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppRadius.xxl),
                      ),
                      border: Border.all(color: AppColors.borderWarm),
                      boxShadow: AppShadows.hero,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.sm,
                        AppSpacing.xl,
                        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.borderSoft,
                                borderRadius: AppRadius.pill,
                              ),
                              child: const SizedBox(width: 44, height: 5),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        texts.home.customSheetTitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: AppColors.textStrong,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      Text(
                                        texts.home.minuteLabel(
                                          sheetMinutes.round(),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(
                                              color: AppColors.textStrong,
                                              fontWeight: FontWeight.w900,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton.filledTonal(
                                  onPressed: () =>
                                      Navigator.of(sheetContext).pop(),
                                  icon: const Icon(Icons.close_rounded),
                                  tooltip: MaterialLocalizations.of(
                                    context,
                                  ).closeButtonTooltip,
                                  style: IconButton.styleFrom(
                                    backgroundColor: AppColors.white.withValues(
                                      alpha: 0.72,
                                    ),
                                    foregroundColor: AppColors.brown700,
                                    fixedSize: const Size(44, 44),
                                    shape: const CircleBorder(),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _CustomMinutesSheetContent(
                              sliderLabel: texts.home.minuteLabel(
                                sheetMinutes.round(),
                              ),
                              minutes: sheetMinutes,
                              startLabel: texts.home.customStartButton,
                              onChanged: updateSheetMinutes,
                              onAdjust: adjustSheetMinutes,
                              onStart: () {
                                final selectedMinutes = sheetMinutes.round();
                                Navigator.of(sheetContext).pop();
                                _startTimer(selectedMinutes);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          config: _config,
          motivationMediaAvailable: widget.motivationMediaAvailable,
          onConfigChanged: _updateConfig,
        ),
      ),
    );
  }

  Future<void> _openAvatarSetup() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            AvatarSetupScreen(config: _config, onConfigChanged: _updateConfig),
      ),
    );
  }

  void _handleLockedVehiclePressed(String vehicleId) {
    unawaited(_showLockedVehiclePurchaseFlow(vehicleId));
  }

  Future<void> _showLockedVehiclePurchaseFlow(String vehicleId) async {
    await MealtimeAccess.read(context)?.onPurchase?.call(vehicleId);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final childName = _config.childName.trim().isEmpty
        ? texts.common.defaultChildName
        : _config.childName.trim();
    final effectiveConfig = configWithEffectiveVehicle(
      _config,
      entitlement: _listenedPurchaseEntitlement,
    );
    final selectedVehicle = VehicleCatalog.findById(effectiveConfig.vehicleId);
    final selectedVehicleAvatar = effectiveConfig.avatarPresentationForVehicle(
      selectedVehicle.id,
    );
    final isUsingCustomAvatar =
        selectedVehicleAvatar.isCustom &&
        _selectedVehicleCustomAvatarPath ==
            _selectedVehicleCustomAvatarPathForConfig(_config) &&
        _selectedVehicleCustomAvatarExists;
    final avatarStateText = isUsingCustomAvatar
        ? texts.home.avatarInlineCustomState
        : texts.home.avatarInlineDefaultState;
    final defaultMealMinutes = _config.duration.inMinutes;
    final alternateCourseMinutes = MealCourseCatalog.presetMinutes
        .where((minutes) => minutes != defaultMealMinutes)
        .toList();
    final lockedVehicleIds = VehicleUnlockCatalog.lockedVehicleIds(
      _listenedPurchaseEntitlement,
    ).toSet();

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final unified = widget.onSwitchMode != null;
            final inset = unified && constraints.maxWidth > 760
                ? (constraints.maxWidth - 720) / 2
                : unified && constraints.maxWidth < 360
                ? AppSpacing.lg
                : AppSpacing.xl;
            return ListView(
              scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
              padding: EdgeInsets.fromLTRB(
                inset,
                unified
                    ? (constraints.maxWidth >= 760 ? 20 : AppSpacing.sm)
                    : AppSpacing.xxl,
                inset,
                AppSpacing.xxl,
              ),
              children: [
                if (widget.pendingResultBanner != null)
                  widget.pendingResultBanner!,
                if (widget.onSwitchMode != null)
                  ModeHomeHeader(
                    mode: AppMode.mealtime,
                    onSwitchMode: widget.onSwitchMode!,
                    onSettings: _openSettings,
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _HomeLogo(semanticLabel: 'Yamyam Rider'),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        onPressed: _openSettings,
                        icon: SizedBox(
                          width: 34,
                          height: 34,
                          child: Transform.scale(
                            scale: 1.42,
                            child: Image.asset(
                              _settingsIconAssetPath,
                              fit: BoxFit.contain,
                              cacheWidth: 96,
                            ),
                          ),
                        ),
                        tooltip: texts.common.settings,
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.white,
                          foregroundColor: AppColors.brown700,
                          fixedSize: const Size(48, 48),
                          shape: const CircleBorder(),
                          shadowColor: AppColors.brown700.withValues(
                            alpha: 0.14,
                          ),
                          elevation: 5,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.lg),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final vehicleCard = VehicleSelectionCard(
                      title: texts.home.todayVehicleTitle,
                      selectedVehicleId: effectiveConfig.vehicleId,
                      lockedVehicleIds: lockedVehicleIds,
                      lockedSemanticLabel: _lockedVehicleSemanticLabel(context),
                      onVehicleSelected: (vehicleId) {
                        _updateConfig(_config.copyWith(vehicleId: vehicleId));
                      },
                      onLockedVehiclePressed: _handleLockedVehiclePressed,
                      avatar: selectedVehicleAvatar,
                      avatarForVehicle:
                          effectiveConfig.avatarPresentationForVehicle,
                      avatarImageBuilder: widget.avatarImageBuilder,
                      showSelectedPreview: true,
                      compact: true,
                      footer: _AvatarInlineCta(
                        stateText: avatarStateText,
                        description: texts.home.avatarCtaSubtitle,
                        buttonLabel: isUsingCustomAvatar
                            ? texts.home.avatarCtaEditButton
                            : texts.home.avatarCtaButton,
                        semanticLabel: isUsingCustomAvatar
                            ? texts.home.avatarCtaEditSemantics
                            : texts.home.avatarCtaCreateSemantics,
                        onPressed: _openAvatarSetup,
                      ),
                    );
                    final heroCard = _HeroMissionCard(
                      childName: childName,
                      ctaLabel: texts.home.defaultTimerStartLabel(
                        defaultMealMinutes,
                      ),
                      vehicle: selectedVehicle,
                      avatar: selectedVehicleAvatar,
                      avatarImageBuilder: widget.avatarImageBuilder,
                      onStart: () => _startTimer(defaultMealMinutes),
                    );
                    final quickCourses = _QuickCourseSection(
                      title: texts.home.quickCourseTitle,
                      presets: [
                        for (final minutes in alternateCourseMinutes)
                          _QuickCourseButton(
                            label: texts.home.minuteLabel(minutes),
                            emoji: _quickCourseEmoji(minutes),
                            onPressed: () => _startTimer(minutes),
                          ),
                      ],
                      customCourse: _QuickCourseButton(
                        label: texts.home.customSheetTitle,
                        recentTime: texts.home.recentCustomMinutes(
                          MealTimerPolicy.normalizeMinutes(
                            _customMinutes.round(),
                          ),
                        ),
                        icon: Icons.tune_rounded,
                        onPressed: _openCustomMinutesSheet,
                      ),
                    );
                    final activeSessionCard = _buildActiveSessionCard();

                    if (constraints.maxWidth >= 700) {
                      return Column(
                        children: [
                          activeSessionCard,
                          heroCard,
                          const SizedBox(height: AppSpacing.xl),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: vehicleCard),
                              const SizedBox(width: AppSpacing.xl),
                              Expanded(child: quickCourses),
                            ],
                          ),
                        ],
                      );
                    }

                    return Column(
                      children: [
                        activeSessionCard,
                        heroCard,
                        const SizedBox(height: AppSpacing.xl),
                        vehicleCard,
                        const SizedBox(height: AppSpacing.xl),
                        quickCourses,
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.xxl),
                FutureBuilder<MealProgressSnapshot>(
                  future: _progressSnapshotFuture,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return TextButton(
                        onPressed: _refreshHomeData,
                        child: Text(texts.common.completionSaveError),
                      );
                    }
                    return _ProgressSummary(
                      childName: childName,
                      snapshot: snapshot.data,
                      onOpenMealHistory: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MealHistoryScreen(
                              mealProgressService: widget.mealProgressService,
                            ),
                          ),
                        );
                      },
                      onOpenRewardGoal: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => RewardGoalScreen(
                              mealProgressService: widget.mealProgressService,
                            ),
                          ),
                        );
                        if (context.mounted) {
                          _refreshHomeData();
                        }
                      },
                      onOpenStickers: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StickerCollectionScreen(
                              soundEnabled: _config.soundEnabled,
                              mealProgressService: widget.mealProgressService,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CourseIngredientSelection {
  const _CourseIngredientSelection({
    required this.courseIngredientIds,
    required this.selectedCourseIngredientIds,
  });

  final List<String> courseIngredientIds;
  final List<String> selectedCourseIngredientIds;
}

enum _ActiveTimerStartChoice { cancel, startNew }

bool _hasActiveSessionArrived(ActiveMealTimerSession session, {DateTime? now}) {
  return session.state == ActiveMealTimerSessionState.arrived ||
      _remainingForActiveSession(session, now: now) <= Duration.zero;
}

Duration _remainingForActiveSession(
  ActiveMealTimerSession session, {
  DateTime? now,
}) {
  if (session.state == ActiveMealTimerSessionState.arrived) {
    return Duration.zero;
  }

  final currentTime = now ?? DateTime.now();
  final referenceTime = session.state == ActiveMealTimerSessionState.paused
      ? session.pausedAt ?? currentTime
      : currentTime;
  final elapsed =
      referenceTime.difference(session.startedAt) - session.totalPausedDuration;
  final remaining =
      session.duration - (elapsed.isNegative ? Duration.zero : elapsed);
  return remaining.isNegative ? Duration.zero : remaining;
}

String? _quickCourseEmoji(int minutes) {
  return switch (minutes) {
    15 => '🌞',
    25 => '⭐',
    35 => '🌈',
    _ => null,
  };
}

String _lockedVehicleSemanticLabel(BuildContext context) {
  return AppTexts.of(context).purchases.lockedVehicleSemanticLabel;
}

class _ActiveTimerResumeCard extends StatelessWidget {
  const _ActiveTimerResumeCard({
    required this.remaining,
    required this.hasArrived,
    required this.onPressed,
    required this.onCancel,
    this.unified = false,
  });

  final Duration remaining;
  final bool hasArrived;
  final VoidCallback? onPressed;
  final VoidCallback onCancel;
  final bool unified;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = AppTexts.of(context);
    final formattedRemaining = formatDuration(remaining);

    return DecoratedBox(
      key: const ValueKey('activeTimerResumeCard'),
      decoration: BoxDecoration(
        color: AppColors.surfaceMint,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.white.withValues(alpha: 0.88)),
        boxShadow: AppShadows.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.7),
                    borderRadius: AppRadius.pill,
                  ),
                  child: const SizedBox(
                    width: 46,
                    height: 46,
                    child: Icon(
                      Icons.timer_rounded,
                      color: AppColors.brown700,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        texts.home.activeTimerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasArrived
                            ? (unified
                                  ? SessionTexts(context).timeIsUp
                                  : texts.home.activeTimerArrivedSubtitle)
                            : texts.home.activeTimerSubtitle(
                                formattedRemaining,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                final cancelLabel = texts.common.cancel;
                final resumeLabel = unified && hasArrived
                    ? SessionTexts(context).openTimer
                    : texts.home.activeTimerResumeButton;
                final labelStyle =
                    (textTheme.labelLarge ?? const TextStyle(fontSize: 14))
                        .copyWith(fontWeight: FontWeight.w800);
                final textScaler = MediaQuery.textScalerOf(context);
                final buttonWidth = (constraints.maxWidth - AppSpacing.sm) / 2;
                const resumeIconSize = 20.0;

                bool labelFits(String label, double width) {
                  final painter = TextPainter(
                    text: TextSpan(text: label, style: labelStyle),
                    textDirection: Directionality.of(context),
                    locale: Localizations.maybeLocaleOf(context),
                    textScaler: textScaler,
                    maxLines: 1,
                  )..layout();
                  final fits = painter.width <= width;
                  painter.dispose();
                  return fits;
                }

                final stackButtons =
                    constraints.maxWidth < 280 ||
                    textScaler.scale(14) >= 17.5 ||
                    !labelFits(cancelLabel, buttonWidth - 2 * AppSpacing.md) ||
                    !labelFits(
                      resumeLabel,
                      buttonWidth -
                          2 * AppSpacing.lg -
                          resumeIconSize -
                          AppSpacing.sm,
                    );
                final cancelButton = OutlinedButton(
                  key: const ValueKey('activeTimerCancelButton'),
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.borderSoft),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    minimumSize: const Size.fromHeight(48),
                    textStyle: labelStyle,
                  ),
                  child: Text(
                    cancelLabel,
                    maxLines: stackButtons ? null : 1,
                    overflow: stackButtons
                        ? TextOverflow.clip
                        : TextOverflow.ellipsis,
                  ),
                );
                final resumeButton = AppBouncyButton(
                  key: const ValueKey('activeTimerResumeButton'),
                  label: resumeLabel,
                  icon: Icons.play_arrow_rounded,
                  onPressed: onPressed,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  fullWidth: true,
                  minHeight: 48,
                  labelOverflow: stackButtons
                      ? TextOverflow.clip
                      : TextOverflow.ellipsis,
                );
                if (stackButtons) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      cancelButton,
                      const SizedBox(height: AppSpacing.sm),
                      resumeButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: cancelButton),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: resumeButton),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveTimerResumeCardContainer extends StatefulWidget {
  const _ActiveTimerResumeCardContainer({
    required this.session,
    required this.now,
    required this.isRouteVisible,
    required this.onPressed,
    required this.onCancel,
    this.unified = false,
  });

  final ActiveMealTimerSession session;
  final DateTime Function() now;
  final bool isRouteVisible;
  final VoidCallback? onPressed;
  final VoidCallback onCancel;
  final bool unified;

  @override
  State<_ActiveTimerResumeCardContainer> createState() =>
      _ActiveTimerResumeCardContainerState();
}

class _ActiveTimerResumeCardContainerState
    extends State<_ActiveTimerResumeCardContainer> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _updateTicker();
  }

  @override
  void didUpdateWidget(covariant _ActiveTimerResumeCardContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.isRouteVisible != widget.isRouteVisible ||
        oldWidget.now != widget.now) {
      _updateTicker();
    }
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }

  void _updateTicker() {
    if (!_shouldTick()) {
      _stopTicker();
      return;
    }

    _ticker ??= Timer.periodic(const Duration(seconds: 1), _handleTick);
  }

  bool _shouldTick() {
    return widget.isRouteVisible &&
        widget.session.state == ActiveMealTimerSessionState.running &&
        _remainingForActiveSession(widget.session, now: widget.now()) >
            Duration.zero;
  }

  void _handleTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      if (identical(_ticker, timer)) {
        _ticker = null;
      }
      return;
    }

    if (!_shouldTick()) {
      _stopTicker();
    }

    setState(() {});
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remainingForActiveSession(
      widget.session,
      now: widget.now(),
    );
    return _ActiveTimerResumeCard(
      remaining: remaining,
      hasArrived: _hasActiveSessionArrived(widget.session, now: widget.now()),
      onPressed: widget.onPressed,
      onCancel: widget.onCancel,
      unified: widget.unified,
    );
  }
}

class _HomeLogo extends StatelessWidget {
  const _HomeLogo({required this.semanticLabel});

  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: 260,
          height: 88,
          child: Transform.translate(
            offset: const Offset(-18, 0),
            child: Transform.scale(
              scale: 1.42,
              alignment: Alignment.centerLeft,
              child: Image.asset(
                _homeLogoAssetPath,
                key: const ValueKey('homeLogo'),
                fit: BoxFit.contain,
                alignment: Alignment.centerLeft,
                cacheWidth: 740,
                errorBuilder: (context, error, stackTrace) {
                  return ColoredBox(
                    color: AppColors.transparent,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        semanticLabel,
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: AppColors.brown900,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarInlineCta extends StatelessWidget {
  const _AvatarInlineCta({
    required this.stateText,
    required this.description,
    required this.buttonLabel,
    required this.semanticLabel,
    required this.onPressed,
  });

  final String stateText;
  final String description;
  final String buttonLabel;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Material(
          color: AppColors.transparent,
          borderRadius: AppRadius.compactCard,
          child: InkWell(
            onTap: onPressed,
            borderRadius: AppRadius.compactCard,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surfacePink.withValues(alpha: 0.64),
                        borderRadius: AppRadius.pill,
                      ),
                      child: const SizedBox(
                        width: 34,
                        height: 34,
                        child: Icon(
                          Icons.face_retouching_natural_rounded,
                          color: AppColors.brown700,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            stateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.7),
                        borderRadius: AppRadius.pill,
                        border: Border.all(color: AppColors.borderSoft),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 56),
                              child: Text(
                                buttonLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.brown700,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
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

class _MinuteAdjustButton extends StatelessWidget {
  const _MinuteAdjustButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.surfaceWarm,
        foregroundColor: AppColors.textPrimary,
        side: const BorderSide(color: AppColors.borderSoft, width: 1.1),
        shape: const StadiumBorder(),
        minimumSize: const Size.fromHeight(38),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _HeroMissionCard extends StatelessWidget {
  const _HeroMissionCard({
    required this.childName,
    required this.ctaLabel,
    required this.vehicle,
    required this.avatar,
    this.avatarImageBuilder,
    required this.onStart,
  });

  final String childName;
  final String ctaLabel;
  final VehicleDefinition vehicle;
  final VehicleAvatarPresentation avatar;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = AppTexts.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.hero,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceWarm,
            AppColors.surfaceSoft,
            AppColors.surfaceYellow.withValues(alpha: 0.88),
            AppColors.primarySoft.withValues(alpha: 0.62),
          ],
          stops: const [0, 0.48, 0.78, 1],
        ),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.9)),
        boxShadow: AppShadows.hero,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        texts.home.heroMissionTitle(childName),
                        softWrap: true,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleLarge?.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        texts.home.subtitle,
                        style: textTheme.titleSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        texts.home.heroMissionSubtitle,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          height: 1.38,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.48),
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: AppColors.white.withValues(alpha: 0.68),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: SizedBox(
                      width: 78,
                      height: 78,
                      child: AvatarCompositePreview(
                        vehicle: vehicle,
                        avatar: avatar,
                        size: 78,
                        avatarImageBuilder: avatarImageBuilder,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            AppBouncyButton(
              key: const ValueKey('startMealtimeButton'),
              label: ctaLabel,
              labelOverflow: TextOverflow.clip,
              icon: Icons.play_arrow_rounded,
              onPressed: onStart,
              variant: AppButtonVariant.primary,
              size: AppButtonSize.large,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickCourseSection extends StatelessWidget {
  const _QuickCourseSection({
    required this.title,
    required this.presets,
    required this.customCourse,
  });

  final String title;
  final List<_QuickCourseButton> presets;
  final _QuickCourseButton customCourse;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceWarm,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.textStrong,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = AppSpacing.sm;
                double itemWidth(int columns) =>
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                bool fits(int columns) => presets.every(
                  (preset) => mealTextFits(
                    context,
                    preset.label,
                    _QuickCourseButton.labelStyle(context),
                    itemWidth(columns) - _QuickCourseButton.leadingWidth,
                  ),
                );

                final columns = presets.length == 3 && fits(3)
                    ? 3
                    : fits(2)
                    ? 2
                    : 1;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (var index = 0; index < presets.length; index++)
                      SizedBox(
                        width: columns == 2 && index == 2
                            ? constraints.maxWidth
                            : itemWidth(columns),
                        child: presets[index],
                      ),
                    SizedBox(width: constraints.maxWidth, child: customCourse),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickCourseButton extends StatelessWidget {
  const _QuickCourseButton({
    required this.label,
    required this.onPressed,
    this.recentTime,
    this.emoji,
    this.icon,
  });

  static const _iconSize = 34.0;
  static const _chevronSize = 22.0;
  static const _horizontalPadding = AppSpacing.sm;
  static const _iconGap = AppSpacing.xs;
  static const leadingWidth = _horizontalPadding * 2 + _iconSize + _iconGap;

  static TextStyle? labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge?.copyWith(
        color: AppColors.textStrong,
        fontWeight: FontWeight.w800,
        height: 1.15,
      );

  final String label;
  final String? recentTime;
  final VoidCallback onPressed;
  final String? emoji;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final style = labelStyle(context);
    final recentTime = this.recentTime;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.72),
        borderRadius: AppRadius.compactCard,
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Material(
        color: AppColors.transparent,
        borderRadius: AppRadius.compactCard,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          borderRadius: AppRadius.compactCard,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _horizontalPadding,
              vertical: AppSpacing.sm,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSoft,
                      borderRadius: AppRadius.pill,
                    ),
                    child: SizedBox(
                      width: _iconSize,
                      height: _iconSize,
                      child: Center(
                        child: emoji != null
                            ? Text(
                                emoji!,
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(fontSize: 21, height: 1),
                              )
                            : Icon(
                                icon ?? Icons.arrow_forward_rounded,
                                color: AppColors.brown700,
                                size: 21,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _iconGap),
                  Expanded(
                    child: recentTime == null
                        ? Text(label, style: style)
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final combined = '$label · $recentTime';
                              if (mealTextFits(
                                context,
                                combined,
                                style,
                                constraints.maxWidth,
                              )) {
                                return Text(combined, style: style);
                              }
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label, style: style),
                                  const SizedBox(height: 2),
                                  Text(
                                    recentTime,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  if (recentTime != null) ...[
                    const SizedBox(width: _iconGap),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.brown700,
                      size: _chevronSize,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomMinutesSheetContent extends StatelessWidget {
  const _CustomMinutesSheetContent({
    required this.sliderLabel,
    required this.minutes,
    required this.startLabel,
    required this.onChanged,
    required this.onAdjust,
    required this.onStart,
  });

  final String sliderLabel;
  final double minutes;
  final String startLabel;
  final ValueChanged<double> onChanged;
  final ValueChanged<int> onAdjust;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.borderSoft,
              thumbColor: AppColors.primarySoft,
              overlayColor: AppColors.primary.withValues(alpha: 0.12),
              valueIndicatorColor: AppColors.brown900,
              valueIndicatorTextStyle: textTheme.labelMedium?.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w900,
              ),
              trackHeight: 6,
            ),
            child: Slider(
              value: minutes,
              min: MealTimerPolicy.minMinutes.toDouble(),
              max: MealTimerPolicy.maxMinutes.toDouble(),
              label: sliderLabel,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _MinuteAdjustButton(
                  label: '-5',
                  onPressed: () => onAdjust(-5),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MinuteAdjustButton(
                  label: '-1',
                  onPressed: () => onAdjust(-1),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MinuteAdjustButton(
                  label: '+1',
                  onPressed: () => onAdjust(1),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MinuteAdjustButton(
                  label: '+5',
                  onPressed: () => onAdjust(5),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: AppBouncyButton(
              label: startLabel,
              icon: Icons.flag_rounded,
              onPressed: onStart,
              variant: AppButtonVariant.soft,
              size: AppButtonSize.medium,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({
    required this.childName,
    required this.snapshot,
    required this.onOpenMealHistory,
    required this.onOpenRewardGoal,
    required this.onOpenStickers,
  });

  final String childName;
  final MealProgressSnapshot? snapshot;
  final VoidCallback onOpenMealHistory;
  final VoidCallback onOpenRewardGoal;
  final VoidCallback onOpenStickers;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final history = snapshot?.history ?? const [];
    final inventory = snapshot?.inventory ?? const [];
    final activeRewardGoals = snapshot?.activeRewardGoals ?? const [];
    final earnedRewardCount = snapshot?.earnedRewardGoals.length ?? 0;
    final knownStickers = inventory.where(
      (item) =>
          RewardCatalog.findById(item.rewardId)?.type == RewardType.sticker,
    );
    final stickerCount = knownStickers.fold<int>(
      0,
      (total, item) => total + item.count,
    );
    final stickerKindCount = knownStickers.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MealHistorySummaryButton(
          title: texts.home.progressTitle(childName),
          mealValue: texts.home.mealCount(history.length),
          stickerKindValue: texts.home.stickerKindCount(stickerKindCount),
          stickerValue: texts.home.stickerCount(stickerCount),
          onPressed: onOpenMealHistory,
        ),
        const SizedBox(height: AppSpacing.md),
        _RewardGoalCta(
          goals: activeRewardGoals,
          earnedRewardCount: earnedRewardCount,
          onPressed: onOpenRewardGoal,
        ),
        const SizedBox(height: AppSpacing.md),
        _StickerCollectionCta(
          label: texts.home.openStickerCollection,
          onPressed: onOpenStickers,
        ),
      ],
    );
  }
}

class _MealHistorySummaryButton extends StatelessWidget {
  const _MealHistorySummaryButton({
    required this.title,
    required this.mealValue,
    required this.stickerKindValue,
    required this.stickerValue,
    required this.onPressed,
  });

  final String title;
  final String mealValue;
  final String stickerKindValue;
  final String stickerValue;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = AppTexts.of(context);

    return Material(
      color: AppColors.transparent,
      borderRadius: AppRadius.card,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tiles = [
                    AppMetricTile(
                      icon: Icons.restaurant_rounded,
                      label: texts.home.mealSummaryLabel,
                      value: mealValue,
                      backgroundColor: AppColors.surfaceMint,
                    ),
                    AppMetricTile(
                      icon: Icons.auto_awesome_rounded,
                      label: texts.home.stickerKindSummaryLabel,
                      value: stickerKindValue,
                      backgroundColor: AppColors.surfaceBlue,
                    ),
                    AppMetricTile(
                      icon: Icons.stars_rounded,
                      label: texts.home.stickerSummaryLabel,
                      value: stickerValue,
                      backgroundColor: AppColors.surfacePink,
                    ),
                  ];
                  // Use the label, value and padding from AppMetricTile.
                  final tileWidth =
                      (constraints.maxWidth - AppSpacing.sm * 2) / tiles.length;
                  final textWidth = tileWidth - AppSpacing.md * 2;
                  final labelStyle = textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                  );
                  final valueStyle = textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  );
                  final fitsRow = tiles.every(
                    (tile) =>
                        mealTextFits(
                          context,
                          tile.label,
                          labelStyle,
                          textWidth,
                          maxLines: 2,
                        ) &&
                        mealTextFits(
                          context,
                          tile.value,
                          valueStyle,
                          textWidth,
                        ),
                  );
                  if (!fitsRow) {
                    return Column(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: tiles,
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final tile in tiles) Expanded(child: tile),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RewardGoalCta extends StatelessWidget {
  const _RewardGoalCta({
    required this.goals,
    required this.earnedRewardCount,
    required this.onPressed,
  });

  final List<RewardGoal> goals;
  final int earnedRewardCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final hasEarnedRewards = earnedRewardCount > 0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: hasEarnedRewards ? AppColors.surfaceYellow : AppColors.white,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.surface,
      ),
      child: Material(
        color: AppColors.transparent,
        borderRadius: AppRadius.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: goals.isEmpty
                ? _EmptyRewardGoalCta(
                    label: hasEarnedRewards
                        ? texts.rewards.earnedRewardGoalsTitle
                        : texts.rewards.createRewardGoal,
                    subtitle: hasEarnedRewards
                        ? texts.rewards.stickerCount(earnedRewardCount)
                        : null,
                  )
                : _ActiveRewardGoalsCta(
                    goals: goals,
                    earnedRewardCount: earnedRewardCount,
                  ),
          ),
        ),
      ),
    );
  }
}

class _EmptyRewardGoalCta extends StatelessWidget {
  const _EmptyRewardGoalCta({required this.label, this.subtitle});

  final String label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceYellow,
            borderRadius: AppRadius.pill,
          ),
          child: const Padding(
            padding: EdgeInsets.all(AppSpacing.sm),
            child: Icon(
              Icons.card_giftcard_rounded,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        const Icon(Icons.arrow_forward_rounded, color: AppColors.textPrimary),
      ],
    );
  }
}

class _ActiveRewardGoalsCta extends StatelessWidget {
  const _ActiveRewardGoalsCta({
    required this.goals,
    required this.earnedRewardCount,
  });

  final List<RewardGoal> goals;
  final int earnedRewardCount;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                texts.rewards.activeRewardGoalsTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final goal in goals.take(2)) ...[
                Text(
                  '${goal.rewardText} · ${texts.rewards.rewardGoalProgress(goal.filledCount, goal.requiredStickerCount)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textStrong,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              if (goals.length > 2)
                Text(texts.rewards.extraActiveRewardGoals(goals.length - 2)),
              if (earnedRewardCount > 0)
                Text(
                  '${texts.rewards.earnedRewardGoalsTitle} $earnedRewardCount',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        _MiniRewardGoalBoard(goal: goals.first),
        const SizedBox(width: AppSpacing.sm),
        const Icon(Icons.arrow_forward_rounded, color: AppColors.textPrimary),
      ],
    );
  }
}

class _MiniRewardGoalBoard extends StatelessWidget {
  const _MiniRewardGoalBoard({required this.goal});

  final RewardGoal goal;

  @override
  Widget build(BuildContext context) {
    final visibleCount = goal.requiredStickerCount.clamp(1, 5);

    return SizedBox(
      width: 112,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (var index = 0; index < visibleCount; index += 1)
            _MiniRewardGoalSlot(
              slot: index < goal.filledSlots.length
                  ? goal.filledSlots[index]
                  : null,
            ),
        ],
      ),
    );
  }
}

class _MiniRewardGoalSlot extends StatelessWidget {
  const _MiniRewardGoalSlot({required this.slot});

  final RewardGoalSlot? slot;

  @override
  Widget build(BuildContext context) {
    final reward = slot == null ? null : RewardCatalog.findById(slot!.rewardId);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: reward == null ? AppColors.surfaceSoft : AppColors.white,
        borderRadius: AppRadius.compactCard,
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: SizedBox.square(
        dimension: 32,
        child: Center(
          child: reward == null
              ? const Icon(
                  Icons.circle_outlined,
                  size: 16,
                  color: AppColors.textMuted,
                )
              : RewardStickerImage(reward: reward, size: 24),
        ),
      ),
    );
  }
}

class _StickerCollectionCta extends StatelessWidget {
  const _StickerCollectionCta({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.card,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.white,
            AppColors.surfaceWarm,
            AppColors.primarySoft.withValues(alpha: 0.36),
          ],
        ),
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.surface,
      ),
      child: Material(
        color: AppColors.transparent,
        borderRadius: AppRadius.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft.withValues(alpha: 0.46),
                    borderRadius: AppRadius.pill,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(AppSpacing.sm),
                    child: Icon(
                      Icons.collections_bookmark_rounded,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textStrong,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.textPrimary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
