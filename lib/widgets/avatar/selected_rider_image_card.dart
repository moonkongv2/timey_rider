import 'dart:io';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';

class SelectedRiderImageCard extends StatelessWidget {
  const SelectedRiderImageCard({
    super.key,
    required this.imagePath,
    required this.imageLabel,
    required this.actionLabel,
    required this.guideLabel,
    required this.onChooseAgain,
    required this.onShowGuide,
  });

  final String imagePath;
  final String imageLabel;
  final String actionLabel;
  final String guideLabel;
  final VoidCallback? onChooseAgain;
  final VoidCallback onShowGuide;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceWarm,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.76),
                borderRadius: AppRadius.compactCard,
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Image.file(
                File(imagePath),
                key: const ValueKey('pendingAvatarImagePreview'),
                width: 72,
                height: 72,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.square(dimension: 72),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    imageLabel,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textStrong,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  FilledButton.icon(
                    onPressed: onChooseAgain,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(actionLabel),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const ValueKey('avatarUploadGuideButton'),
              onPressed: onShowGuide,
              icon: const Icon(Icons.info_outline_rounded),
              color: AppColors.primary,
              tooltip: guideLabel,
            ),
          ],
        ),
      ),
    );
  }
}
