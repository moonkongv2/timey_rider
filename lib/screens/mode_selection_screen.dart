import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../shared/widgets/mode_home_header.dart';
import '../theme/app_spacing.dart';

class ModeSelectionScreen extends StatelessWidget {
  const ModeSelectionScreen({super.key, required this.onModeSelected});

  final ValueChanged<AppMode> onModeSelected;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('modeSelectionScreen'),
    appBar: AppBar(title: const Text('Timey Rider')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          Text(
            '오늘은 어떤 시간을 함께할까요?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          for (final mode in AppMode.values)
            Card(
              child: ListTile(
                key: ValueKey('selectMode_${mode.name}'),
                leading: Icon(
                  mode == AppMode.mealtime
                      ? Icons.restaurant
                      : Icons.directions_car,
                ),
                title: Text(ModeHomeHeader.title(mode)),
                subtitle: Text(
                  mode == AppMode.mealtime
                      ? '식재료를 고르고 즐겁게 식사해요.'
                      : '양치, 정리, 독서와 놀이 시간을 함께해요.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onModeSelected(mode),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          const Text('개발용 미리보기 · 실제 타이머와 저장 기능은 연결되지 않았어요.'),
        ],
      ),
    ),
  );
}
