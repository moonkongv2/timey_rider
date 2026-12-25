import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';

class AvatarSetupLayout {
  AvatarSetupLayout.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final safeInsets = MediaQuery.paddingOf(context);
    final width = size.width - safeInsets.horizontal;
    isExpanded = width >= 600;
    final horizontalPadding = isExpanded
        ? ((width - 680) / 2).clamp(AppSpacing.xl, double.infinity)
        : AppSpacing.xl;
    padding = EdgeInsets.fromLTRB(
      horizontalPadding,
      AppSpacing.md,
      horizontalPadding,
      AppSpacing.xxl,
    );
    previewSize = isExpanded
        ? ((size.height - safeInsets.vertical) * 0.30).clamp(280.0, 320.0)
        : 220.0;
  }

  late final bool isExpanded;
  late final EdgeInsets padding;
  late final double previewSize;
}
