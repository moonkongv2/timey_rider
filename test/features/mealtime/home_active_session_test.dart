import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart';
import 'package:timey_rider/theme/app_theme.dart';

import 'helpers/meal_test_services.dart';

void main() {
  setUp(resetMealTestServices);

  testWidgets(
    'Standalone mealtime home dismiss preserves session and confirm clears it',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final now = DateTime(2026, 6, 10, 12, 10);
      final store = MemoryMealSessions();
      await store.save(
        ActiveMealTimerSession(
          sessionId: 'meal-active-session',
          startedAt: DateTime(2026, 6, 10, 12),
          config: MealTimerConfig.defaults().copyWith(childName: '지율'),
          state: ActiveMealTimerSessionState.running,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('en'),
          supportedLocales: AppTexts.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(
            config: MealTimerConfig.defaults().copyWith(childName: '지율'),
            mealProgressService: TestMealProgressService(),
            activeSessionStore: store,
            onConfigChanged: (_) {},
            now: () => now,
          ),
        ),
      );
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final cancelButton = find.byKey(
        const ValueKey('activeTimerCancelButton'),
      );
      expect(
        find.byKey(const ValueKey('activeTimerResumeCard')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cancelButton, matching: find.text('Cancel')),
        findsOneWidget,
      );

      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(find.text('Cancel the timer in progress?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(await store.load(), isNotNull);
      expect(
        find.byKey(const ValueKey('activeTimerResumeCard')),
        findsOneWidget,
      );

      await tester.tap(cancelButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(await store.load(), isNull);
      expect(find.byKey(const ValueKey('activeTimerResumeCard')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Standalone mealtime cancel button fits without truncation across locales, widths, and text scales',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final now = DateTime(2026, 6, 10, 12, 10);
      final store = MemoryMealSessions();
      await store.save(
        ActiveMealTimerSession(
          sessionId: 'meal-active-session',
          startedAt: DateTime(2026, 6, 10, 12),
          config: MealTimerConfig.defaults().copyWith(childName: '지율'),
          state: ActiveMealTimerSessionState.running,
        ),
      );

      const layoutCases = [
        (size: Size(360, 800), scale: 1.0, expectStacked: false),
        (size: Size(360, 800), scale: 1.3, expectStacked: true),
        (size: Size(320, 800), scale: 1.0, expectStacked: true),
        (size: Size(320, 800), scale: 1.3, expectStacked: true),
      ];

      for (final locale in AppTexts.supportedLocales) {
        final expectedLabel = AppTexts.forLocale(locale).common.cancel;
        for (final layoutCase in layoutCases) {
          tester.view.physicalSize = layoutCase.size;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              locale: locale,
              supportedLocales: AppTexts.supportedLocales,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(layoutCase.scale),
                ),
                child: child!,
              ),
              home: HomeScreen(
                config: MealTimerConfig.defaults().copyWith(childName: '지율'),
                mealProgressService: TestMealProgressService(),
                activeSessionStore: store,
                onConfigChanged: (_) {},
                now: () => now,
              ),
            ),
          );
          for (int i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }

          final contextDesc =
              '${locale.toLanguageTag()} ${layoutCase.size.width}x${layoutCase.size.height} @${layoutCase.scale}x';
          expect(tester.takeException(), isNull, reason: contextDesc);

          final cancelButton = find.byKey(
            const ValueKey('activeTimerCancelButton'),
          );
          final resumeButton = find.byKey(
            const ValueKey('activeTimerResumeButton'),
          );
          expect(cancelButton, findsOneWidget, reason: contextDesc);
          expect(resumeButton, findsOneWidget, reason: contextDesc);
          expect(
            find.descendant(
              of: cancelButton,
              matching: find.text(expectedLabel),
            ),
            findsOneWidget,
            reason: contextDesc,
          );
          expect(cancelButton.hitTestable(), findsOneWidget, reason: contextDesc);

          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: cancelButton,
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: contextDesc);

          final cancelRect = tester.getRect(cancelButton);
          final resumeRect = tester.getRect(resumeButton);
          expect(
            cancelRect.right,
            lessThanOrEqualTo(layoutCase.size.width),
            reason: contextDesc,
          );
          if (layoutCase.expectStacked) {
            expect(
              cancelRect.bottom,
              lessThanOrEqualTo(resumeRect.top + 1),
              reason: contextDesc,
            );
          } else {
            expect(
              (cancelRect.top - resumeRect.top).abs(),
              lessThanOrEqualTo(4),
              reason: contextDesc,
            );
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
