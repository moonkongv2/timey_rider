import 'dart:async';
import 'package:flutter/material.dart';
import '../../app.dart' show effectiveConfigForPurchaseEntitlement;
import '../../app_mode.dart';
import '../../features/mealtime/mealtime_home.dart';
import '../../l10n/app_texts.dart';
import '../../models/active_activity_timer_session.dart';
import '../../screens/home_screen.dart';
import '../../screens/child_name_setup_screen.dart';
import '../../screens/onboarding_screen.dart';
import '../storage/sqlite_daily_services.dart';
import '../session/coordinated_services.dart';
import 'shared_app_controller.dart';

/// Real mode projection on the existing P1 home route. No timer coordinator or Navigator.
class SharedModeHome extends StatefulWidget {
  const SharedModeHome({
    super.key,
    required this.controller,
    required this.mode,
    required this.onSwitchMode,
  });
  final SharedAppController controller;
  final AppMode mode;
  final VoidCallback onSwitchMode;
  @override
  State<SharedModeHome> createState() => _SharedModeHomeState();
}

class _SharedModeHomeState extends State<SharedModeHome> {
  SqliteDailyServices? _daily;
  CoordinatedDailyStore? _activeStore;
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  void _initialize() => unawaited(
    widget.controller.initialize().then<void>((_) {}, onError: (Object _) {}),
  );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final owner = widget.controller;
      if (!owner.isReady) {
        return Scaffold(
          body: Center(
            child: owner.error == null
                ? const CircularProgressIndicator()
                : TextButton(
                    onPressed: _initialize,
                    child: Text(AppTexts.of(context).common.retry),
                  ),
          ),
        );
      }
      if (widget.mode == AppMode.mealtime) {
        return MealtimeHome(
          database: owner.database,
          sharedController: owner,
          onSwitchMode: widget.onSwitchMode,
        );
      }
      _daily ??= SqliteDailyServices(
        owner.database,
        avatarImages: owner.avatars,
      );
      if (!owner.hasSeenOnboarding) {
        return OnboardingScreen(onFinished: owner.finishOnboarding);
      }
      final raw = ActiveActivityTimerSession.decodeConfig(
        owner.modeConfig(AppMode.daily),
      );
      if (raw.childName.trim().isEmpty) {
        return ChildNameSetupScreen(
          onNameSaved: (name) => owner.saveProfile({
            ...owner.presentationProfile,
            'childName': name,
          }, baseline: owner.presentationProfile),
        );
      }
      return HomeScreen(
        config: effectiveConfigForPurchaseEntitlement(
          config: raw,
          entitlement: owner.purchases.state.entitlement,
        ),
        activityProgressService: owner.dailyProgress,
        activeSessionStore: _activeStore ??= CoordinatedDailyStore(
          owner.sessions,
        ),
        expireStaleSessions: false,
        recentTimerService: _daily!.recentTimer,
        savedTimerPresetService: _daily!.savedPresets,
        purchaseController: owner.purchases,
        purchaseState: owner.purchases.state,
        onSwitchMode: widget.onSwitchMode,
        onConfigChanged: (_) {},
      );
    },
  );
}
