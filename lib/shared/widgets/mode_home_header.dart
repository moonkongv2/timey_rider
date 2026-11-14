import 'package:flutter/material.dart';

import '../../app_mode.dart';

/// Callers own navigation; a home never searches for the root route itself.
class ModeHomeHeader extends StatelessWidget {
  const ModeHomeHeader({
    super.key,
    required this.mode,
    required this.onSwitchMode,
  });

  final AppMode mode;
  final VoidCallback onSwitchMode;

  static String title(AppMode mode) => switch (mode) {
    AppMode.mealtime => '식사 시간',
    AppMode.daily => '일상 활동',
  };

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(title(mode), style: Theme.of(context).textTheme.headlineSmall),
      TextButton.icon(
        key: const ValueKey('switchModeButton'),
        onPressed: onSwitchMode,
        icon: const Icon(Icons.swap_horiz),
        label: const Text('모드 변경'),
      ),
    ],
  );
}
