import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../navigation/mode_navigation_controller.dart';
import '../screens/child_name_setup_screen.dart';
import '../screens/mode_selection_screen.dart';
import '../screens/onboarding_screen.dart';
import '../shared/widgets/mode_home_header.dart';
import '../theme/app_spacing.dart';
import 'fake_mode_shell_service.dart';

/// Development-only P1 harness inside the existing app's single Navigator.
class UnificationPreview extends StatefulWidget {
  const UnificationPreview({super.key, this.service, this.mealtimeBuilder});

  final FakeModeShellService? service;

  /// Test/custom host injection keeps P1's fake flow independent of storage.
  final Widget Function(VoidCallback onSwitchMode)? mealtimeBuilder;

  @override
  State<UnificationPreview> createState() => _UnificationPreviewState();
}

class _UnificationPreviewState extends State<UnificationPreview> {
  late final FakeModeShellService _service =
      widget.service ?? FakeModeShellService();
  late final bool _ownsService = widget.service == null;
  ModeNavigationController? _navigation;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigation ??= ModeNavigationController(
      navigator: Navigator.of(context),
      homeBuilder: (mode, onSwitchMode) => AnimatedBuilder(
        animation: _service,
        builder: (context, _) {
          if (mode == AppMode.mealtime && widget.mealtimeBuilder != null) {
            return widget.mealtimeBuilder!.call(onSwitchMode);
          }
          if (!_service.hasSeenOnboarding) {
            return OnboardingScreen(onFinished: _service.finishOnboarding);
          }
          if (_service.childName.isEmpty) {
            return ChildNameSetupScreen(onNameSaved: _service.saveChildName);
          }
          return Scaffold(
            key: ValueKey('previewHome_${mode.name}'),
            appBar: AppBar(title: const Text('Timey Rider · 개발용 미리보기')),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                children: [
                  ModeHomeHeader(mode: mode, onSwitchMode: onSwitchMode),
                  Text('${_service.childName}의 ${ModeHomeHeader.title(mode)}'),
                  const SizedBox(height: AppSpacing.lg),
                  const Text('화면 이동을 확인하는 임시 홈이에요.'),
                  const Text('실제 타이머·보상·구매·저장은 연결되지 않았어요.'),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton(
                    key: const ValueKey('previewResultButton'),
                    onPressed: () => _showResult(mode),
                    child: const Text('결과 화면 이동 확인'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showResult(AppMode mode) {
    _navigation!.showResult(
      mode,
      (onHome) => Scaffold(
        key: ValueKey('previewResult_${mode.name}'),
        appBar: AppBar(title: Text('${ModeHomeHeader.title(mode)} 결과 미리보기')),
        body: Center(
          child: FilledButton(
            key: const ValueKey('previewResultHomeButton'),
            onPressed: onHome,
            child: const Text('홈으로'),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _navigation?.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ModeSelectionScreen(
    onModeSelected: (mode) => _navigation!.selectMode(mode),
  );
}
