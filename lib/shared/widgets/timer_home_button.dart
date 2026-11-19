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

  static TextPainter _labelPainter(BuildContext context) => TextPainter(
    text: TextSpan(
      text: SessionTexts(context).home,
      style: Theme.of(context).textTheme.labelLarge?.merge(
        Theme.of(context).textButtonTheme.style?.textStyle?.resolve({}),
      ),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );

  static double preferredWidth(BuildContext context) {
    final painter = _labelPainter(context)..layout();
    final width = (painter.width + 64).clamp(
      112.0,
      MediaQuery.sizeOf(context).width * .75,
    );
    painter.dispose();
    return width;
  }

  static double preferredHeight(BuildContext context) {
    final painter = _labelPainter(context)
      ..layout(maxWidth: preferredWidth(context) - 56);
    final height = painter.height + 16;
    painter.dispose();
    return height < kToolbarHeight ? kToolbarHeight : height;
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
            child: CircularProgressIndicator(
              color: AppColors.brown700,
              strokeWidth: 2,
            ),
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
