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
import 'package:timey_rider/screens/settings_screen.dart' as daily;
import 'package:timey_rider/features/mealtime/screens/settings_screen.dart'
    as meal;
import 'package:timey_rider/screens/result_screen.dart' as daily;
import 'package:timey_rider/screens/home_screen.dart' as daily;
import 'package:timey_rider/features/mealtime/screens/home_screen.dart' as meal;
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
  late _ExitTestCoordinator sessions;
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
        createSessionCoordinator: (db, avatars) =>
            sessions = _ExitTestCoordinator(
              db,
              avatars: avatars,
              now: () => clock,
              audio: const NoopTimerAudioService(),
            ),
      );
      await app.initialize();
      await app.finishOnboarding();
      await app.finishMealtimeOnboarding();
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

  for (final mode in AppMode.values) {
    for (final exit in ['portrait', 'landscape', 'androidBack']) {
      testWidgets(
        '${mode.name} $exit failed exit stays and retry preserves session',
        (t) async {
          await mount(t);
          if (exit == 'landscape') t.view.physicalSize = const Size(844, 390);
          final h = await running(t, mode);
          unawaited(reviewUnifiedSession(context(t), h.key));
          await drain(t);
          final original = (await db.loadSession()).active!;
          final timerType = mode == AppMode.daily
              ? daily.TimerScreen
              : meal.TimerScreen;
          sessions.writeFailure = StateError(
            'injected exit persistence failure',
          );
          if (exit == 'androidBack') {
            await t.binding.handlePopRoute();
          } else {
            await t.tap(find.byKey(const ValueKey('timerHomeButton')));
          }
          await drain(t);
          expect(sessions.failedWrites, 1);
          expect(find.byType(timerType), findsOneWidget);
          expect(app.sessions.handle, same(h));
          final after = (await db.loadSession()).active!;
          expect(after.key, original.key);
          expect(after.config, original.config);
          expect(after.pendingResult, original.pendingResult);
          expect(after.phase, original.phase);
          expect(
            find.descendant(
              of: find.byType(SnackBar),
              matching: find.text('저장하지 못했어요. 다시 시도해 주세요.'),
            ),
            findsOneWidget,
          );
          final target = t.getSize(
            find.byKey(const ValueKey('timerHomeButton')),
          );
          expect(target.width, greaterThanOrEqualTo(48));
          expect(target.height, greaterThanOrEqualTo(48));
          sessions.writeFailure = null;
          await t.tap(find.byType(SnackBarAction));
          await drain(t);
          expect(find.byType(timerType), findsNothing);
          expect(app.sessions.handle, same(h));
          expect((await db.loadSession()).active!.key, original.key);
          expect((await db.loadSession()).active!.config, original.config);
          await finish(t);
        },
      );
    }

    testWidgets('${mode.name} exit preserves a durable paused session', (
      t,
    ) async {
      await mount(t);
      final h = await running(t, mode);
      await t.runAsync(() async {
        if (mode == AppMode.daily) {
          h.daily!.pause();
          await CoordinatedDailyStore(app.sessions).save(
            h.dailySnapshot().copyWith(
              state: ActiveActivityTimerSessionState.paused,
              pausedAt: clock,
            ),
          );
        } else {
          h.meal!.pause();
          await CoordinatedMealStore(app.sessions).save(
            h.mealSnapshot().copyWith(
              state: ActiveMealTimerSessionState.paused,
              pausedAt: clock,
            ),
          );
        }
      });
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      final before = (await db.loadSession()).active!;
      await t.tap(find.byKey(const ValueKey('timerHomeButton')));
      await drain(t);
      final after = (await db.loadSession()).active!;
      expect(after.key, before.key);
      expect(after.config, before.config);
      expect(after.phase, SessionPhase.paused);
      expect(after.pausedAt, before.pausedAt);
      expect(app.sessions.handle, same(h));
      await finish(t);
    });

    testWidgets(
      '${mode.name} unpersisted completion blocks exit; durable intent permits it without award',
      (t) async {
        await mount(t);
        final h = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        final home = t
            .widget<TextButton>(find.byKey(const ValueKey('timerHomeButton')))
            .onPressed!;
        final mealSnapshot = mode == AppMode.mealtime ? h.mealSnapshot() : null;
        final dailyResult = h.daily?.complete().copyWith(
          sessionId: h.key.sessionId,
        );
        final mealResult = h.meal?.complete().copyWith(
          sessionId: h.key.sessionId,
        );
        home();
        await drain(t);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsOneWidget);
        expect((await db.loadSession()).active!.pendingResult, isNull);
        await t.runAsync(() async {
          if (mode == AppMode.daily) {
            await CoordinatedDailyStore(app.sessions).savePendingResult(
              PendingActivityResult(
                session: h.dailySnapshot(),
                result: dailyResult!,
              ),
            );
          } else {
            await CoordinatedMealStore(
              app.sessions,
            ).save(mealSnapshot!.copyWith(pendingCompletion: mealResult));
          }
        });
        await drain(t);
        final intent = (await db.loadSession()).active!.pendingResult;
        home();
        await drain(t);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsNothing);
        expect((await db.loadSession()).active!.key, h.key);
        expect((await db.loadSession()).active!.pendingResult, intent);
        expect((await app.dailyProgress.loadSnapshot()).history, isEmpty);
        expect((await app.mealProgress.loadSnapshot()).history, isEmpty);
        await finish(t);
      },
    );

    testWidgets(
      '${mode.name} exit after committed outcome never acknowledges or awards again',
      (t) async {
        await mount(t);
        final h = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        final home = t
            .widget<TextButton>(find.byKey(const ValueKey('timerHomeButton')))
            .onPressed!;
        await t.runAsync(() async {
          if (mode == AppMode.daily) {
            final result = h.daily!.complete().copyWith(
              sessionId: h.key.sessionId,
              receiveSticker: false,
            );
            await CoordinatedDailyStore(app.sessions).savePendingResult(
              PendingActivityResult(session: h.dailySnapshot(), result: result),
            );
            await app.dailyProgress.recordActivityResult(
              result,
              vehicleId: dailyConfig.vehicleId,
            );
          } else {
            final snapshot = h.mealSnapshot();
            final result = h.meal!.complete().copyWith(
              sessionId: h.key.sessionId,
            );
            await CoordinatedMealStore(
              app.sessions,
            ).save(snapshot.copyWith(pendingCompletion: result));
            await app.mealProgress.recordMealResult(
              result,
              vehicleId: mealConfig.vehicleId,
            );
          }
        });
        await drain(t);
        expect(app.sessions.active, isNull);
        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        final outcome = await store.outcome(h.key.sessionId);
        expect(outcome!.acknowledgedAt, isNull);
        home();
        await drain(t);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsNothing);
        expect((await store.outcome(h.key.sessionId))!.result, outcome.result);
        expect((await store.outcome(h.key.sessionId))!.config, outcome.config);
        expect((await store.outcome(h.key.sessionId))!.acknowledgedAt, isNull);
        expect(app.sessions.outcomes, hasLength(1));
        expect(
          (await app.dailyProgress.loadSnapshot()).history.length,
          mode == AppMode.daily ? 1 : 0,
        );
        expect(
          (await app.mealProgress.loadSnapshot()).history.length,
          mode == AppMode.mealtime ? 1 : 0,
        );
        await finish(t);
      },
    );

    testWidgets(
      '${mode.name} busy exit is single flight and stale callback cannot navigate',
      (t) async {
        await mount(t);
        final h = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        final oldExit = t
            .widget<TextButton>(find.byKey(const ValueKey('timerHomeButton')))
            .onPressed!;
        final gate = Completer<void>();
        sessions.holdWrite = gate.future;
        oldExit();
        oldExit();
        await t.binding.handlePopRoute();
        await drain(t);
        expect(sessions.heldWrites, 1);
        expect(
          t
              .widget<TextButton>(find.byKey(const ValueKey('timerHomeButton')))
              .onPressed,
          isNull,
        );
        expect(app.sessions.handle, same(h));
        unawaited(app.navigation!.showSelector());
        await drain(t);
        gate.complete();
        await drain(t);
        expect(
          find.byKey(const ValueKey('modeSelectionScreen')),
          findsOneWidget,
        );
        oldExit();
        await drain(t);
        expect(
          find.byKey(const ValueKey('modeSelectionScreen')),
          findsOneWidget,
        );
        expect((await db.loadSession()).active!.key, h.key);
        await finish(t);
      },
    );

    testWidgets(
      '${mode.name} stale presentation and queued navigation guard are honored',
      (t) async {
        await mount(t);
        final h = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        final oldExit = t
            .widget<TextButton>(find.byKey(const ValueKey('timerHomeButton')))
            .onPressed!;
        final currentGeneration = h.attach();
        oldExit();
        await drain(t);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsOneWidget);
        expect(
          await sessions.isPresentationDurableForExit(h, currentGeneration - 1),
          isFalse,
        );
        expect(
          await sessions.isPresentationDurableForExit(h, currentGeneration),
          isTrue,
        );
        expect(
          await sessions.isPresentationDurableForExit(
            h,
            currentGeneration,
            requireResult: true,
          ),
          isFalse,
        );
        var current = false;
        unawaited(app.navigation!.returnToHome(mode, isCurrent: () => current));
        await drain(t);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsOneWidget);
        h.detach(currentGeneration);
        await finish(t);
      },
    );
  }

  testWidgets('selector settings routes share owners and return to selector', (
    t,
  ) async {
    await mount(t);
    final h = await running(t, AppMode.daily);
    for (final mode in AppMode.values) {
      await t.tap(find.byKey(const ValueKey('modeSettingsButton')));
      await drain(t);
      await t.tap(find.byKey(ValueKey('modeSettings_${mode.name}')));
      await drain(t);
      expect(
        find.byType(
          mode == AppMode.daily ? daily.SettingsScreen : meal.SettingsScreen,
        ),
        findsOneWidget,
      );
      expect(app.sessions.handle, same(h));
      expect(client.streamReads, 1);
      await t.tap(find.byType(BackButton));
      await drain(t);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
    }
    await finish(t);
  });

  testWidgets(
    'selector and settings disable during native purchase and reenable for pending',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.mealtime);
      final oldSelect = t
          .widget<Semantics>(find.byKey(const ValueKey('selectMode_daily')))
          .properties
          .onTap!;
      final purchase = Completer<bool>();
      client.buyAction = () => purchase.future;
      unawaited(app.purchases.buyVehiclePack(product: sharedTestProduct()));
      await drain(t);
      expect(
        t
            .widget<Semantics>(find.byKey(const ValueKey('selectMode_daily')))
            .properties
            .enabled,
        isFalse,
      );
      expect(
        t
            .widget<IconButton>(
              find.byKey(const ValueKey('modeSettingsButton')),
            )
            .onPressed,
        isNull,
      );
      oldSelect();
      await drain(t);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      purchase.complete(true);
      await t.runAsync(() async {
        client.emit(
          sharedTestPurchase(
            status: IapPurchaseStatus.pending,
            needsAck: false,
          ),
        );
        await pumpEventQueue();
        await app.purchases.pendingUpdates;
      });
      await drain(t);
      expect(
        t
            .widget<Semantics>(find.byKey(const ValueKey('selectMode_daily')))
            .properties
            .enabled,
        isTrue,
      );
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);
      expect(find.byType(daily.HomeScreen), findsOneWidget);
      expect(app.sessions.handle, same(h));
      expect(client.buys, 1);
      await finish(t);
    },
  );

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
      await t.tap(find.byKey(const ValueKey('timerHomeButton')));
      await drain(t);

      expect(find.byType(daily.HomeScreen), findsOneWidget);
      expect(app.sessions.handle, same(h));
      for (var i = 0; i < 100; i++) {
        await t.tap(find.byKey(const ValueKey('switchModeButton')));
        await t.pump();
        expect(
          find.byType(i.isEven ? meal.HomeScreen : daily.HomeScreen),
          findsOneWidget,
          reason: 'active-session switch $i must show home in its first frame',
        );
        await drain(t);
        expect(
          find.byType(
            i.isEven ? daily.HomeScreen : meal.HomeScreen,
            skipOffstage: false,
          ),
          findsNothing,
          reason: 'switch $i must dispose the previous home',
        );
        expect(find.byKey(const ValueKey('modeSelectionScreen')), findsNothing);
        final target = find.byKey(
          ValueKey('modeSegment_${i.isEven ? 'mealtime' : 'daily'}'),
        );
        expect(t.widget<Semantics>(target).properties.selected, isTrue);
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
      await t.tap(find.byKey(const ValueKey('timerHomeButton')));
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

/// Holds only timer presentation writes; the real SQLite adapters still execute.
class _ExitTestCoordinator extends ActiveSessionCoordinator {
  _ExitTestCoordinator(super.database, {super.avatars, super.now, super.audio});
  Future<void>? holdWrite;
  int heldWrites = 0;
  int failedWrites = 0;
  Object? writeFailure;
  Future<T> _held<T>(Future<T> Function() operation) async {
    final gate = holdWrite;
    if (gate != null) {
      holdWrite = null;
      heldWrites++;
      await gate;
    }
    if (writeFailure != null) {
      failedWrites++;
      throw writeFailure!;
    }
    return operation();
  }

  @override
  Future<T> fromView<T>(
    UnifiedSessionHandle handle,
    int generation,
    Future<T> Function() operation,
  ) => super.fromView(handle, generation, () => _held(operation));
  @override
  Future<T> fromCurrentView<T>(
    UnifiedSessionHandle handle,
    int generation,
    Future<T> Function() operation,
  ) => super.fromCurrentView(handle, generation, () => _held(operation));
}
