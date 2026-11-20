import 'package:flutter/material.dart';

import '../../app_mode.dart';
import '../../l10n/app_texts.dart';
import '../../theme/app_colors.dart';

const _dailyLogoAssetPath = 'assets/images/timey_rider_logo.webp';
const _mealtimeLogoAssetPath = 'assets/images/yamyam_logo_eng.webp';

class ModeBrandHeader extends StatefulWidget {
  const ModeBrandHeader({
    super.key,
    this.mode = AppMode.daily,
    this.onSettings,
    this.enabled = true,
  });

  final AppMode mode;
  final VoidCallback? onSettings;
  final bool enabled;

  @override
  State<ModeBrandHeader> createState() => _ModeBrandHeaderState();
}

class _ModeBrandHeaderState extends State<ModeBrandHeader> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Warm both logos from the selector before either mode is opened.
    for (final asset in const [_dailyLogoAssetPath, _mealtimeLogoAssetPath]) {
      precacheImage(AssetImage(asset), context);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 86,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SizedBox(
          key: const ValueKey('unifiedHomeLogo'),
          width: 126,
          height: 86,
          child: ClipRect(
            // Compensate for the padding inside the original Yamyam asset.
            child: Transform.translate(
              offset: widget.mode == AppMode.mealtime
                  ? const Offset(5, 4)
                  : Offset.zero,
              child: Transform.scale(
                scale: widget.mode == AppMode.mealtime ? 1.65 : 1,
                child: Image.asset(
                  widget.mode == AppMode.mealtime
                      ? _mealtimeLogoAssetPath
                      : _dailyLogoAssetPath,
                  width: 126,
                  height: 86,
                  fit: BoxFit.contain,
                  semanticLabel: widget.mode == AppMode.mealtime
                      ? 'Yamyam Rider'
                      : 'Timey Rider',
                ),
              ),
            ),
          ),
        ),
        if (widget.onSettings != null)
          IconButton(
            key: const ValueKey('modeSettingsButton'),
            onPressed: widget.enabled ? widget.onSettings : null,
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
