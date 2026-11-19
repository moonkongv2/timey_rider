import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import '../../theme/app_colors.dart';

class ModeBrandHeader extends StatelessWidget {
  const ModeBrandHeader({super.key, this.onSettings, this.enabled = true});

  final VoidCallback? onSettings;
  final bool enabled;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 86,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Image.asset(
          'assets/images/timey_rider_logo.webp',
          key: const ValueKey('unifiedHomeLogo'),
          width: 126,
          height: 86,
          fit: BoxFit.contain,
          semanticLabel: 'Timey Rider',
        ),
        if (onSettings != null)
          IconButton(
            key: const ValueKey('modeSettingsButton'),
            onPressed: enabled ? onSettings : null,
            tooltip: AppTexts.of(context).common.settings,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.white,
              fixedSize: const Size(48, 48),
              side: const BorderSide(color: AppColors.borderSoft),
            ),
            icon: Image.asset(
              'assets/images/icon_setting_rgba.webp',
              width: 34,
              height: 34,
              excludeFromSemantics: true,
            ),
          ),
      ],
    ),
  );
}
