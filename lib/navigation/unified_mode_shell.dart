import '../services/vehicle_pack_purchase_controller.dart';
import 'package:flutter/material.dart';
import '../screens/mode_selection_screen.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/profile/shared_app_controller.dart';
import '../shared/profile/shared_mode_home.dart';
import 'mode_navigation_controller.dart';
import '../app_mode.dart';
import '../l10n/app_texts.dart';
import '../models/active_activity_timer_session.dart';
import '../features/mealtime/models/active_meal_timer_session.dart';
import '../screens/settings_screen.dart' as daily;
import '../features/mealtime/screens/settings_screen.dart' as meal;
import '../shared/l10n/mode_texts.dart';

/// Real unified root. The release gate lives at the application entry point.
/// The P1 fake harness remains available only through explicit test injection.
class UnifiedModeShell extends StatefulWidget {
  const UnifiedModeShell({super.key});
  @override
  State<UnifiedModeShell> createState() => _UnifiedModeShellState();
}

class _UnifiedModeShellState extends State<UnifiedModeShell> {
  ModeNavigationController? _navigation;
  SharedAppController? _navigationOwner;
  bool _settingsInFlight = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = SharedAppScope.of(context);
    if (identical(owner, _navigationOwner)) return;
    _unbindNavigation();
    _navigationOwner = owner;
    _navigation = ModeNavigationController(
      navigator: Navigator.of(context),
      canNavigate: () =>
          !owner.isReady ||
          owner.purchases.state.status !=
              VehiclePackPurchaseStatus.purchaseInProgress,
      homeBuilder: (mode, onSwitchMode) => SharedModeHome(
        controller: owner,
        mode: mode,
        onSwitchMode: onSwitchMode,
      ),
    );
    owner.navigation = _navigation;
  }

  @override
  Widget build(BuildContext context) => ModeSelectionScreen(
    onModeSelected: (mode) => _navigation!.selectMode(mode),
    onSettings: _openSettings,
  );

  Future<void> _openSettings() async {
    final owner = SharedAppScope.read(context)!;
    bool canOpen() =>
        mounted &&
        owner.isReady &&
        owner.purchases.state.status !=
            VehiclePackPurchaseStatus.purchaseInProgress;
    if (_settingsInFlight ||
        !canOpen() ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _settingsInFlight = true;
    try {
      final mode = await showModalBottomSheet<AppMode>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in AppMode.values)
                ListTile(
                  key: ValueKey('modeSettings_${mode.name}'),
                  title: Text(
                    AppTexts.of(
                      sheet,
                    ).mode.settingsTitle(ModeTexts.of(sheet).title(mode)),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(sheet, mode),
                ),
            ],
          ),
        ),
      );
      if (!mounted ||
          !canOpen() ||
          mode == null ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => mode == AppMode.daily
              ? daily.SettingsScreen(
                  config: ActiveActivityTimerSession.decodeConfig(
                    owner.modeConfig(mode),
                  ),
                  purchaseController: owner.purchases,
                  purchaseState: owner.purchases.state,
                  onConfigChanged: (_) {},
                )
              : meal.SettingsScreen(
                  config: ActiveMealTimerSession.decodeConfig(
                    owner.modeConfig(mode),
                  ),
                  onConfigChanged: (_) {},
                ),
        ),
      );
    } finally {
      _settingsInFlight = false;
    }
  }

  void _unbindNavigation() {
    final owner = _navigationOwner;
    if (owner != null && identical(owner.navigation, _navigation)) {
      owner.navigation = null;
    }
    _navigation?.dispose();
  }

  @override
  void dispose() {
    _unbindNavigation();
    super.dispose();
  }
}
