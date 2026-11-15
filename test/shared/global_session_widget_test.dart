import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/widgets/timer_control_bar.dart' as daily_controls;
import 'package:timey_rider/features/mealtime/widgets/timer_control_bar.dart'
    as meal_controls;
import 'package:timey_rider/features/mealtime/screens/result_screen.dart'
    as meal;
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/timer_screen.dart'
    as meal;
import 'package:timey_rider/screens/timer_screen.dart' as daily;
import 'package:timey_rider/screens/result_screen.dart' as daily;
import 'package:timey_rider/screens/home_screen.dart' as daily;
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/local_settings_service.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';
import 'package:timey_rider/shared/session/session_navigation.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import '../support/shared_app_test_fakes.dart';
import 'shared_modes_widget_test.dart' show settleShared;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory dir;
  late LocalStateDatabase db;
  late SharedAppController app;
  late SharedTestPurchaseClient client;
  late DateTime clock;
  final dailyConfig = ActivityTimerConfig.defaults().copyWith(
    childName: '하루',
    soundEnabled: false,
    keepScreenAwake: false,
    motivationVideoEnabled: false,
  );
  final mealConfig = MealTimerConfig.defaults().copyWith(
    childName: '하루',
    soundEnabled: false,
    keepScreenAwake: false,
    motivationVideoEnabled: false,
  );
  Future<void> drain(WidgetTester t) => settleShared(t, () => true);
  Future<void> mount(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'legacySentinel': 'preserve'});
    t.platformDispatcher.localeTestValue = const Locale('ko');
    t.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(t.platformDispatcher.clearLocaleTestValue);
    addTearDown(t.platformDispatcher.clearLocalesTestValue);
    t.view.physicalSize = const Size(1000, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global/events'),
      (_) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          binding.defaultBinaryMessenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'),
            (_) async => null,
          );
        }
        return null;
      },
    );
    binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    await t.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('timey-p5-widget-');
      db = await LocalStateDatabase.open(
        path: '${dir.path}/db',
        factory: databaseFactoryFfiNoIsolate,
      );
      clock = DateTime.utc(2026, 11, 15, 8);
      client = SharedTestPurchaseClient();
      app = SharedAppController(
        openDatabase: () async => db,
        documentsDirectory: () async => dir,
        purchaseClientFactory: () => client,
        restoreEventTimeout: const Duration(milliseconds: 20),
        createSessionCoordinator: (db, avatars) => ActiveSessionCoordinator(
          db,
          avatars: avatars,
          now: () => clock,
          audio: const NoopTimerAudioService(),
        ),
      );
      await app.initialize();
      await app.finishOnboarding();
      await db.mealtime.saveOnboardingSeen(true);
      await app.saveModeConfig(
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(dailyConfig),
        baseline: app.modeConfig(AppMode.daily),
      );
      await app.saveModeConfig(
        AppMode.mealtime,
        ActiveMealTimerSession.encodeConfig(mealConfig),
        baseline: app.modeConfig(AppMode.mealtime),
      );
    });
    await t.pumpWidget(
      TimeyRiderApp(
        settingsService: LocalSettingsService(),
        activityProgressService: LocalActivityProgressService(),
        initialConfig: dailyConfig,
        initialHasSeenOnboarding: true,
        showSplashOnStart: false,
        enableUnificationPreview: true,
        sharedController: app,
      ),
    );
    await drain(t);
  }

  Future<UnifiedSessionHandle> running(WidgetTester t, AppMode mode) async {
    late UnifiedSessionHandle h;
    await t.runAsync(() async {
      h = await app.sessions.prepare(
        mode,
        mode == AppMode.daily
            ? ActiveActivityTimerSession.encodeConfig(dailyConfig)
            : ActiveMealTimerSession.encodeConfig(mealConfig),
      );
      final g = h.attach();
      await app.sessions.begin(h, g);
      h.detach(g);
    });
    await drain(t);
    return h;
  }

  BuildContext context(WidgetTester t) =>
      t.element(find.byKey(const ValueKey('modeSelectionScreen')));
  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    var closed = false;
    unawaited(
      app.close().then((_) {
        closed = true;
      }),
    );
    await settleShared(t, () => closed);
    await t.runAsync(() async {
      await client.close();
      await db.close();
      await dir.delete(recursive: true);
    });
    expect(t.takeException(), isNull);
  }

  testWidgets(
    'real timer leaves to origin home, switches 100 times, retains one owner and SQLite session',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.daily);
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);

      expect(find.byType(daily.TimerScreen), findsOneWidget);
      final timer = t.widget<daily.TimerScreen>(find.byType(daily.TimerScreen));
      expect(timer.sessionHandle, same(h));
      // App bar back leaves the session running; it does not show cancel dialog.
      await t.tap(find.byType(BackButton).first);
      await drain(t);

      expect(find.byType(daily.HomeScreen), findsOneWidget);
      expect(app.sessions.handle, same(h));
      for (var i = 0; i < 100; i++) {
        app.navigation!.selectMode(i.isEven ? AppMode.mealtime : AppMode.daily);
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
      }
      await drain(t);
      expect(app.sessions.handle, same(h));
      expect(app.sessions.active!.key, h.key);
      expect(client.streamReads, 1);
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(Navigator), findsOneWidget);
      unawaited(app.navigation!.showSelector());
      await drain(t);
      expect(find.byKey(const ValueKey('globalSessionBanner')), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), {
        'legacySentinel',
      });
      await finish(t);
    },
  );
  testWidgets(
    'conflict stay/return/cancel+new options and rapid starts preserve single slot',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.mealtime);
      final c = context(t);
      unawaited(
        startUnifiedTimer(
          c,
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(dailyConfig),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sessionReplace')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('sessionStay')));
      await t.pumpAndSettle();
      expect(app.sessions.handle, same(h));
      unawaited(
        startUnifiedTimer(
          c,
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(dailyConfig),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sessionReview')));
      await drain(t);
      expect(find.byType(meal.TimerScreen), findsOneWidget);
      await t.tap(find.byType(BackButton).first);
      await drain(t);
      unawaited(app.navigation!.showSelector());
      await drain(t);
      unawaited(
        startUnifiedTimer(
          context(t),
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(dailyConfig),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sessionReplace')));
      await drain(t);
      expect(app.sessions.active!.key.mode, AppMode.daily);
      expect(find.byType(daily.TimerScreen), findsOneWidget);
      expect(
        (await t.runAsync(() => db.mealtime.outcome(h.key.sessionId)))!.status,
        OutcomeStatus.canceled,
      );
      await finish(t);
    },
  );
  testWidgets(
    'hidden target on selector shows banner without reward or forced navigation; restores real Daily pending result',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.daily);
      clock = clock.add(const Duration(minutes: 30));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      expect(find.byKey(const ValueKey('globalSessionBanner')), findsOneWidget);
      expect(app.sessions.outcomes, isEmpty);
      expect(
        (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.inventory,
        isEmpty,
      );
      await t.runAsync(() async {
        final result = h.daily!.complete().copyWith(sessionId: h.key.sessionId);
        await CoordinatedDailyStore(app.sessions).savePendingResult(
          PendingActivityResult(session: h.dailySnapshot(), result: result),
        );
      });
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      // No automatic award while Daily awaits the explicit sticker choice.
      expect(app.sessions.active!.phase, SessionPhase.awaitingStickerChoice);
      expect(
        (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.inventory,
        isEmpty,
      );
      await finish(t);
    },
  );
  testWidgets(
    'pending result conflict allows review/stay only and purchase lifecycle keeps active identity',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.daily);
      await t.runAsync(() async {
        final result = h.daily!.complete().copyWith(sessionId: h.key.sessionId);
        await CoordinatedDailyStore(app.sessions).savePendingResult(
          PendingActivityResult(session: h.dailySnapshot(), result: result),
        );
      });
      unawaited(
        startUnifiedTimer(
          context(t),
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(mealConfig),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sessionReplace')), findsNothing);
      await t.tap(find.byKey(const ValueKey('sessionStay')));
      await drain(t);
      client.updates.add([sharedTestPurchase()]);
      await drain(t);
      expect(app.purchases.state.entitlement.vehiclePackUnlocked, isTrue);
      app.sessions.setForeground(false);
      app.sessions.setForeground(true);
      await drain(t);
      expect(app.sessions.active!.key, h.key);
      expect(client.streamReads, 1);
      expect(
        (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.history,
        isEmpty,
      );
      await finish(t);
    },
  );
  for (final mode in AppMode.values) {
    testWidgets(
      '$mode real early completion uses its own SQLite reward policy',
      (t) async {
        await mount(t);
        final h = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        clock = clock.add(const Duration(minutes: 1));
        app.sessions.refreshFromClock();
        await t.pump();
        if (mode == AppMode.daily) {
          t
              .widget<daily_controls.TimerControlBar>(
                find.byType(daily_controls.TimerControlBar),
              )
              .onComplete!();
        } else {
          t
              .widget<meal_controls.TimerControlBar>(
                find.byType(meal_controls.TimerControlBar),
              )
              .onComplete!();
        }
        await t.pump();
        await t.tap(find.byType(FilledButton).last);
        await drain(t);
        await t.pump(const Duration(seconds: 10));
        await drain(t);
        await settleShared(
          t,
          () => find
              .byType(
                mode == AppMode.daily ? daily.ResultScreen : meal.ResultScreen,
              )
              .evaluate()
              .isNotEmpty,
        );
        if (mode == AppMode.daily) {
          expect(find.byType(daily.ResultScreen), findsOneWidget);
          expect(
            app.sessions.active!.phase,
            SessionPhase.awaitingStickerChoice,
          );
          expect(
            (await t.runAsync(
              () => app.dailyProgress.loadSnapshot(),
            ))!.inventory,
            isEmpty,
          );
          await t.tap(find.byKey(const ValueKey('resultGetStickerButton')));
          await drain(t);
          await t.pump(const Duration(seconds: 5));
          await drain(t);
          final snapshot = (await t.runAsync(
            () => app.dailyProgress.loadSnapshot(),
          ))!;
          expect(snapshot.history, hasLength(1));
          expect(snapshot.inventory, hasLength(1));
          expect(
            (await t.runAsync(() => app.mealProgress.loadSnapshot()))!.history,
            isEmpty,
          );
        } else {
          expect(find.byType(meal.ResultScreen), findsOneWidget);
          final snapshot = (await t.runAsync(
            () => app.mealProgress.loadSnapshot(),
          ))!;
          expect(snapshot.history, hasLength(1));
          expect(snapshot.inventory, hasLength(1));
          expect(
            (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.history,
            isEmpty,
          );
        }
        expect(app.sessions.active, isNull);
        // A system back is an explicit close of a committed result.
        app.navigation!.navigator.pop();
        await drain(t);
        expect(app.sessions.outcomes, isEmpty);
        await finish(t);
      },
    );
  }
  testWidgets(
    'reviewing a committed Daily outcome preserves a newer pending Daily choice',
    (t) async {
      await mount(t);
      final old = await running(t, AppMode.daily);
      await t.runAsync(() async {
        final result = old.daily!.complete().copyWith(
          sessionId: old.key.sessionId,
          receiveSticker: false,
        );
        await CoordinatedDailyStore(app.sessions).savePendingResult(
          PendingActivityResult(session: old.dailySnapshot(), result: result),
        );
        await app.dailyProgress.recordActivityResult(
          result,
          vehicleId: dailyConfig.vehicleId,
        );
      });
      final current = await running(t, AppMode.daily);
      await t.runAsync(() async {
        final result = current.daily!.complete().copyWith(
          sessionId: current.key.sessionId,
        );
        await CoordinatedDailyStore(app.sessions).savePendingResult(
          PendingActivityResult(
            session: current.dailySnapshot(),
            result: result,
          ),
        );
      });
      unawaited(reviewUnifiedSession(context(t), old.key));
      await drain(t);
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      expect(
        find.byKey(const ValueKey('resultGetStickerButton')),
        findsNothing,
      );
      expect(app.sessions.active!.key, current.key);
      app.navigation!.navigator.pop();
      await drain(t);
      expect(app.sessions.outcomes, isEmpty);
      expect(app.sessions.active!.phase, SessionPhase.awaitingStickerChoice);
      expect(
        (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.history,
        hasLength(1),
      );
      await finish(t);
    },
  );
  testWidgets(
    'cold launch restores an arrived Meal on selector without forcing a result or awarding',
    (t) async {
      await mount(t);
      final old = await running(t, AppMode.mealtime);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      var closed = false;
      unawaited(
        app.close().then((_) {
          closed = true;
        }),
      );
      await settleShared(t, () => closed);
      await t.runAsync(() async {
        await client.close();
        await db.close();
        clock = clock.add(const Duration(hours: 48));
        db = await LocalStateDatabase.open(
          path: '${dir.path}/db',
          factory: databaseFactoryFfiNoIsolate,
        );
        client = SharedTestPurchaseClient();
        app = SharedAppController(
          openDatabase: () async => db,
          documentsDirectory: () async => dir,
          purchaseClientFactory: () => client,
          restoreEventTimeout: const Duration(milliseconds: 20),
          createSessionCoordinator: (db, avatars) => ActiveSessionCoordinator(
            db,
            avatars: avatars,
            now: () => clock,
            audio: const NoopTimerAudioService(),
          ),
        );
      });
      await t.pumpWidget(
        TimeyRiderApp(
          settingsService: LocalSettingsService(),
          activityProgressService: LocalActivityProgressService(),
          initialConfig: dailyConfig,
          initialHasSeenOnboarding: true,
          showSplashOnStart: false,
          enableUnificationPreview: true,
          sharedController: app,
        ),
      );
      await settleShared(t, () => app.isReady);
      await drain(t);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      expect(find.byKey(const ValueKey('globalSessionBanner')), findsOneWidget);
      expect(app.sessions.active!.key, old.key);
      expect(app.sessions.active!.phase, SessionPhase.arrived);
      expect(find.byType(meal.ResultScreen), findsNothing);
      expect(
        (await t.runAsync(() => app.mealProgress.loadSnapshot()))!.inventory,
        isEmpty,
      );
      await finish(t);
    },
  );
  testWidgets(
    'unified Daily builder has no Meal choice; native purchase blocks navigation until pending',
    (t) async {
      await mount(t);
      app.navigation!.selectMode(AppMode.daily);
      await drain(t);
      final button = find.byKey(const ValueKey('createTimerButton'));
      await t.ensureVisible(button);
      await t.tap(button);
      await drain(t);
      expect(
        find.byKey(const ValueKey('timerBuilderActivity_brushing')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('timerBuilderActivity_meal')),
        findsNothing,
      );
      app.navigation!.navigator.pop();
      await drain(t);
      final purchase = Completer<bool>();
      client.buyAction = () => purchase.future;
      unawaited(app.purchases.buyVehiclePack(product: sharedTestProduct()));
      await drain(t);
      app.navigation!.selectMode(AppMode.mealtime);
      await drain(t);
      expect(find.byType(daily.HomeScreen), findsOneWidget);
      purchase.complete(true);
      client.updates.add([
        sharedTestPurchase(status: IapPurchaseStatus.pending),
      ]);
      await drain(t);
      app.navigation!.selectMode(AppMode.mealtime);
      await drain(t);
      expect(find.byType(daily.HomeScreen), findsNothing);
      expect(client.streamReads, 1);
      await finish(t);
    },
  );
}
