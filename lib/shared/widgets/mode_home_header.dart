import 'package:flutter/material.dart';

import '../../app_mode.dart';
import '../profile/shared_app_scope.dart';
import '../../services/vehicle_pack_purchase_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../session/session_texts.dart';
import 'mode_brand_header.dart';

/// Callers own navigation; a home never searches for the root route itself.
class ModeHomeHeader extends StatelessWidget {
  const ModeHomeHeader({
    super.key,
    required this.mode,
    required this.onSwitchMode,
    this.onSettings,
  });

  final AppMode mode;
  final VoidCallback onSwitchMode;
  final VoidCallback? onSettings;

  static String title(AppMode mode) => switch (mode) {
    AppMode.mealtime => '식사 시간',
    AppMode.daily => '일상 활동',
  };

  @override
  Widget build(BuildContext context) {
    final owner = SharedAppScope.maybeOf(context);
    final blocked =
        owner != null &&
        (!owner.isReady ||
            owner.purchases.state.status ==
                VehiclePackPurchaseStatus.purchaseInProgress);
    final texts = SessionTexts(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    Widget segment(AppMode target) {
      final selected = mode == target;
      return Semantics(
        key: ValueKey('modeSegment_${target.name}'),
        selected: selected,
        child: TextButton(
          key: selected ? null : const ValueKey('switchModeButton'),
          onPressed: blocked
              ? null
              : selected
              ? () {}
              : onSwitchMode,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brown900,
            disabledForegroundColor: AppColors.brown500,
            backgroundColor: selected ? AppColors.surfaceWarm : null,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: selected ? AppColors.brown700 : AppColors.transparent,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                target == AppMode.mealtime
                    ? 'assets/mealtime/images/ingredients/egg.webp'
                    : 'assets/images/markers/footprints.webp',
                width: 23,
                height: 23,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  texts.modeTitle(target),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 7),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.orangeDeep,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: 5),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModeBrandHeader(onSettings: onSettings, enabled: !blocked),
        SizedBox(height: wide ? AppSpacing.xxl : AppSpacing.lg),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            key: const ValueKey('modeSegmentedControl'),
            padding: const EdgeInsets.all(AppSpacing.xs),
            decoration: BoxDecoration(
              color: AppColors.creamDark,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (MediaQuery.textScalerOf(context).scale(15) >= 22.5) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      segment(AppMode.mealtime),
                      const SizedBox(height: AppSpacing.xs),
                      segment(AppMode.daily),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: segment(AppMode.mealtime)),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(child: segment(AppMode.daily)),
                  ],
                );
              },
            ),
          ),
        ),
        SizedBox(height: wide ? 26 : AppSpacing.xl),
        Text(
          texts.modeTitle(mode),
          style: TextStyle(
            fontSize: wide ? 28 : 23,
            fontWeight: FontWeight.w800,
            height: 1.3,
            color: AppColors.brown900,
          ),
        ),
        if (mode == AppMode.mealtime) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: const ValueKey('mealtimeSubBrand'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.yellow,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: const Text(
              '얌얌 · Yamyam',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.brown500,
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          mode == AppMode.mealtime
              ? texts.text(
                  '식재료를 고르고 나만의 코스를 달려요.',
                  'Choose ingredients and enjoy your own course.',
                  '食材を選んで、自分だけのコースへ。',
                  'Escolha ingredientes e aproveite seu percurso.',
                  'Elige ingredientes y disfruta de tu recorrido.',
                )
              : texts.text(
                  '양치부터 독서까지, 나만의 속도로.',
                  'From brushing to reading, at your own pace.',
                  '歯みがきから読書まで、自分のペースで。',
                  'Da escovação à leitura, no seu ritmo.',
                  'Del cepillado a la lectura, a tu ritmo.',
                ),
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.brown700,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
