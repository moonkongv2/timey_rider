import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../services/vehicle_pack_purchase_controller.dart';
import '../shared/profile/shared_app_scope.dart';
import '../shared/session/session_texts.dart';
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
    final texts = SessionTexts(context);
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
                  texts.text(
                    '오늘은 어떤 시간을\n함께할까요?',
                    'What shall we\nride through today?',
                    '今日はどんな時間を\n一緒に過ごそう？',
                    'O que vamos fazer\njuntos hoje?',
                    '¿Qué hacemos\njuntos hoy?',
                  ),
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
                  texts.text(
                    '작은 일상도, 즐거운 한 번의 라이딩으로.',
                    'A little adventure in every routine.',
                    'いつもの時間を、楽しいライドに。',
                    'Uma pequena aventura em cada rotina.',
                    'Una pequeña aventura en cada rutina.',
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppColors.brown700,
                  ),
                ),
                SizedBox(height: wide ? 28 : 20),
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
                  texts.text(
                    '어떤 모드든, 나의 라이더와 함께해요.',
                    'Your rider comes with you in either mode.',
                    'どちらのモードも、いつものライダーと。',
                    'Seu piloto acompanha você nos dois modos.',
                    'Tu piloto te acompaña en los dos modos.',
                  ),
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
    final texts = SessionTexts(context);
    final meal = mode == AppMode.mealtime;
    final large = MediaQuery.textScalerOf(context).scale(16) >= 24;
    final description = meal
        ? texts.text(
            '식재료를 고르고\n즐겁게 식사해요.',
            'Choose ingredients.\nEnjoy mealtime together.',
            '食材を選んで、\n楽しくごはんを食べよう。',
            'Escolha os ingredientes\ne aproveite a refeição.',
            'Elige ingredientes y\ndisfruta de la comida.',
          )
        : texts.text(
            '양치, 정리, 독서와 놀이를\n함께해요.',
            'Make brushing, tidying,\nreading and play a ride.',
            '歯みがき、お片づけ、\n読書や遊びのおともに。',
            'Companhia para escovar\nos dentes, ler, brincar e arrumar.',
            'Acompaña el cepillado,\nel orden, la lectura y el juego.',
          );
    final action = meal
        ? texts.text(
            '식사 시간 시작하기',
            'Start Mealtime',
            '食事の時間を始める',
            'Começar a hora da refeição',
            'Empezar la hora de comer',
          )
        : texts.text(
            '일상 활동 시작하기',
            'Start Daily Activities',
            '毎日の活動を始める',
            'Começar as atividades diárias',
            'Empezar actividades diarias',
          );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          texts.modeTitle(mode),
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
      label: '${texts.modeTitle(mode)}. $description. $action',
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
                      color: meal ? AppColors.orangeDeep : AppColors.brown900,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.brown700),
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
                                  ? AppColors.brown900
                                  : AppColors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 24,
                          color: meal ? AppColors.brown900 : AppColors.white,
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
