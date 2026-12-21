import 'navigation/unified_mode_shell.dart';
import 'shared/session/session_alarm_notice.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'catalogs/vehicle_catalog.dart';
import 'catalogs/vehicle_unlock_catalog.dart';
import 'config/app_feature_flags.dart';
import 'development/fake_mode_shell_service.dart';
import 'development/unification_preview.dart';
import 'l10n/app_texts.dart';
import 'models/activity_timer_config.dart';
import 'models/purchase_entitlement.dart';
import 'navigation/app_route_observer.dart';
import 'screens/child_name_setup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'services/active_activity_timer_session_store.dart';
import 'services/local_activity_progress_service.dart';
import 'services/local_settings_service.dart';
import 'services/vehicle_pack_purchase_controller.dart';
import 'theme/app_theme.dart';
import 'package:path_provider/path_provider.dart';
import 'features/mealtime/mealtime_access.dart';
import 'shared/profile/shared_app_controller.dart';
import 'shared/profile/shared_app_scope.dart';
import 'shared/profile/shared_purchase_status.dart';
import 'shared/storage/local_state_database.dart';
import 'widgets/purchase/parent_gate_sheet.dart';
import 'widgets/purchase/vehicle_pack_info_sheet.dart';
import 'widgets/purchase/vehicle_pack_purchase_sheet.dart';

class TimeyRiderApp extends StatefulWidget {
  const TimeyRiderApp({
    super.key,
    required LocalSettingsService this.settingsService,
    required LocalActivityProgressService this.activityProgressService,
    required this.initialConfig,
    required this.initialHasSeenOnboarding,
    ActiveActivityTimerSessionStore this.activeSessionStore =
        const ActiveActivityTimerSessionStore(),
    this.purchaseController,
    this.initialPurchaseEntitlement = const PurchaseEntitlement.locked(),
    this.disposePurchaseController = false,
    this.showSplashOnStart = true,
    this.enableUnificationPreview = AppFeatureFlags.unificationPreviewAvailable,
    this.previewService,
    this.sharedController,
  }) : _production = false;

  // The production shell owns its database, sessions and single store listener.
  TimeyRiderApp.production()
    : _production = true,
      settingsService = null,
      activityProgressService = null,
      initialConfig = ActivityTimerConfig.defaults(),
      initialHasSeenOnboarding = false,
      activeSessionStore = null,
      purchaseController = null,
      initialPurchaseEntitlement = const PurchaseEntitlement.locked(),
      disposePurchaseController = false,
      showSplashOnStart = true,
      enableUnificationPreview = false,
      previewService = null,
      sharedController = null,
      super(key: const ValueKey('production'));

  final bool _production;
  final LocalSettingsService? settingsService;
  final LocalActivityProgressService? activityProgressService;
  final ActivityTimerConfig initialConfig;
  final bool initialHasSeenOnboarding;
  final ActiveActivityTimerSessionStore? activeSessionStore;
  final VehiclePackPurchaseController? purchaseController;
  final PurchaseEntitlement initialPurchaseEntitlement;
  final bool disposePurchaseController;
  final bool showSplashOnStart;
  final bool enableUnificationPreview;
  final FakeModeShellService? previewService;
  final SharedAppController? sharedController;

  @override
  State<TimeyRiderApp> createState() => _TimeyRiderAppState();
}

class _TimeyRiderAppState extends State<TimeyRiderApp>
    with WidgetsBindingObserver {
  late ActivityTimerConfig _config = widget.initialConfig;
  late VehiclePackPurchaseState _purchaseState =
      (widget.purchaseController?.state ??
              const VehiclePackPurchaseState.initial())
          .copyWith(entitlement: widget.initialPurchaseEntitlement);
  late bool _showSplash = widget.showSplashOnStart;
  late bool _hasSeenOnboarding = widget.initialHasSeenOnboarding;
  VehiclePackPurchaseController? _purchaseController;
  SharedAppController? _sharedController;
  final _navigatorKey = GlobalKey<NavigatorState>();

  bool get _usingUnificationPreview =>
      !kReleaseMode && widget.enableUnificationPreview;
  bool get _usingSharedShell =>
      widget._production ||
      _usingUnificationPreview &&
          (widget.sharedController != null ||
              (widget.previewService == null &&
                  AppFeatureFlags.unificationPreviewAvailable));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_usingSharedShell) {
      assert(
        widget.purchaseController == null,
        'The unified root owns the only purchase controller.',
      );
      _sharedController =
          widget.sharedController ??
          SharedAppController(
            openDatabase: LocalStateDatabase.open,
            documentsDirectory: getApplicationDocumentsDirectory,
            ownsDatabase: true,
          );
      _sharedController!.setForeground(
        WidgetsBinding.instance.lifecycleState == null ||
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      );
      unawaited(_sharedController!.initialize().catchError((Object _) {}));
    }
    _purchaseController = _usingSharedShell || _usingUnificationPreview
        ? null
        : widget.purchaseController;
    _purchaseController?.addListener(_handlePurchaseStateChanged);
    unawaited(_purchaseController?.recoverPurchases());
  }

  @override
  void didUpdateWidget(covariant TimeyRiderApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_usingSharedShell &&
        !_usingUnificationPreview &&
        oldWidget.purchaseController != widget.purchaseController) {
      oldWidget.purchaseController?.removeListener(_handlePurchaseStateChanged);
      _purchaseController = widget.purchaseController;
      _purchaseController?.addListener(_handlePurchaseStateChanged);
      unawaited(_purchaseController?.recoverPurchases());
      final purchaseController = _purchaseController;
      if (purchaseController != null) {
        _purchaseState = purchaseController.state;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _sharedController?.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      unawaited(_purchaseController?.recoverPurchases());
      final shared = _sharedController;
      if (shared?.isReady ?? false) {
        unawaited(shared!.purchases.recoverPurchases());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _purchaseController?.removeListener(_handlePurchaseStateChanged);
    if (widget.sharedController == null) _sharedController?.dispose();
    if (widget.disposePurchaseController) {
      _purchaseController?.dispose();
    }
    super.dispose();
  }

  void _handlePurchaseStateChanged() {
    final purchaseController = _purchaseController;
    if (purchaseController == null) {
      return;
    }
    setState(() => _purchaseState = purchaseController.state);
  }

  Future<void> _saveConfig(ActivityTimerConfig config) async {
    final configForSaving = _configForSaving(config);
    setState(() => _config = configForSaving);
    await widget.settingsService!.saveConfig(configForSaving);
  }

  void _finishSplash() {
    if (!_showSplash) {
      return;
    }
    setState(() => _showSplash = false);
  }

  bool get _hasChildName => _config.childName.trim().isNotEmpty;

  Future<void> _finishOnboarding() async {
    await widget.settingsService!.saveHasSeenOnboarding(true);
    if (mounted && !_hasSeenOnboarding) {
      setState(() => _hasSeenOnboarding = true);
    }
  }

  Future<void> _saveChildName(String name) async {
    final config = _configForSaving(_config.copyWith(childName: name.trim()));
    await widget.settingsService!.saveConfig(config);
    if (mounted) setState(() => _config = config);
  }

  ActivityTimerConfig get _effectiveConfig {
    return effectiveConfigForPurchaseEntitlement(
      config: _config,
      entitlement: _purchaseState.entitlement,
    );
  }

  ActivityTimerConfig _configForSaving(ActivityTimerConfig config) {
    return configForSavingPurchaseEntitlementFallback(
      currentConfig: _config,
      incomingConfig: config,
      entitlement: _purchaseState.entitlement,
    );
  }

  Future<void> _sharedPurchase(String vehicleId) async {
    final shared = _sharedController!;
    final context = _navigatorKey.currentState?.overlay?.context;
    if (context == null || !shared.isReady) return;
    if (!await showVehiclePackInfoSheet(context, vehicleId: vehicleId) ||
        !context.mounted) {
      return;
    }
    if (!await showParentGateSheet(context) || !context.mounted) return;
    await showVehiclePackPurchaseSheet(
      context,
      controller: shared.purchases,
      vehicleId: vehicleId,
    );
  }

  Future<void> _sharedRestore() async {
    final shared = _sharedController!;
    final context = _navigatorKey.currentState?.overlay?.context;
    if (context == null || !shared.isReady) return;
    if (!await showParentGateSheet(context) || !context.mounted) return;
    final result = await shared.purchases.restoreVehiclePack();
    if (!context.mounted) return;
    final message = vehiclePackRestoreMessage(
      AppTexts.of(context).purchase,
      result,
    );
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      builder: _sharedController == null
          ? null
          : (context, child) => AnimatedBuilder(
              animation: _sharedController!,
              child: child,
              builder: (context, navigator) {
                final shared = _sharedController!;
                return SharedAppScope(
                  controller: shared,
                  child: MealtimeAccess(
                    entitlement: shared.isReady
                        ? shared.purchases.state.entitlement
                        : const PurchaseEntitlement.locked(),
                    purchaseState: shared.isReady
                        ? shared.purchases.state
                        : null,
                    onPurchase: shared.isReady ? _sharedPurchase : null,
                    onRestore: shared.isReady ? _sharedRestore : null,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        navigator!,
                        if (shared.isReady)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: SessionAlarmNotice(owner: shared.sessions),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppTexts.of(context).common.appTitle,
      supportedLocales: AppTexts.supportedLocales,
      navigatorObservers: [appRouteObserver],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: _showSplash
          ? SplashScreen(onFinished: _finishSplash)
          : _usingSharedShell
          ? const UnifiedModeShell()
          : _usingUnificationPreview
          ? UnificationPreview(service: widget.previewService)
          : !_hasSeenOnboarding
          ? OnboardingScreen(onFinished: _finishOnboarding)
          : _hasChildName
          ? HomeScreen(
              config: _effectiveConfig,
              activityProgressService: widget.activityProgressService!,
              activeSessionStore: widget.activeSessionStore!,
              purchaseController: widget.purchaseController,
              purchaseState: _purchaseState,
              onConfigChanged: _saveConfig,
            )
          : ChildNameSetupScreen(onNameSaved: _saveChildName),
    );
  }
}

ActivityTimerConfig effectiveConfigForPurchaseEntitlement({
  required ActivityTimerConfig config,
  required PurchaseEntitlement entitlement,
}) {
  final fallbackVehicleId = fallbackVehicleIdForPurchaseEntitlement(
    config: config,
    entitlement: entitlement,
  );
  if (fallbackVehicleId == null) {
    return config;
  }
  return config.copyWith(vehicleId: fallbackVehicleId);
}

ActivityTimerConfig configForSavingPurchaseEntitlementFallback({
  required ActivityTimerConfig currentConfig,
  required ActivityTimerConfig incomingConfig,
  required PurchaseEntitlement entitlement,
}) {
  final fallbackVehicleId = fallbackVehicleIdForPurchaseEntitlement(
    config: currentConfig,
    entitlement: entitlement,
  );
  if (fallbackVehicleId != null &&
      incomingConfig.vehicleId == fallbackVehicleId) {
    return incomingConfig.copyWith(vehicleId: currentConfig.vehicleId);
  }
  return incomingConfig;
}

String? fallbackVehicleIdForPurchaseEntitlement({
  required ActivityTimerConfig config,
  required PurchaseEntitlement entitlement,
}) {
  final vehicleId = config.vehicleId;
  if (VehicleUnlockCatalog.isVehicleUnlocked(vehicleId, entitlement)) {
    return null;
  }
  return VehicleCatalog.motorcycle.id;
}
