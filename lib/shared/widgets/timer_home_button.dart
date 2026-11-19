import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../session/session_texts.dart';

/// An unscaled navigation target. The caller retains the safe exit command.
class TimerHomeButton extends StatelessWidget {
  const TimerHomeButton({
    super.key,
    required this.onPressed,
    this.busy = false,
  });

  final VoidCallback onPressed;
  final bool busy;

  static double preferredWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: SessionTexts(context).home,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width + 64;
    painter.dispose();
    return width < 112 ? 112 : width;
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('timerHomeButton'),
    onPressed: busy ? null : onPressed,
    style: TextButton.styleFrom(
      foregroundColor: AppColors.brown900,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    icon: busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.arrow_back_rounded, size: 24),
    label: Text(
      SessionTexts(context).home,
      semanticsLabel: busy
          ? SessionTexts(context).wait
          : SessionTexts(context).homeSemantics,
    ),
  );
}
