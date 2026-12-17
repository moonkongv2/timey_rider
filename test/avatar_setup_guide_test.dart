import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/avatar_setup_screen.dart';

void main() {
  testWidgets(
    'Custom avatar guide recommends AI first and keeps the prompt available',
    (tester) async {
      final customConfig = ActivityTimerConfig.defaults().copyWith(
        avatarMode: AvatarImageMode.custom,
        customAvatarImagePath: 'assets/images/jy_the_rider.webp',
        customAvatarVehicleId: 'motorcycle',
      );

      await _pumpAvatarSetup(tester, customConfig);
      expect(find.text('1. ChatGPT 등 AI로 이미지 만들기 (추천)'), findsOneWidget);
      expect(find.textContaining('① 라이더별 AI 요청 문구 복사하기'), findsOneWidget);
      expect(find.text('2. 스마트폰으로 직접 만들기'), findsOneWidget);
      _closeGuide(tester);
      await tester.pumpAndSettle();

      await _scrollToText(tester, '라이더 이미지 만들기 가이드');
      expect(find.text('라이더 이미지 만들기 가이드'), findsOneWidget);

      expect(find.text('아래 AI 요청 문구를 복사해 AI 서비스에 붙여넣어 보세요.'), findsOneWidget);

      await _scrollToPromptCard(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('avatarPromptToggle')),
          matching: find.text('선택한 차량에 맞춘 아래 AI 요청 문구를 복사해 AI 서비스에 붙여넣어 주세요.'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Avatar setup guide can be reopened from visible help actions', (
    tester,
  ) async {
    await _pumpAvatarSetup(tester, ActivityTimerConfig.defaults());

    expect(find.text('우리 아이 라이더 만들기 안내'), findsOneWidget);
    _closeGuide(tester);
    await tester.pumpAndSettle();

    expect(find.byTooltip('안내 다시 보기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('avatarGuideReplayButton')));
    await tester.pumpAndSettle();

    expect(find.text('우리 아이 라이더 만들기 안내'), findsOneWidget);
    _closeGuide(tester);
    await tester.pumpAndSettle();

    final customConfig = ActivityTimerConfig.defaults().copyWith(
      avatarMode: AvatarImageMode.custom,
      customAvatarImagePath: 'assets/images/jy_the_rider.webp',
      customAvatarVehicleId: 'motorcycle',
    );
    await _pumpAvatarSetup(tester, customConfig);

    await _scrollUploadGuideButtonIntoView(tester);
    expect(
      find.byKey(const ValueKey('avatarUploadGuideButton')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('avatarUploadGuideButton')));
    await tester.pumpAndSettle();

    expect(find.text('우리 아이 라이더 만들기 안내'), findsOneWidget);
  });
}

Future<void> _scrollToText(WidgetTester tester, String text) async {
  final target = find.text(text);
  for (var index = 0; index < 4; index += 1) {
    if (target.evaluate().isNotEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      return;
    }
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
  }
}

Future<void> _scrollToPromptCard(WidgetTester tester) async {
  final promptCard = find.byKey(const ValueKey('avatarPromptToggle'));
  for (var index = 0; index < 4; index += 1) {
    if (promptCard.evaluate().isNotEmpty) {
      await tester.ensureVisible(promptCard);
      await tester.pumpAndSettle();
      return;
    }
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
  }
}

Future<void> _pumpAvatarSetup(
  WidgetTester tester,
  ActivityTimerConfig config,
) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: AvatarSetupScreen(config: config, onConfigChanged: (_) {}),
    ),
  );
  await tester.pumpAndSettle();
}

void _closeGuide(WidgetTester tester) {
  Navigator.of(tester.element(find.text('우리 아이 라이더 만들기 안내'))).pop();
}

Future<void> _scrollUploadGuideButtonIntoView(WidgetTester tester) async {
  final uploadGuideButton = find.byKey(
    const ValueKey('avatarUploadGuideButton'),
  );
  for (var index = 0; index < 4; index += 1) {
    if (uploadGuideButton.evaluate().isNotEmpty) {
      await tester.ensureVisible(uploadGuideButton);
      await tester.pumpAndSettle();
      return;
    }
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
  }
}
