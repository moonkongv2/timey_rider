import '../shared/session/session_navigation.dart';
import '../shared/session/mode_session_card.dart';
import '../shared/session/session_texts.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/storage/storage_models.dart';
import '../widgets/activity_progress_error.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../catalogs/activity_catalog.dart';
import '../app_mode.dart';
import '../shared/widgets/mode_home_header.dart';
import '../catalogs/activity_marker_catalog.dart';
import '../catalogs/vehicle_catalog.dart';
import '../catalogs/vehicle_unlock_catalog.dart';
import '../config/app_feature_flags.dart';
import '../l10n/app_texts.dart';
import '../models/active_activity_timer_session.dart';
import '../models/activity.dart';
import '../models/activity_marker.dart';
import '../models/activity_progress_snapshot.dart';
import '../models/activity_timer_config.dart';
import '../models/activity_timer_preset.dart';
import '../models/vehicle_avatar_presentation.dart';
import '../navigation/app_route_observer.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';
import '../services/active_activity_timer_session_store.dart';
import '../services/local_activity_progress_service.dart';
import '../services/local_recent_timer_service.dart';
import '../services/local_saved_timer_preset_service.dart';
import '../services/vehicle_pack_purchase_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../utils/duration_format.dart';
import '../widgets/app/app_bouncy_button.dart';
import '../widgets/app/app_help_sheet.dart';
import '../widgets/app/app_metric_tile.dart';
import '../widgets/purchase/parent_gate_sheet.dart';
import '../widgets/purchase/vehicle_pack_info_sheet.dart';
import '../widgets/purchase/vehicle_pack_purchase_sheet.dart';
import '../widgets/reward_sticker_image.dart';
import '../widgets/vehicle_selection_card.dart';
import 'avatar_setup_screen.dart';
import 'activity_history_screen.dart';
import 'reward_goal_screen.dart';
import 'settings_screen.dart';
import 'sticker_collection_screen.dart';
import 'timer_screen.dart';
import 'result_screen.dart';

const _settingsIconAssetPath = 'assets/images/icon_setting_rgba.webp';
const _homeLogoAssetPath = 'assets/images/timey_rider_logo.webp';
const _courseMarkerGuideImageAssetPath =
    'assets/images/onboarding/onboarding_04_course_markers.webp';
const _activeSessionMaxAge = Duration(hours: 24);
const _minCustomActivityMinutes = 1;
const _maxCustomActivityMinutes = 60;

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.config,
    required this.activityProgressService,
    required this.onConfigChanged,
    this.activeSessionStore = const ActiveActivityTimerSessionStore(),
    this.recentTimerService = const LocalRecentTimerService(),
    this.savedTimerPresetService = const LocalSavedTimerPresetService(),
    this.purchaseController,
    this.purchaseState = const VehiclePackPurchaseState.initial(),
    this.vehiclePackInfoPresenter,
    this.parentGatePresenter,
    this.vehiclePackPurchasePresenter,
    this.avatarImageBuilder,
    this.motivationMediaAvailable = AppFeatureFlags.motivationMediaAvailable,
    this.now,
    this.onSwitchMode,
    this.expireStaleSessions = true,
  });

  final ActivityTimerConfig config;
  final LocalActivityProgressService activityProgressService;
  final ValueChanged<ActivityTimerConfig> onConfigChanged;
  final ActiveActivityTimerSessionStore activeSessionStore;
  final LocalRecentTimerService recentTimerService;
  final LocalSavedTimerPresetService savedTimerPresetService;
  final VehiclePackPurchaseController? purchaseController;
  final VehiclePackPurchaseState purchaseState;
  final VehiclePackInfoPresenter? vehiclePackInfoPresenter;
  final ParentGatePresenter? parentGatePresenter;
  final VehiclePackPurchasePresenter? vehiclePackPurchasePresenter;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;
  final bool motivationMediaAvailable;
  final DateTime Function()? now;
  final VoidCallback? onSwitchMode;
  final bool expireStaleSessions;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  late ActivityTimerConfig _config = widget.config;
  late Future<ActiveActivityTimerSession?> _activeSessionFuture;
  late Future<List<ActivityTimerPreset>> _favoriteTimerPresetsFuture;
  late Future<ActivityProgressSnapshot> _progressSnapshotFuture;
  bool _isRouteVisible = true;
  bool _recoveringResult = false;
  final Map<String, bool> _customAvatarFileExistsByPath = {};
  String? _selectedVehicleCustomAvatarPath;
  bool _selectedVehicleCustomAvatarExists = false;
  int _customAvatarFileCheckRequestId = 0;

  @override
  void initState() {
    super.initState();
    _activeSessionFuture = _loadActiveSession();
    _favoriteTimerPresetsFuture = _loadFavoriteTimerPresets();
    _progressSnapshotFuture = widget.activityProgressService.loadSnapshot();
    _syncSelectedVehicleCustomAvatarExists(notify: false);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _recoverPendingResult(),
    );
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _config = widget.config;
      _syncSelectedVehicleCustomAvatarExists(notify: false);
    }
    if (oldWidget.activeSessionStore != widget.activeSessionStore ||
        oldWidget.activityProgressService != widget.activityProgressService) {
      _activeSessionFuture = _loadActiveSession();
      _progressSnapshotFuture = widget.activityProgressService.loadSnapshot();
    }
  }

  void _refreshHomeData({bool? isRouteVisible}) {
    setState(() {
      if (isRouteVisible != null) {
        _isRouteVisible = isRouteVisible;
      }
      _activeSessionFuture = _loadActiveSession();
      _progressSnapshotFuture = widget.activityProgressService.loadSnapshot();
    });
  }

  void _refreshFavoriteTimerPresets() {
    setState(() {
      _favoriteTimerPresetsFuture = _loadFavoriteTimerPresets();
    });
  }

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  Future<ActiveActivityTimerSession?> _loadActiveSession() async {
    if (SharedAppScope.read(context) != null) return null;
    var session = await widget.activeSessionStore.load();
    if (widget.expireStaleSessions &&
        session != null &&
        _isStaleActiveSession(session, now: _now())) {
      await widget.activeSessionStore.clear();
      session = null;
    }
    return session;
  }

  Future<List<ActivityTimerPreset>> _loadFavoriteTimerPresets() async {
    final savedPresets = await widget.savedTimerPresetService.load();
    return List.unmodifiable(
      savedPresets
          .where(
            (preset) =>
                preset.isFavorite &&
                (SharedAppScope.read(context) == null ||
                    preset.activityId != 'meal'),
          )
          .take(LocalSavedTimerPresetService.maxFavoritePresets),
    );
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
    if (!_isRouteVisible) {
      return;
    }
    setState(() {
      _isRouteVisible = false;
    });
  }

  @override
  void didPopNext() {
    _refreshHomeData(isRouteVisible: true);
  }

  Future<void> _updateConfig(ActivityTimerConfig config) async {
    final shared = SharedAppScope.read(context);
    if (shared != null) {
      try {
        await shared.saveModeConfig(
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(config),
          baseline: ActiveActivityTimerSession.encodeConfig(_config),
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppTexts.of(context).common.saveFailureMessage),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
    }
    setState(() {
      _config = config;
    });
    _syncSelectedVehicleCustomAvatarExists();
    if (shared == null) widget.onConfigChanged(config);
  }

  String? _selectedVehicleCustomAvatarPathForConfig(
    ActivityTimerConfig config,
  ) {
    final selectedVehicleAvatar = config.avatarPresentationForVehicle(
      config.vehicleId,
    );
    if (!selectedVehicleAvatar.isCustom) {
      return null;
    }

    final imagePath = selectedVehicleAvatar.imagePath?.trim();
    return imagePath == null || imagePath.isEmpty ? null : imagePath;
  }

  void _syncSelectedVehicleCustomAvatarExists({bool notify = true}) {
    final selectedPath = _selectedVehicleCustomAvatarPathForConfig(_config);
    final cachedExists = selectedPath == null
        ? false
        : _customAvatarFileExistsByPath[selectedPath] ?? false;
    final shouldUpdateState =
        _selectedVehicleCustomAvatarPath != selectedPath ||
        _selectedVehicleCustomAvatarExists != cachedExists;
    final requestId = ++_customAvatarFileCheckRequestId;

    void updateSelectedAvatarState() {
      _selectedVehicleCustomAvatarPath = selectedPath;
      _selectedVehicleCustomAvatarExists = cachedExists;
    }

    if (notify && shouldUpdateState && mounted) {
      setState(updateSelectedAvatarState);
    } else {
      updateSelectedAvatarState();
    }

    if (selectedPath != null) {
      _resolveSelectedVehicleCustomAvatarExists(selectedPath, requestId);
    }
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
        path != _selectedVehicleCustomAvatarPath) {
      return;
    }

    if (_customAvatarFileExistsByPath[path] == exists &&
        _selectedVehicleCustomAvatarExists == exists) {
      return;
    }

    setState(() {
      _customAvatarFileExistsByPath[path] = exists;
      _selectedVehicleCustomAvatarExists = exists;
    });
  }

  void _updateTimerRuntimeConfig(ActivityTimerConfig config) {
    _updateConfig(
      _config.copyWith(
        motivationVideoEnabled: config.motivationVideoEnabled,
        motivationVideoUseCustomInterval:
            config.motivationVideoUseCustomInterval,
        motivationVideoInterval: config.motivationVideoInterval,
      ),
    );
  }

  Future<void> _startActivityTimer({
    required ActivityDefinition activity,
    required Duration duration,
    required ActivityMarkerMode markerMode,
    required _ActivityMarkerSelection activityMarkerSelection,
  }) async {
    if (SharedAppScope.read(context) != null && activity.id == 'meal') return;
    final shouldStartNewTimer =
        SharedAppScope.read(context) != null ||
        await _resolveActiveSessionBeforeNewTimer();
    if (!mounted || !shouldStartNewTimer) {
      return;
    }

    final config = _config.copyWith(
      activityId: activity.id,
      duration: duration,
      markerMode: markerMode,
      markerIds: activityMarkerSelection.markerIds,
      selectedMarkerIds: activityMarkerSelection.selectedMarkerIds,
    );
    final recent = widget.recentTimerService;
    Future<void> saveRecent() => recent.save(
      ActivityTimerPreset(
        activityId: activity.id,
        duration: duration,
        markerMode: markerMode,
        markerIds: activityMarkerSelection.markerIds,
        selectedMarkerIds: activityMarkerSelection.selectedMarkerIds,
        updatedAt: _now(),
      ),
    );
    if (SharedAppScope.read(context) != null) {
      await startUnifiedTimer(
        context,
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(config),
        onReserved: saveRecent,
      );
      if (mounted) _refreshHomeData();
      return;
    }
    await saveRecent();
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TimerScreen(
          config: config,
          activityProgressService: widget.activityProgressService,
          activeSessionStore: widget.activeSessionStore,
          onConfigChanged: _updateTimerRuntimeConfig,
          motivationMediaAvailable: widget.motivationMediaAvailable,
        ),
      ),
    );
    if (mounted) {
      _refreshHomeData();
    }
  }

  Future<void> _startFavoriteTimerPreset(ActivityTimerPreset preset) async {
    final activity = ActivityCatalog.findById(preset.activityId);
    final startSettings = _startSettingsForPreset(preset);

    await _startActivityTimer(
      activity: activity,
      duration: preset.duration,
      markerMode: startSettings.markerMode,
      activityMarkerSelection: startSettings.markerSelection,
    );
  }

  Future<bool> _recoverPendingResult() async {
    if (SharedAppScope.read(context) != null) return false;
    if (_recoveringResult) return true;
    _recoveringResult = true;
    try {
      final pending = await widget.activeSessionStore.loadPendingResult();
      if (!mounted || pending == null) return false;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            result: pending.result,
            config: pending.session.config,
            activeSessionStore: widget.activeSessionStore,
            activityProgressService: widget.activityProgressService,
          ),
        ),
      );
      if (mounted) _refreshHomeData();
      return true;
    } finally {
      _recoveringResult = false;
    }
  }

  Future<bool> _resolveActiveSessionBeforeNewTimer() async {
    if (await _recoverPendingResult()) return false;
    final activeSession = await _loadActiveSession();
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
        await widget.activeSessionStore.clear();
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
        mode: AppMode.daily,
        builder: (context, session, handle, onOpen) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          child: _ActiveTimerResumeCardContainer(
            session: handle.dailySnapshot(),
            now: shared.sessions.now,
            isRouteVisible: _isRouteVisible,
            onPressed: onOpen,
            onCancel: () => _cancelActiveTimer(session.key.sessionId),
            unified: true,
          ),
        ),
      );
    }
    return FutureBuilder<ActiveActivityTimerSession?>(
      future: _activeSessionFuture,
      builder: (context, snapshot) {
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

  Future<void> _resumeActiveTimer(ActiveActivityTimerSession session) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TimerScreen(
          config: session.config,
          restoredSession: session,
          activityProgressService: widget.activityProgressService,
          activeSessionStore: widget.activeSessionStore,
          onConfigChanged: _updateTimerRuntimeConfig,
          motivationMediaAvailable: widget.motivationMediaAvailable,
        ),
      ),
    );
    if (mounted) {
      _refreshHomeData();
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
    final key = SessionKey(AppMode.daily, sessionId);
    try {
      if (sessions == null) {
        await widget.activeSessionStore.clear();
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

  Future<void> _openTimerBuilder() async {
    final recentPreset = await widget.recentTimerService.load();
    final savedPresets = await widget.savedTimerPresetService.load();
    if (!mounted) {
      return;
    }

    final result = await showModalBottomSheet<_TimerBuilderResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (_) => _TimerBuilderSheet(
        recentPreset:
            SharedAppScope.read(context) != null &&
                recentPreset?.activityId == 'meal'
            ? null
            : recentPreset,
        savedPresets: savedPresets,
        savedTimerPresetService: widget.savedTimerPresetService,
        now: _now,
      ),
    );

    if (!mounted) {
      return;
    }
    _refreshFavoriteTimerPresets();

    if (result == null) {
      return;
    }

    await _startActivityTimer(
      activity: result.activity,
      duration: result.duration,
      markerMode: result.markerMode,
      activityMarkerSelection: result.activityMarkerSelection,
    );
  }

  Future<void> _openVehiclePicker() async {
    final texts = AppTexts.of(context);
    final selectedVehicle = VehicleCatalog.findById(_config.vehicleId);
    final selectedVehicleAvatar = _config.avatarPresentationForVehicle(
      selectedVehicle.id,
    );
    final shouldApplyVehicleLocks = widget.purchaseController != null;

    final selectedVehicleId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (_) => _VehiclePickerSheet(
        title: texts.home.vehiclePickerTitle,
        selectedVehicleId: _config.vehicleId,
        avatar: selectedVehicleAvatar,
        avatarForVehicle: _config.avatarPresentationForVehicle,
        avatarImageBuilder: widget.avatarImageBuilder,
        isVehicleLocked: shouldApplyVehicleLocks ? _isVehicleLocked : null,
        lockedVehicleLabel: texts.common.locked,
        onLockedVehiclePressed: shouldApplyVehicleLocks
            ? _handleLockedVehiclePressed
            : null,
      ),
    );

    if (!mounted || selectedVehicleId == null) {
      return;
    }
    _updateConfig(_config.copyWith(vehicleId: selectedVehicleId));
  }

  bool _isVehicleLocked(String vehicleId) {
    final entitlement =
        widget.purchaseController?.state.entitlement ??
        widget.purchaseState.entitlement;
    return !VehicleUnlockCatalog.isVehicleUnlocked(vehicleId, entitlement);
  }

  Future<bool> _handleLockedVehiclePressed(String vehicleId) async {
    final vehiclePackInfoPresenter =
        widget.vehiclePackInfoPresenter ?? showVehiclePackInfoSheet;
    final wantsToContinue = await vehiclePackInfoPresenter(
      context,
      vehicleId: vehicleId,
    );
    if (!mounted || !wantsToContinue) {
      return false;
    }

    final parentGatePresenter =
        widget.parentGatePresenter ?? showParentGateSheet;
    final didPassGate = await parentGatePresenter(context);
    if (!mounted || !didPassGate) {
      return false;
    }

    final purchaseController = widget.purchaseController;
    if (purchaseController == null) {
      return false;
    }

    final vehiclePackPurchasePresenter =
        widget.vehiclePackPurchasePresenter ?? showVehiclePackPurchaseSheet;
    await vehiclePackPurchasePresenter(
      context,
      controller: purchaseController,
      vehicleId: vehicleId,
    );
    if (!mounted) {
      return false;
    }
    return VehicleUnlockCatalog.isVehicleUnlocked(
      vehicleId,
      purchaseController.state.entitlement,
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          config: _config,
          onConfigChanged: _updateConfig,
          purchaseController: widget.purchaseController,
          purchaseState: widget.purchaseState,
          parentGatePresenter: widget.parentGatePresenter,
          vehiclePackPurchasePresenter: widget.vehiclePackPurchasePresenter,
          motivationMediaAvailable: widget.motivationMediaAvailable,
        ),
      ),
    );
  }

  Future<void> _openAvatarSetup() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AvatarSetupScreen(
          config: _config,
          onConfigChanged: _updateConfig,
          purchaseController: widget.purchaseController,
          purchaseState: widget.purchaseState,
          vehiclePackInfoPresenter: widget.vehiclePackInfoPresenter,
          parentGatePresenter: widget.parentGatePresenter,
          vehiclePackPurchasePresenter: widget.vehiclePackPurchasePresenter,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final childName = _config.childName.trim().isEmpty
        ? texts.common.defaultChildName
        : _config.childName.trim();
    final selectedVehicle = VehicleCatalog.findById(_config.vehicleId);
    final selectedVehicleAvatar = _config.avatarPresentationForVehicle(
      selectedVehicle.id,
    );
    final selectedVehicleAvatarImagePath =
        _selectedVehicleCustomAvatarPathForConfig(_config);
    final isUsingCustomAvatar =
        selectedVehicleAvatar.isCustom &&
        selectedVehicleAvatarImagePath != null &&
        selectedVehicleAvatar.imagePath == selectedVehicleAvatarImagePath &&
        _selectedVehicleCustomAvatarPath == selectedVehicleAvatarImagePath &&
        _selectedVehicleCustomAvatarExists;
    final avatarStateText = isUsingCustomAvatar
        ? texts.home.avatarInlineCustomState
        : texts.home.avatarInlineDefaultState;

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
                if (widget.onSwitchMode != null && !kReleaseMode)
                  ModeHomeHeader(
                    mode: AppMode.daily,
                    heading: _config.childName.trim().isEmpty
                        ? null
                        : texts.home.dailyActivitiesTitle(
                            _config.childName.trim(),
                          ),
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
                            _HomeLogo(semanticLabel: texts.common.appTitle),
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
                Column(
                  children: [
                    _buildActiveSessionCard(),
                    VehicleSelectionCard(
                      title: texts.home.todayVehicleTitle,
                      selectedVehicleId: _config.vehicleId,
                      onVehicleSelected: (vehicleId) {
                        _updateConfig(_config.copyWith(vehicleId: vehicleId));
                      },
                      avatar: selectedVehicleAvatar,
                      avatarForVehicle: _config.avatarPresentationForVehicle,
                      avatarImageBuilder: widget.avatarImageBuilder,
                      lockedVehicleLabel: texts.common.locked,
                      showSelectedPreview: true,
                      showChoices: false,
                      actionLabel: texts.home.vehicleChangeButton,
                      actionButtonKey: const ValueKey(
                        'vehiclePickerOpenButton',
                      ),
                      onActionPressed: _openVehiclePicker,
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
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FutureBuilder<List<ActivityTimerPreset>>(
                      future: _favoriteTimerPresetsFuture,
                      builder: (context, snapshot) {
                        return _TimerBuilderSection(
                          title: texts.home.activityQuickStartTitle,
                          subtitle: texts.home.timerBuilderSubtitle,
                          buttonLabel: texts.home.timerBuilderButton,
                          favoriteTitle:
                              texts.home.timerBuilderSavedPresetTitle,
                          favoritePresets: snapshot.data ?? const [],
                          onPressed: _openTimerBuilder,
                          onFavoritePressed: _startFavoriteTimerPreset,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxl),
                FutureBuilder<ActivityProgressSnapshot>(
                  future: _progressSnapshotFuture,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return ActivityProgressError(
                        error: snapshot.error,
                        onRetry: () => setState(() {
                          _progressSnapshotFuture = widget
                              .activityProgressService
                              .loadSnapshot();
                        }),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return _ProgressSummary(
                      childName: childName,
                      snapshot: snapshot.data,
                      onOpenActivityHistory: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ActivityHistoryScreen(
                              activityProgressService:
                                  widget.activityProgressService,
                            ),
                          ),
                        );
                      },
                      onOpenRewardGoal: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => RewardGoalScreen(
                              activityProgressService:
                                  widget.activityProgressService,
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
                              activityProgressService:
                                  widget.activityProgressService,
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

class _ActivityMarkerSelection {
  const _ActivityMarkerSelection({
    required this.markerIds,
    required this.selectedMarkerIds,
  });

  final List<String> markerIds;
  final List<String> selectedMarkerIds;
}

class _TimerBuilderResult {
  const _TimerBuilderResult({
    required this.activity,
    required this.duration,
    required this.markerMode,
    required this.activityMarkerSelection,
  });

  final ActivityDefinition activity;
  final Duration duration;
  final ActivityMarkerMode markerMode;
  final _ActivityMarkerSelection activityMarkerSelection;
}

class _PresetStartSettings {
  const _PresetStartSettings({
    required this.markerMode,
    required this.markerSelection,
  });

  final ActivityMarkerMode markerMode;
  final _ActivityMarkerSelection markerSelection;
}

class _VehiclePickerSheet extends StatelessWidget {
  const _VehiclePickerSheet({
    required this.title,
    required this.selectedVehicleId,
    required this.avatar,
    required this.avatarForVehicle,
    this.isVehicleLocked,
    required this.lockedVehicleLabel,
    this.onLockedVehiclePressed,
    this.avatarImageBuilder,
  });

  final String title;
  final String selectedVehicleId;
  final VehicleAvatarPresentation avatar;
  final VehicleAvatarPresentationResolver avatarForVehicle;
  final VehicleLockResolver? isVehicleLocked;
  final String lockedVehicleLabel;
  final Future<bool> Function(String vehicleId)? onLockedVehiclePressed;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.46,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            children: [
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.borderSoft,
                    borderRadius: AppRadius.pill,
                  ),
                  child: const SizedBox(width: 44, height: 5),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              VehicleSelectionCard(
                title: title,
                selectedVehicleId: selectedVehicleId,
                onVehicleSelected: (vehicleId) {
                  Navigator.of(context).pop(vehicleId);
                },
                avatar: avatar,
                avatarForVehicle: avatarForVehicle,
                avatarImageBuilder: avatarImageBuilder,
                isVehicleLocked: isVehicleLocked,
                lockedVehicleLabel: lockedVehicleLabel,
                onLockedVehiclePressed: onLockedVehiclePressed == null
                    ? null
                    : (vehicleId) {
                        unawaited(
                          _handleLockedVehiclePressed(context, vehicleId),
                        );
                      },
                showSelectedPreview: false,
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleLockedVehiclePressed(
    BuildContext context,
    String vehicleId,
  ) async {
    final didUnlock = await onLockedVehiclePressed?.call(vehicleId) ?? false;
    if (!context.mounted || !didUnlock) {
      return;
    }
    Navigator.of(context).pop(vehicleId);
  }
}

class _CustomPresetNameResult {
  const _CustomPresetNameResult(this.customName);

  final String? customName;
}

class _CustomPresetNameDialog extends StatefulWidget {
  const _CustomPresetNameDialog({
    required this.title,
    required this.fieldLabel,
    required this.cancelLabel,
    required this.useOtherLabel,
    required this.saveLabel,
  });

  final String title;
  final String fieldLabel;
  final String cancelLabel;
  final String useOtherLabel;
  final String saveLabel;

  @override
  State<_CustomPresetNameDialog> createState() =>
      _CustomPresetNameDialogState();
}

class _CustomPresetNameDialogState extends State<_CustomPresetNameDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    Navigator.of(context).pop(_CustomPresetNameResult(value));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('timerBuilderCustomNameField'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        maxLength: ActivityTimerPreset.maxCustomNameLength,
        inputFormatters: [
          LengthLimitingTextInputFormatter(
            ActivityTimerPreset.maxCustomNameLength,
          ),
        ],
        decoration: InputDecoration(labelText: widget.fieldLabel),
        onSubmitted: _submit,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        TextButton(
          key: const ValueKey('timerBuilderUseOtherNameButton'),
          onPressed: () {
            Navigator.of(context).pop(const _CustomPresetNameResult(null));
          },
          child: Text(widget.useOtherLabel),
        ),
        FilledButton(
          key: const ValueKey('timerBuilderSaveCustomNameButton'),
          onPressed: () => _submit(_controller.text),
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}

enum _ActiveTimerStartChoice { cancel, startNew }

bool _isStaleActiveSession(
  ActiveActivityTimerSession session, {
  DateTime? now,
}) {
  final currentTime = now ?? DateTime.now();
  return currentTime.difference(session.startedAt) > _activeSessionMaxAge;
}

bool _hasActiveSessionArrived(
  ActiveActivityTimerSession session, {
  DateTime? now,
}) {
  return session.state == ActiveActivityTimerSessionState.arrived ||
      _remainingForActiveSession(session, now: now) <= Duration.zero;
}

Duration _remainingForActiveSession(
  ActiveActivityTimerSession session, {
  DateTime? now,
}) {
  if (session.state == ActiveActivityTimerSessionState.arrived) {
    return Duration.zero;
  }

  final currentTime = now ?? DateTime.now();
  final referenceTime = session.state == ActiveActivityTimerSessionState.paused
      ? session.pausedAt ?? currentTime
      : currentTime;
  final elapsed =
      referenceTime.difference(session.startedAt) - session.totalPausedDuration;
  final remaining =
      session.duration - (elapsed.isNegative ? Duration.zero : elapsed);
  return remaining.isNegative ? Duration.zero : remaining;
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

  final ActiveActivityTimerSession session;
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
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _ActiveTimerResumeCardContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.isRouteVisible != widget.isRouteVisible ||
        oldWidget.now != widget.now) {
      _syncTicker();
    }
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }

  bool get _shouldTick {
    return widget.isRouteVisible &&
        widget.session.state == ActiveActivityTimerSessionState.running &&
        _remainingForActiveSession(widget.session, now: widget.now()) >
            Duration.zero;
  }

  void _syncTicker() {
    if (_shouldTick) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), _handleTick);
      return;
    }

    _stopTicker();
  }

  void _handleTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }

    if (!_shouldTick) {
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
    return _ActiveTimerResumeCard(
      remaining: _remainingForActiveSession(widget.session, now: widget.now()),
      hasArrived: _hasActiveSessionArrived(widget.session, now: widget.now()),
      onPressed: widget.onPressed,
      onCancel: widget.onCancel,
      unified: widget.unified,
    );
  }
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

class _HomeLogo extends StatelessWidget {
  const _HomeLogo({required this.semanticLabel});

  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fallbackLogo = Align(
      alignment: Alignment.centerLeft,
      child: Text(
        semanticLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w900,
          color: AppColors.brown900,
          letterSpacing: 0,
        ),
      ),
    );

    return Semantics(
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: SizedBox(
            key: const ValueKey('homeLogo'),
            width: 126,
            height: 89,
            child: Image.asset(
              _homeLogoAssetPath,
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
              cacheWidth: 360,
              errorBuilder: (context, error, stackTrace) => fallbackLogo,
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

class _TimerBuilderSection extends StatelessWidget {
  const _TimerBuilderSection({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.favoriteTitle,
    required this.favoritePresets,
    required this.onPressed,
    required this.onFavoritePressed,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final String favoriteTitle;
  final List<ActivityTimerPreset> favoritePresets;
  final VoidCallback onPressed;
  final ValueChanged<ActivityTimerPreset> onFavoritePressed;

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
            if (favoritePresets.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      favoriteTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '${favoritePresets.length}/${LocalSavedTimerPresetService.maxFavoritePresets}',
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final entry in favoritePresets.indexed) ...[
                _HomeFavoriteTimerCard(
                  key: ValueKey('homeFavoriteTimerCard_${entry.$1}'),
                  preset: entry.$2,
                  onPressed: () => onFavoritePressed(entry.$2),
                ),
                if (entry.$1 != favoritePresets.length - 1)
                  const SizedBox(height: AppSpacing.sm),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            Material(
              key: const ValueKey('createTimerCard'),
              color: AppColors.white.withValues(alpha: 0.82),
              borderRadius: AppRadius.compactCard,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('createTimerButton'),
                onTap: onPressed,
                borderRadius: AppRadius.compactCard,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.compactCard,
                    border: Border.all(color: AppColors.borderSoft),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSoft,
                            borderRadius: AppRadius.pill,
                          ),
                          child: const SizedBox(
                            width: 46,
                            height: 46,
                            child: Icon(
                              Icons.timer_rounded,
                              color: AppColors.brown700,
                              size: 25,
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
                                buttonLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  color: AppColors.textStrong,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft.withValues(alpha: 0.6),
                            borderRadius: AppRadius.pill,
                          ),
                          child: const SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.add_rounded,
                              color: AppColors.brown700,
                              size: 24,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeFavoriteTimerCard extends StatelessWidget {
  const _HomeFavoriteTimerCard({
    super.key,
    required this.preset,
    required this.onPressed,
  });

  final ActivityTimerPreset preset;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final textTheme = Theme.of(context).textTheme;
    final languageCode = Localizations.localeOf(context).languageCode;
    final activity = ActivityCatalog.findById(preset.activityId);

    return Material(
      color: AppColors.white.withValues(alpha: 0.82),
      borderRadius: AppRadius.compactCard,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        borderRadius: AppRadius.compactCard,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.compactCard,
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceYellow,
                    borderRadius: AppRadius.pill,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Text(
                      activity.emoji,
                      textScaler: TextScaler.noScaling,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _presetActivityLabel(preset, activity, languageCode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        texts.home.minuteLabel(preset.duration.inMinutes),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft.withValues(alpha: 0.6),
                    borderRadius: AppRadius.pill,
                  ),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.brown700,
                      size: 24,
                    ),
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

class _TimerBuilderSheet extends StatefulWidget {
  const _TimerBuilderSheet({
    this.recentPreset,
    required this.savedPresets,
    required this.savedTimerPresetService,
    required this.now,
  });

  final ActivityTimerPreset? recentPreset;
  final List<ActivityTimerPreset> savedPresets;
  final LocalSavedTimerPresetService savedTimerPresetService;
  final DateTime Function() now;

  @override
  State<_TimerBuilderSheet> createState() => _TimerBuilderSheetState();
}

class _TimerBuilderSheetState extends State<_TimerBuilderSheet> {
  late ActivityDefinition _selectedActivity = ActivityCatalog.defaultActivity;
  late double _minutes = _selectedActivity.defaultDuration.inMinutes.toDouble();
  ActivityMarkerMode _markerMode = ActivityMarkerMode.activityDefault;
  final Set<String> _selectedMarkerIds = {};
  late List<ActivityTimerPreset> _savedPresets;
  String? _favoritePresetLimitMessage;

  @override
  void initState() {
    super.initState();
    _savedPresets = List.unmodifiable(widget.savedPresets);
  }

  List<ActivityMarkerDefinition> get _availableMarkers {
    return ActivityMarkerCatalog.all;
  }

  void _selectActivity(ActivityDefinition activity) {
    setState(() {
      _selectedActivity = activity;
      _minutes = activity.defaultDuration.inMinutes.toDouble();
      _selectedMarkerIds.clear();
    });
  }

  void _applyPreset(ActivityTimerPreset preset) {
    if (SharedAppScope.read(context) != null && preset.activityId == 'meal') {
      return;
    }
    final activity = ActivityCatalog.findById(preset.activityId);
    final startSettings = _startSettingsForPreset(preset);

    setState(() {
      _selectedActivity = activity;
      _minutes = preset.duration.inMinutes
          .clamp(_minCustomActivityMinutes, _maxCustomActivityMinutes)
          .toDouble();
      _markerMode = startSettings.markerMode;
      _selectedMarkerIds
        ..clear()
        ..addAll(
          startSettings.markerMode == ActivityMarkerMode.manual
              ? startSettings.markerSelection.selectedMarkerIds
              : const [],
        );
    });
  }

  void _selectMarkerMode(ActivityMarkerMode mode) {
    setState(() {
      _markerMode = mode;
    });
  }

  void _showMarkerHelp() {
    final texts = AppTexts.of(context).activityMarker;
    showAppHelpSheet(
      context: context,
      title: texts.helpTitle,
      imageAssetPath: _courseMarkerGuideImageAssetPath,
      bodyParagraphs: texts.helpBodyParagraphs,
      bulletItems: texts.helpBulletItems,
    );
  }

  void _toggleMarker(ActivityMarkerDefinition marker) {
    setState(() {
      if (_selectedMarkerIds.contains(marker.id)) {
        _selectedMarkerIds.remove(marker.id);
        return;
      }
      if (_selectedMarkerIds.length <
          ActivityMarkerCatalog.maxSelectableMarkerCount) {
        _selectedMarkerIds.add(marker.id);
      }
    });
  }

  void _updateMinutes(double value) {
    setState(() {
      _minutes = value.clamp(
        _minCustomActivityMinutes.toDouble(),
        _maxCustomActivityMinutes.toDouble(),
      );
    });
  }

  void _adjustMinutes(int delta) {
    _updateMinutes((_minutes.round() + delta).toDouble());
  }

  ActivityTimerPreset _currentPreset({String? customName}) {
    final markerIds = _markerMode == ActivityMarkerMode.manual
        ? _selectedMarkerIds.toList(growable: false)
        : const <String>[];
    return ActivityTimerPreset(
      activityId: _selectedActivity.id,
      duration: Duration(minutes: _minutes.round()),
      markerMode: _markerMode,
      markerIds: markerIds,
      selectedMarkerIds: markerIds,
      updatedAt: widget.now(),
      customName: customName,
    );
  }

  Future<void> _savePreset() async {
    if (_markerMode == ActivityMarkerMode.manual &&
        _selectedMarkerIds.isEmpty) {
      return;
    }

    final customNameResult = _selectedActivity.id == ActivityCatalog.custom.id
        ? await _requestCustomPresetName()
        : const _CustomPresetNameResult(null);
    if (!mounted || customNameResult == null) {
      return;
    }

    final savedPresets = await widget.savedTimerPresetService.save(
      _currentPreset(customName: customNameResult.customName),
    );
    if (!mounted) {
      return;
    }

    setState(() {
      _savedPresets = savedPresets;
    });
    final savedPresetMessage =
        savedPresets.length >= LocalSavedTimerPresetService.maxSavedPresets
        ? AppTexts.of(context).home.timerBuilderSavedPresetFullMessage
        : AppTexts.of(context).home.timerBuilderSavedPresetMessage;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    scaffoldMessenger.hideCurrentSnackBar();
    scaffoldMessenger.showSnackBar(SnackBar(content: Text(savedPresetMessage)));
  }

  Future<_CustomPresetNameResult?> _requestCustomPresetName() async {
    final texts = AppTexts.of(context);
    return showDialog<_CustomPresetNameResult>(
      context: context,
      builder: (context) {
        return _CustomPresetNameDialog(
          title: texts.home.timerBuilderCustomNameDialogTitle,
          fieldLabel: texts.home.timerBuilderCustomNameFieldLabel,
          cancelLabel: texts.common.cancel,
          useOtherLabel: texts.home.timerBuilderUseOtherNameButton,
          saveLabel: texts.home.timerBuilderSavePresetButton,
        );
      },
    );
  }

  Future<void> _deleteSavedPreset(int index) async {
    final savedPresets = await widget.savedTimerPresetService.removeAt(index);
    if (!mounted) {
      return;
    }

    setState(() {
      _savedPresets = savedPresets;
    });
  }

  Future<void> _toggleSavedPresetFavorite(int index) async {
    final result = await widget.savedTimerPresetService.toggleFavoriteAt(index);
    if (!mounted) {
      return;
    }

    setState(() {
      _savedPresets = result.presets;
      _favoritePresetLimitMessage = result.isLimitReached
          ? AppTexts.of(context).home.timerBuilderFavoritePresetLimitMessage
          : null;
    });
  }

  void _start() {
    if (SharedAppScope.read(context) != null &&
        _selectedActivity.id == 'meal') {
      return;
    }
    if (_markerMode == ActivityMarkerMode.manual &&
        _selectedMarkerIds.isEmpty) {
      return;
    }

    final markerSelection = switch (_markerMode) {
      ActivityMarkerMode.manual => _ActivityMarkerSelection(
        markerIds: _selectedMarkerIds.toList(growable: false),
        selectedMarkerIds: _selectedMarkerIds.toList(growable: false),
      ),
      _ => _ActivityMarkerSelection(
        markerIds: _autoMarkerSelectionIds(_selectedActivity.id),
        selectedMarkerIds: const [],
      ),
    };

    Navigator.of(context).pop(
      _TimerBuilderResult(
        activity: _selectedActivity,
        duration: Duration(minutes: _minutes.round()),
        markerMode: _markerMode,
        activityMarkerSelection: markerSelection,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final homeTexts = texts.home;
    final textTheme = Theme.of(context).textTheme;
    final mediaQuery = MediaQuery.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final selectedMinuteLabel = homeTexts.minuteLabel(_minutes.round());
    final maxMarkerCount = ActivityMarkerCatalog.maxSelectableMarkerCount;
    final autoPreviewMarkers =
        ActivityMarkerCatalog.autoSelectionIdsForActivity(
          _selectedActivity.id,
        ).map(ActivityMarkerCatalog.findById).nonNulls.toList(growable: false);
    final recentPreset = widget.recentPreset;
    final recentActivity = recentPreset == null
        ? null
        : ActivityCatalog.findById(recentPreset.activityId);
    final savedPresetCountLabel = homeTexts.timerBuilderSavedPresetCount(
      _savedPresets.length,
      LocalSavedTimerPresetService.maxSavedPresets,
    );
    final isSavedPresetListFull =
        _savedPresets.length >= LocalSavedTimerPresetService.maxSavedPresets;
    final savedPresetCards = _savedPresets.indexed
        .where(
          (entry) =>
              SharedAppScope.read(context) == null ||
              entry.$2.activityId != 'meal',
        )
        .map((entry) {
          final index = entry.$1;
          final preset = entry.$2;
          final activity = ActivityCatalog.findById(preset.activityId);
          return _TimerBuilderPresetCard(
            key: ValueKey('timerBuilderSavedPresetCard_$index'),
            applyButtonKey: ValueKey(
              'timerBuilderSavedPresetApplyButton_$index',
            ),
            deleteButtonKey: ValueKey(
              'timerBuilderSavedPresetDeleteButton_$index',
            ),
            favoriteButtonKey: ValueKey(
              'timerBuilderSavedPresetFavoriteButton_$index',
            ),
            deleteTooltip: homeTexts.timerBuilderDeletePresetTooltip,
            favoriteTooltip: preset.isFavorite
                ? homeTexts.timerBuilderUnfavoritePresetTooltip
                : homeTexts.timerBuilderFavoritePresetTooltip,
            isFavorite: preset.isFavorite,
            activityEmoji: activity.emoji,
            activityLabel: _presetActivityLabel(preset, activity, languageCode),
            durationLabel: homeTexts.minuteLabel(preset.duration.inMinutes),
            onApply: () => _applyPreset(preset),
            onDelete: () => _deleteSavedPreset(index),
            onFavoriteToggle: () => _toggleSavedPresetFavorite(index),
          );
        })
        .toList(growable: false);
    final canStart =
        _markerMode != ActivityMarkerMode.manual ||
        _selectedMarkerIds.isNotEmpty;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.92),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceWarm,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
            border: Border.all(color: AppColors.borderWarm),
            boxShadow: AppShadows.hero,
          ),
          child: SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.xl +
                    mediaQuery.padding.bottom +
                    mediaQuery.viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  key: const ValueKey('timerBuilderSheet'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.borderSoft,
                          borderRadius: AppRadius.pill,
                        ),
                        child: const SizedBox(width: 44, height: 5),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            homeTexts.timerBuilderSheetTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleLarge?.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filledTonal(
                          onPressed: () => Navigator.of(context).pop(),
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
                    const SizedBox(height: AppSpacing.lg),
                    if (savedPresetCards.isNotEmpty) ...[
                      _TimerBuilderSavedPresetHeader(
                        title: homeTexts.timerBuilderSavedPresetTitle,
                        countLabel: savedPresetCountLabel,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final card in savedPresetCards) ...[
                              SizedBox(width: 252, child: card),
                              const SizedBox(width: AppSpacing.sm),
                            ],
                          ],
                        ),
                      ),
                      if (_favoritePresetLimitMessage != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _favoritePresetLimitMessage!,
                          key: const ValueKey(
                            'timerBuilderFavoritePresetLimitMessage',
                          ),
                          style: textTheme.labelMedium?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    if (recentPreset != null && recentActivity != null) ...[
                      _TimerBuilderPresetCard(
                        key: const ValueKey('timerBuilderRecentPresetCard'),
                        applyButtonKey: const ValueKey(
                          'timerBuilderRecentPresetApplyButton',
                        ),
                        title: homeTexts.timerBuilderRecentPresetTitle,
                        activityEmoji: recentActivity.emoji,
                        activityLabel: _presetActivityLabel(
                          recentPreset,
                          recentActivity,
                          languageCode,
                        ),
                        durationLabel: homeTexts.minuteLabel(
                          recentPreset.duration.inMinutes,
                        ),
                        onApply: () => _applyPreset(recentPreset),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    _TimerBuilderStepTitle(
                      title: homeTexts.timerBuilderActivityStepTitle,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final activity in ActivityCatalog.all.where(
                          (activity) =>
                              SharedAppScope.maybeOf(context) == null ||
                              activity.id != 'meal',
                        ))
                          _TimerBuilderActivityChip(
                            activity: activity,
                            label: activity.labelForLanguage(languageCode),
                            isSelected: activity.id == _selectedActivity.id,
                            onSelected: () => _selectActivity(activity),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: _TimerBuilderStepTitle(
                            title: homeTexts.timerBuilderMarkerStepTitle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton(
                          key: const ValueKey('timerBuilderMarkerHelpButton'),
                          tooltip: texts.activityMarker.helpLinkLabel,
                          onPressed: _showMarkerHelp,
                          icon: const Icon(Icons.help_outline_rounded),
                          color: AppColors.brown700,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _TimerBuilderModeButton(
                            key: const ValueKey('timerBuilderMarkerAutomatic'),
                            label: homeTexts.timerBuilderAutomaticMarkerOption,
                            icon: Icons.shuffle_rounded,
                            isSelected:
                                _markerMode ==
                                ActivityMarkerMode.activityDefault,
                            onPressed: () => _selectMarkerMode(
                              ActivityMarkerMode.activityDefault,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _TimerBuilderModeButton(
                            key: const ValueKey('timerBuilderMarkerManual'),
                            label: homeTexts.timerBuilderManualMarkerOption,
                            icon: Icons.touch_app_rounded,
                            isSelected:
                                _markerMode == ActivityMarkerMode.manual,
                            onPressed: () =>
                                _selectMarkerMode(ActivityMarkerMode.manual),
                          ),
                        ),
                      ],
                    ),
                    if (_markerMode != ActivityMarkerMode.manual &&
                        autoPreviewMarkers.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        key: const ValueKey('timerBuilderAutoMarkerPreview'),
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final marker in autoPreviewMarkers)
                            _TimerBuilderMarkerPreview(marker: marker),
                        ],
                      ),
                    ],
                    if (_markerMode == ActivityMarkerMode.manual) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        texts.activityMarker.selectedCount(
                          _selectedMarkerIds.length,
                          maxMarkerCount,
                        ),
                        key: const ValueKey('timerBuilderSelectedMarkerCount'),
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        homeTexts.timerBuilderSelectedMarkerEmpty,
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final marker in _availableMarkers)
                            _TimerBuilderMarkerChip(
                              marker: marker,
                              isSelected: _selectedMarkerIds.contains(
                                marker.id,
                              ),
                              isEnabled:
                                  _selectedMarkerIds.contains(marker.id) ||
                                  _selectedMarkerIds.length < maxMarkerCount,
                              onSelected: () => _toggleMarker(marker),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: _TimerBuilderStepTitle(
                            title: homeTexts.timerBuilderTimeStepTitle,
                          ),
                        ),
                        Text(
                          selectedMinuteLabel,
                          style: textTheme.titleMedium?.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppColors.primary,
                        inactiveTrackColor: AppColors.borderSoft,
                        thumbColor: AppColors.primarySoft,
                        overlayColor: AppColors.primary.withValues(alpha: 0.12),
                        valueIndicatorColor: AppColors.brown900,
                        valueIndicatorTextStyle: textTheme.labelMedium
                            ?.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.w900,
                            ),
                        trackHeight: 6,
                      ),
                      child: Slider(
                        key: const ValueKey('timerBuilderMinuteSlider'),
                        value: _minutes,
                        min: _minCustomActivityMinutes.toDouble(),
                        max: _maxCustomActivityMinutes.toDouble(),
                        label: selectedMinuteLabel,
                        onChanged: _updateMinutes,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _MinuteAdjustButton(
                            label: '-5',
                            onPressed: () => _adjustMinutes(-5),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _MinuteAdjustButton(
                            label: '-1',
                            onPressed: () => _adjustMinutes(-1),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _MinuteAdjustButton(
                            label: '+1',
                            onPressed: () => _adjustMinutes(1),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _MinuteAdjustButton(
                            label: '+5',
                            onPressed: () => _adjustMinutes(5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (isSavedPresetListFull) ...[
                      _TimerBuilderSavedPresetLimitHint(
                        title:
                            '${homeTexts.timerBuilderSavedPresetTitle} $savedPresetCountLabel',
                        text: homeTexts.timerBuilderSavedPresetLimitHint,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const ValueKey('timerBuilderSavePresetButton'),
                            onPressed: canStart ? _savePreset : null,
                            icon: const Icon(Icons.bookmark_add_rounded),
                            label: Text(
                              homeTexts.timerBuilderSavePresetButton,
                              overflow: TextOverflow.ellipsis,
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(
                                color: AppColors.borderWarm,
                              ),
                              shape: const StadiumBorder(),
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppBouncyButton(
                            key: const ValueKey('timerBuilderStartButton'),
                            label: homeTexts.timerBuilderStartButton,
                            icon: Icons.flag_rounded,
                            onPressed: canStart ? _start : null,
                            variant: AppButtonVariant.soft,
                            size: AppButtonSize.medium,
                          ),
                        ),
                      ],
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

class _TimerBuilderPresetCard extends StatelessWidget {
  const _TimerBuilderPresetCard({
    super.key,
    required this.applyButtonKey,
    required this.activityEmoji,
    required this.activityLabel,
    required this.durationLabel,
    required this.onApply,
    this.title,
    this.deleteButtonKey,
    this.deleteTooltip,
    this.onDelete,
    this.favoriteButtonKey,
    this.favoriteTooltip,
    this.isFavorite = false,
    this.onFavoriteToggle,
  });

  final Key applyButtonKey;
  final String? title;
  final String activityEmoji;
  final String activityLabel;
  final String durationLabel;
  final VoidCallback onApply;
  final Key? deleteButtonKey;
  final String? deleteTooltip;
  final VoidCallback? onDelete;
  final Key? favoriteButtonKey;
  final String? favoriteTooltip;
  final bool isFavorite;
  final VoidCallback? onFavoriteToggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: AppColors.white.withValues(alpha: 0.82),
      borderRadius: AppRadius.card,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: applyButtonKey,
        onTap: onApply,
        borderRadius: AppRadius.card,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.card,
            border: Border.all(color: AppColors.borderWarm),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceYellow,
                        borderRadius: AppRadius.pill,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Text(
                          activityEmoji,
                          textScaler: TextScaler.noScaling,
                          style: textTheme.titleLarge,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (title != null) ...[
                            Text(
                              title!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelLarge?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                          ],
                          Text(
                            '$activityLabel · $durationLabel',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onDelete != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        key: deleteButtonKey,
                        onPressed: onDelete,
                        tooltip: deleteTooltip,
                        icon: const Icon(Icons.close_rounded),
                        color: AppColors.textSecondary,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(36, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ],
                ),
                if (onFavoriteToggle != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      key: favoriteButtonKey,
                      onPressed: onFavoriteToggle,
                      tooltip: favoriteTooltip,
                      icon: Icon(
                        isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                      ),
                      color: isFavorite
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      style: IconButton.styleFrom(
                        fixedSize: const Size(40, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _presetActivityLabel(
  ActivityTimerPreset preset,
  ActivityDefinition activity,
  String languageCode,
) {
  return preset.customName ?? activity.labelForLanguage(languageCode);
}

List<String> _autoMarkerSelectionIds(String activityId) {
  return ActivityMarkerCatalog.automaticSelectionIds(
    activityId: activityId,
    count: ActivityMarkerCatalog.autoSelectionIdsForActivity(activityId).length,
  );
}

_PresetStartSettings _startSettingsForPreset(ActivityTimerPreset preset) {
  final candidateMarkerIds = ActivityMarkerCatalog.all
      .map((marker) => marker.id)
      .toSet();
  final selectedMarkerIds = preset.selectedMarkerIds
      .where(candidateMarkerIds.contains)
      .take(ActivityMarkerCatalog.maxSelectableMarkerCount)
      .toList(growable: false);
  final markerMode =
      preset.markerMode == ActivityMarkerMode.manual &&
          selectedMarkerIds.isNotEmpty
      ? ActivityMarkerMode.manual
      : ActivityMarkerMode.activityDefault;

  return switch (markerMode) {
    ActivityMarkerMode.manual => _PresetStartSettings(
      markerMode: markerMode,
      markerSelection: _ActivityMarkerSelection(
        markerIds: selectedMarkerIds,
        selectedMarkerIds: selectedMarkerIds,
      ),
    ),
    _ => _PresetStartSettings(
      markerMode: markerMode,
      markerSelection: _ActivityMarkerSelection(
        markerIds: _autoMarkerSelectionIds(preset.activityId),
        selectedMarkerIds: const [],
      ),
    ),
  };
}

class _TimerBuilderStepTitle extends StatelessWidget {
  const _TimerBuilderStepTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: AppColors.textStrong,
        fontWeight: FontWeight.w900,
      ),
    );
  }
}

class _TimerBuilderSavedPresetHeader extends StatelessWidget {
  const _TimerBuilderSavedPresetHeader({
    required this.title,
    required this.countLabel,
  });

  final String title;
  final String countLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(child: _TimerBuilderStepTitle(title: title)),
        const SizedBox(width: AppSpacing.sm),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.white.withValues(alpha: 0.74),
            borderRadius: AppRadius.pill,
            border: Border.all(color: AppColors.borderWarm),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Text(
              countLabel,
              key: const ValueKey('timerBuilderSavedPresetCount'),
              style: textTheme.labelMedium?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimerBuilderSavedPresetLimitHint extends StatelessWidget {
  const _TimerBuilderSavedPresetLimitHint({
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      key: const ValueKey('timerBuilderSavedPresetLimitHint'),
      decoration: BoxDecoration(
        color: AppColors.surfaceYellow.withValues(alpha: 0.76),
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: AppColors.brown700,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: AppColors.textStrong,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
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

class _TimerBuilderActivityChip extends StatelessWidget {
  const _TimerBuilderActivityChip({
    required this.activity,
    required this.label,
    required this.isSelected,
    required this.onSelected,
  });

  final ActivityDefinition activity;
  final String label;
  final bool isSelected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      key: ValueKey('timerBuilderActivity_${activity.id}'),
      selected: isSelected,
      onSelected: (_) => onSelected(),
      avatar: Text(activity.emoji, textScaler: TextScaler.noScaling),
      label: Text(label),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: isSelected ? AppColors.textStrong : AppColors.textPrimary,
        fontWeight: FontWeight.w800,
      ),
      selectedColor: AppColors.surfaceYellow,
      backgroundColor: AppColors.white.withValues(alpha: 0.82),
      side: BorderSide(
        color: isSelected ? AppColors.primarySoft : AppColors.borderSoft,
      ),
      showCheckmark: false,
    );
  }
}

class _TimerBuilderModeButton extends StatelessWidget {
  const _TimerBuilderModeButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        backgroundColor: isSelected
            ? AppColors.surfaceYellow
            : AppColors.white.withValues(alpha: 0.78),
        foregroundColor: AppColors.textPrimary,
        side: BorderSide(
          color: isSelected ? AppColors.primarySoft : AppColors.borderSoft,
          width: isSelected ? 1.4 : 1,
        ),
        shape: const StadiumBorder(),
        minimumSize: const Size.fromHeight(44),
      ),
    );
  }
}

class _TimerBuilderMarkerChip extends StatelessWidget {
  const _TimerBuilderMarkerChip({
    required this.marker,
    required this.isSelected,
    required this.isEnabled,
    required this.onSelected,
  });

  final ActivityMarkerDefinition marker;
  final bool isSelected;
  final bool isEnabled;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final label = marker.labelForLanguage(
      Localizations.localeOf(context).languageCode,
    );

    return Semantics(
      label: label,
      selected: isSelected,
      button: true,
      child: ChoiceChip(
        key: ValueKey('timerBuilderMarker_${marker.id}'),
        selected: isSelected,
        onSelected: isEnabled ? (_) => onSelected() : null,
        label: Text(
          marker.emoji,
          textScaler: TextScaler.noScaling,
          style: const TextStyle(fontSize: 26, height: 1),
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        selectedColor: AppColors.surfaceYellow,
        backgroundColor: AppColors.white.withValues(alpha: 0.82),
        disabledColor: AppColors.white.withValues(alpha: 0.44),
        side: BorderSide(
          color: isSelected ? AppColors.primarySoft : AppColors.borderSoft,
          width: isSelected ? 1.6 : 1,
        ),
        showCheckmark: false,
      ),
    );
  }
}

class _TimerBuilderMarkerPreview extends StatelessWidget {
  const _TimerBuilderMarkerPreview({required this.marker});

  final ActivityMarkerDefinition marker;

  @override
  Widget build(BuildContext context) {
    final label = marker.labelForLanguage(
      Localizations.localeOf(context).languageCode,
    );

    return Semantics(
      label: label,
      image: true,
      child: DecoratedBox(
        key: ValueKey('timerBuilderAutoMarkerPreview_${marker.id}'),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.74),
          borderRadius: AppRadius.pill,
          border: Border.all(color: AppColors.borderSoft),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            marker.emoji,
            textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: 28, height: 1),
          ),
        ),
      ),
    );
  }
}

class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({
    required this.childName,
    required this.snapshot,
    required this.onOpenActivityHistory,
    required this.onOpenRewardGoal,
    required this.onOpenStickers,
  });

  final String childName;
  final ActivityProgressSnapshot? snapshot;
  final VoidCallback onOpenActivityHistory;
  final VoidCallback onOpenRewardGoal;
  final VoidCallback onOpenStickers;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final history = snapshot?.history ?? const [];
    final inventory = snapshot?.inventory ?? const [];
    final activeRewardGoals = snapshot?.activeRewardGoals ?? const [];
    final earnedRewardCount = snapshot?.earnedRewardGoals.length ?? 0;
    final recent = history.isEmpty ? null : history.first;
    final recentDisplayDuration = recent == null
        ? Duration.zero
        : capDuration(recent.actualDuration, recent.targetDuration);
    final recentOverrun = recent == null
        ? Duration.zero
        : overrunDuration(recent.actualDuration, recent.targetDuration);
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
        _ActivityHistorySummaryButton(
          title: texts.home.progressTitle(childName),
          activityValue: texts.home.activityCount(history.length),
          stickerKindValue: texts.home.stickerKindCount(stickerKindCount),
          stickerValue: texts.home.stickerCount(stickerCount),
          recentSummary: recent == null
              ? texts.home.noActivityHistory
              : [
                  texts.home.recentActivitySummary(
                    formatDuration(recentDisplayDuration),
                    recent.completionStatus,
                  ),
                  if (!recent.activityCompleted)
                    texts.activityHistory.noRewardLabel,
                  if (!recent.activityCompleted &&
                      recentOverrun > Duration.zero)
                    texts.activityHistory.overrunTime(
                      formatDuration(recentOverrun),
                    ),
                ].join(' · '),
          onPressed: onOpenActivityHistory,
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

class _ActivityHistorySummaryButton extends StatelessWidget {
  const _ActivityHistorySummaryButton({
    required this.title,
    required this.activityValue,
    required this.stickerKindValue,
    required this.stickerValue,
    required this.recentSummary,
    required this.onPressed,
  });

  final String title;
  final String activityValue;
  final String stickerKindValue;
  final String stickerValue;
  final String recentSummary;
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
              Row(
                children: [
                  Expanded(
                    child: AppMetricTile(
                      icon: Icons.flag_rounded,
                      label: texts.home.activitySummaryLabel,
                      value: activityValue,
                      backgroundColor: AppColors.surfaceMint,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppMetricTile(
                      icon: Icons.auto_awesome_rounded,
                      label: texts.home.stickerKindSummaryLabel,
                      value: stickerKindValue,
                      backgroundColor: AppColors.surfaceBlue,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppMetricTile(
                      icon: Icons.stars_rounded,
                      label: texts.home.stickerSummaryLabel,
                      value: stickerValue,
                      backgroundColor: AppColors.surfacePink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surfaceWarm,
                  borderRadius: AppRadius.card,
                  border: Border.all(color: AppColors.borderWarm),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          recentSummary,
                          style: textTheme.bodyLarge?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w700,
                            height: 1.34,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                    ],
                  ),
                ),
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
                Text(texts.activityHistory.additionalGoals(goals.length - 2)),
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
