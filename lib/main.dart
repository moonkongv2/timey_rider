import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'config/app_feature_flags.dart';
import 'models/activity_timer_config.dart';
import 'services/active_activity_timer_session_store.dart';
import 'services/iap_purchase_client.dart';
import 'services/local_activity_progress_service.dart';
import 'services/local_purchase_entitlement_store.dart';
import 'services/local_settings_service.dart';
import 'services/orientation_service.dart';
import 'services/vehicle_pack_purchase_controller.dart';

/// Resolve the unified entry before creating any Daily-only services.
TimeyRiderApp? unifiedAppForLaunch({
  required bool release,
  required TargetPlatform platform,
  required bool previewRequested,
}) {
  if (release) {
    return platform == TargetPlatform.android || platform == TargetPlatform.iOS
        ? TimeyRiderApp.production()
        : null;
  }
  if (!previewRequested) return null;
  return TimeyRiderApp(
    settingsService: LocalSettingsService(),
    activityProgressService: LocalActivityProgressService(),
    initialConfig: ActivityTimerConfig.defaults(),
    initialHasSeenOnboarding: false,
    enableUnificationPreview: true,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(const SystemOrientationService().lockPortrait());
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          focus: AudioContextConfigFocus.mixWithOthers,
        ).build(),
      );
    } catch (error) {
      debugPrint('Unable to configure audio mixing: $error');
    }
  }

  // CD-02 keeps the default release entry closed until cutover approval.
  final unified = kReleaseMode
      ? null
      : unifiedAppForLaunch(
          release: kReleaseMode,
          platform: defaultTargetPlatform,
          previewRequested: AppFeatureFlags.unificationPreviewRequested,
        );
  if (unified != null) {
    runApp(unified);
    return;
  }

  final settingsService = LocalSettingsService();
  final activityProgressService = LocalActivityProgressService();
  const purchaseEntitlementStore = LocalPurchaseEntitlementStore();
  final purchaseController = VehiclePackPurchaseController(
    purchaseClient: InAppPurchaseClient(),
    entitlementStore: purchaseEntitlementStore,
  );
  const activeSessionStore = ActiveActivityTimerSessionStore();
  final initialConfig = await settingsService.loadConfig();
  final initialPurchaseEntitlement = await purchaseController
      .loadCachedEntitlement();
  final initialHasSeenOnboarding = await settingsService.loadHasSeenOnboarding(
    childName: initialConfig.childName,
  );

  runApp(
    TimeyRiderApp(
      settingsService: settingsService,
      activityProgressService: activityProgressService,
      activeSessionStore: activeSessionStore,
      purchaseController: purchaseController,
      initialPurchaseEntitlement: initialPurchaseEntitlement,
      disposePurchaseController: true,
      initialConfig: initialConfig,
      initialHasSeenOnboarding: initialHasSeenOnboarding,
    ),
  );
}
