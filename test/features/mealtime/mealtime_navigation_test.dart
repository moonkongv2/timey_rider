import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/development/fake_mode_shell_service.dart';
import 'package:timey_rider/development/unification_preview.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/mealtime_home.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/models/meal_session_result.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart';
import 'package:timey_rider/features/mealtime/screens/result_screen.dart';
import 'package:timey_rider/features/mealtime/screens/sticker_collection_screen.dart';
import 'package:timey_rider/features/mealtime/screens/meal_history_screen.dart';
import 'package:timey_rider/features/mealtime/screens/reward_goal_screen.dart';
import 'package:timey_rider/features/mealtime/services/local_meal_progress_service.dart';
import 'package:timey_rider/features/mealtime/services/local_settings_service.dart';
import 'package:timey_rider/features/mealtime/services/result_audio_service.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/navigation/app_route_observer.dart';

Future<void> flushStorage(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitForStorageWidget(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

void main() {
  sqfliteFfiInit();
  late LocalStateDatabase db;
  late Directory directory;
  Future<void> mount(WidgetTester tester) async {
    final service = FakeModeShellService(
      childName: '하루',
      hasSeenOnboarding: true,
    );
    addTearDown(service.dispose);
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('timey-p3-widget-');
      db = await LocalStateDatabase.open(
        path: '${directory.path}/db.sqlite',
        factory: databaseFactoryFfi,
      );
      await LocalSettingsService(
        db.mealtime,
      ).saveHasSeenFirstRunOnboarding(true);
    });
    addTearDown(() async {
      await db.close();
      await directory.delete(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: AppTexts.supportedLocales,
        navigatorObservers: [appRouteObserver],
        home: UnificationPreview(
          service: service,
          mealtimeBuilder: (onSwitch) => MealtimeHome(
            database: db,
            onSwitchMode: onSwitch,
            profile: const {'childName': '하루'},
            resultAudioServiceFactory: () => const NoOpResultAudioService(),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('selectMode_mealtime')));
    await flushStorage(tester);
    await waitForStorageWidget(tester, find.byType(HomeScreen));
  }

  testWidgets(
    'real Meal home/history/stickers/goals share one Navigator; Daily fake still works',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(Navigator), findsOneWidget);
      expect(find.textContaining('25분 보통 코스'), findsOneWidget);
      // Open each real route using its original labels/actions.
      for (final target in [
        MealHistoryScreen,
        StickerCollectionScreen,
        RewardGoalScreen,
      ]) {
        final context = tester.element(find.byType(HomeScreen));
        final progress = tester
            .widget<HomeScreen>(find.byType(HomeScreen))
            .mealProgressService;
        final Widget page = target == MealHistoryScreen
            ? MealHistoryScreen(mealProgressService: progress)
            : target == StickerCollectionScreen
            ? StickerCollectionScreen(mealProgressService: progress)
            : RewardGoalScreen(mealProgressService: progress);
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => page));
        await flushStorage(tester);
        expect(find.byType(target), findsOneWidget);
        Navigator.of(tester.element(find.byType(target))).pop();
        await flushStorage(tester);
        expect(find.byType(HomeScreen), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('switchModeButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('selectMode_daily')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('previewHome_daily')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'confirmed completion recovers once and result home keeps selector below',
    (tester) async {
      await mount(tester);
      final progress = LocalMealProgressService(db);
      final config = MealTimerConfig.defaults();
      final start = DateTime.utc(2026, 11, 10);
      final result = MealSessionResult(
        sessionId: 'recover',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 26)),
        targetDuration: config.duration,
        actualDuration: const Duration(minutes: 26),
        completedBeforeArrival: false,
        mealCompleted: false,
      );
      await tester.runAsync(() async {
        await progress.activeSessions.save(
          ActiveMealTimerSession(
            sessionId: 'recover',
            startedAt: start,
            config: config,
            state: ActiveMealTimerSessionState.arrived,
            pendingCompletion: result,
          ),
        );
      });
      await tester.tap(find.byKey(const ValueKey('switchModeButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('selectMode_mealtime')));
      await flushStorage(tester);
      await waitForStorageWidget(
        tester,
        find.byKey(const ValueKey('mealtimePendingResult')),
      );
      expect(
        find.byKey(const ValueKey('mealtimePendingResult')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('mealtimePendingResult')));
      await flushStorage(tester);
      expect(find.byType(ResultScreen), findsOneWidget);
      final home = find.text('홈으로');
      await tester.ensureVisible(home.first);
      await tester.tap(home.first);
      await flushStorage(tester);
      await waitForStorageWidget(tester, find.byType(HomeScreen));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsNothing);
      await tester.runAsync(() async {
        expect((await progress.loadSnapshot()).history.length, 1);
        expect((await progress.loadSnapshot()).inventory, isEmpty);
        expect(await db.mealtime.unacknowledgedOutcomes(), isEmpty);
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('48h-old unconfirmed Meal remains resumable without a reward', (
    tester,
  ) async {
    await mount(tester);
    final progress = LocalMealProgressService(db);
    await tester.runAsync(
      () => progress.activeSessions.save(
        ActiveMealTimerSession(
          sessionId: 'old-running',
          startedAt: DateTime.utc(2026, 11, 10),
          config: MealTimerConfig.defaults(),
          state: ActiveMealTimerSessionState.running,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('switchModeButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('selectMode_mealtime')));
    await waitForStorageWidget(tester, find.text('진행 중인 식사 타이머'));
    await tester.runAsync(() async {
      expect((await progress.activeSessions.load())!.sessionId, 'old-running');
      expect((await progress.loadSnapshot()).history, isEmpty);
      expect((await progress.loadSnapshot()).inventory, isEmpty);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
