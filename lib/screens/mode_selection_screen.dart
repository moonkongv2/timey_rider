import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../services/vehicle_pack_purchase_controller.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/l10n/mode_texts.dart';
import '../shared/session/session_recovery_notice.dart';
import '../shared/widgets/mode_brand_header.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class ModeSelectionScreen extends StatelessWidget {
  const ModeSelectionScreen({
    super.key,
    required this.onModeSelected,
    this.onSettings,
  });

  final ValueChanged<AppMode> onModeSelected;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final texts = ModeTexts.of(context);
    final owner = SharedAppScope.maybeOf(context);
    final enabled =
        owner == null ||
        (owner.isReady &&
            owner.purchases.state.status !=
                VehiclePackPurchaseStatus.purchaseInProgress);
    return Scaffold(
      key: const ValueKey('modeSelectionScreen'),
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inset = constraints.maxWidth > 760
                ? (constraints.maxWidth - 720) / 2
                : constraints.maxWidth < 360
                ? AppSpacing.lg
                : AppSpacing.xl;
            final wide =
                constraints.maxWidth - inset * 2 >= 680 &&
                MediaQuery.textScalerOf(context).scale(16) < 24;
            final cards = [
              for (final mode in AppMode.values)
                _ModeEntryCard(
                  mode: mode,
                  wide: wide,
                  onTap: enabled ? () => onModeSelected(mode) : null,
                ),
            ];
            return ListView(
              padding: EdgeInsets.fromLTRB(inset, wide ? 20 : 8, inset, 38),
              children: [
                ModeBrandHeader(onSettings: onSettings, enabled: enabled),
                SizedBox(height: wide ? 32 : 16),
                Text(
                  texts.selectorTitle,
                  style: TextStyle(
                    fontSize: wide ? 32 : 27,
                    fontWeight: FontWeight.w900,
                    height: 1.28,
                    letterSpacing: -.8,
                    color: AppColors.brown900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  texts.selectorSubtitle,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppColors.brown700,
                  ),
                ),
                SizedBox(height: wide ? 28 : 20),
                if (owner != null && !owner.isReady && owner.error != null)
                  SessionRecoveryNotice(
                    key: const ValueKey('sessionInitializationRetry'),
                    onRetry: owner.initialize,
                  ),
                if (owner != null && owner.isReady)
                  ListenableBuilder(
                    listenable: owner.sessions,
                    builder: (context, _) =>
                        owner.sessions.needsUnscopedRecovery
                        ? SessionRecoveryNotice(
                            key: const ValueKey('sessionUnscopedRecoveryRetry'),
                            onRetry: owner.sessions.retryRecovery,
                          )
                        : const SizedBox.shrink(),
                  ),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 24),
                      Expanded(child: cards[1]),
                    ],
                  )
                else ...[
                  cards[0],
                  const SizedBox(height: 16),
                  cards[1],
                ],
                const SizedBox(height: 18),
                Text(
                  texts.selectorFootnote,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.brown500,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ModeEntryCard extends StatelessWidget {
  const _ModeEntryCard({required this.mode, required this.wide, this.onTap});
  final AppMode mode;
  final bool wide;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = ModeTexts.of(context);
    final meal = mode == AppMode.mealtime;
    final large = MediaQuery.textScalerOf(context).scale(16) >= 24;
    final description = texts.description(mode);
    final action = texts.entryAction(mode);
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          texts.title(mode),
          style: TextStyle(
            fontSize: wide ? 27 : 23,
            fontWeight: FontWeight.w800,
            height: 1.3,
            color: AppColors.brown900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.brown700,
          ),
        ),
      ],
    );
    final art = SizedBox(
      width: wide ? double.infinity : 126,
      height: wide ? 166 : 110,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: wide ? 160 : 104,
            height: wide ? 160 : 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.white.withValues(alpha: .5),
            ),
          ),
          if (meal) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/mealtime/images/ingredient_markers.webp',
                width: wide ? 230 : 126,
                height: wide ? 148 : 100,
                fit: BoxFit.cover,
              ),
            ),
            Positioned(
              left: 4,
              bottom: 0,
              child: Image.asset(
                'assets/mealtime/images/ingredients/egg.webp',
                width: 32,
                height: 32,
              ),
            ),
          ] else
            Image.asset(
              'assets/images/vehicle_bus.webp',
              width: wide ? 220 : 126,
              height: wide ? 166 : 110,
              fit: BoxFit.contain,
            ),
        ],
      ),
    );
    return Semantics(
      key: ValueKey('selectMode_${mode.name}'),
      button: true,
      enabled: onTap != null,
      label: texts.entrySemantics(mode),
      onTap: onTap,
      child: Material(
        color: meal ? AppColors.yellow : AppColors.sky,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.borderSoft),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          excludeFromSemantics: true,
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.all(wide ? 24 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide) ...[
                    art,
                    const SizedBox(height: 20),
                    copy,
                  ] else if (large) ...[
                    copy,
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerRight, child: art),
                  ] else
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 110),
                      child: Row(
                        children: [
                          Expanded(child: copy),
                          const SizedBox(width: 8),
                          art,
                        ],
                      ),
                    ),
                  SizedBox(height: wide ? 24 : 12),
                  Container(
                    key: ValueKey('modeEntryAction_${mode.name}'),
                    constraints: BoxConstraints(minHeight: wide ? 56 : 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: meal
                          ? AppColors.buttonPrimary
                          : AppColors.brown900,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: meal ? AppColors.borderSoft : AppColors.brown700,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            action,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: meal
                                  ? AppColors.onButtonPrimary
                                  : AppColors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 24,
                          color: meal
                              ? AppColors.onButtonPrimary
                              : AppColors.white,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
