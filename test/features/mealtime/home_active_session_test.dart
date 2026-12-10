import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart';
import 'package:timey_rider/theme/app_theme.dart';

import '../../support/active_timer_card_checks.dart';
import '../../support/active_timer_dialog_checks.dart';
import 'helpers/meal_test_services.dart';

void main() {
  setUp(resetMealTestServices);

  testWidgets(
    'Standalone cancel dialog fits across locales and preserves each session state',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final now = DateTime(2026, 6, 10, 12, 10);
      final store = MemoryMealSessions();
      addTearDown(store.clear);
      final config = MealTimerConfig.defaults().copyWith(childName: '지율');

      for (final (locale, sessionState, scale) in [
        for (final locale in AppTexts.supportedLocales)
          (locale, ActiveMealTimerSessionState.running, 1.3),
        (const Locale('es'), ActiveMealTimerSessionState.running, 2.0),
        (const Locale('ko'), ActiveMealTimerSessionState.paused, 1.3),
        (const Locale('ko'), ActiveMealTimerSessionState.arrived, 1.3),
      ]) {
        final texts = AppTexts.forLocale(locale);
        final session = ActiveMealTimerSession(
          sessionId:
              'active-session-${locale.toLanguageTag()}-${sessionState.name}',
          startedAt: now.subtract(
            sessionState == ActiveMealTimerSessionState.arrived
                ? config.duration
                : const Duration(minutes: 5),
          ),
          config: config,
          state: sessionState,
          pausedAt: sessionState == ActiveMealTimerSessionState.paused
              ? now
              : null,
        );
        await store.save(session);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey((locale, sessionState, scale)),
            theme: AppTheme.light(),
            locale: locale,
            supportedLocales: AppTexts.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: HomeScreen(
              config: config,
              mealProgressService: TestMealProgressService(),
              activeSessionStore: store,
              onConfigChanged: (_) {},
              now: () => now,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectActiveTimerCancelFlow(
          tester,
          keepLabel: texts.home.activeTimerKeepButton,
          confirmLabel: texts.home.activeTimerCancelButton,
          testImplicitDismissals: locale.languageCode == 'ko',
          reason: '${locale.toLanguageTag()} ${sessionState.name} @${scale}x',
          expectPreserved: () async {
            expect((await store.load())?.toJson(), session.toJson());
          },
          expectCanceled: () async {
            expect(await store.load(), isNull);
          },
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Standalone mealtime action buttons fit without truncation across locales, widths, and text scales',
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

      for (final locale in AppTexts.supportedLocales) {
        final texts = AppTexts.forLocale(locale);
        for (final layoutCase in activeTimerCardCases(locale)) {
          tester.view.physicalSize = layoutCase.size;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              locale: locale,
              supportedLocales: AppTexts.supportedLocales,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(layoutCase.scale)),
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
          await expectActiveTimerCardLayout(
            tester,
            cancelLabel: texts.common.cancel,
            resumeLabel: texts.home.activeTimerResumeButton,
            layout: layoutCase,
            reason: contextDesc,
          );
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
