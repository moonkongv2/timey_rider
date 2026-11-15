import '../services/vehicle_pack_purchase_controller.dart';
import 'package:flutter/material.dart';
import '../screens/mode_selection_screen.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/profile/shared_mode_home.dart';
import 'mode_navigation_controller.dart';

/// Real unified root. The release gate lives at the application entry point.
/// The P1 fake harness remains available only through explicit test injection.
class UnifiedModeShell extends StatefulWidget {
  const UnifiedModeShell({super.key});
  @override
  State<UnifiedModeShell> createState() => _UnifiedModeShellState();
}

class _UnifiedModeShellState extends State<UnifiedModeShell> {
  ModeNavigationController? _navigation;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = SharedAppScope.of(context);
    _navigation ??= ModeNavigationController(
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
  );
  @override
  void dispose() {
    _navigation?.dispose();
    super.dispose();
  }
}
