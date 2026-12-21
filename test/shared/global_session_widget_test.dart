import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/widgets/timer_control_bar.dart' as daily_controls;
import 'package:timey_rider/features/mealtime/widgets/timer_control_bar.dart'
    as meal_controls;
import 'package:timey_rider/features/mealtime/screens/result_screen.dart'
    as meal;
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/l10n/app_texts.dart' as daily;
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart' as meal;
import 'package:timey_rider/shared/l10n/mode_texts.dart';
import 'package:timey_rider/screens/mode_selection_screen.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/activity_timer_preset.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/models/meal_completion_status.dart';
import 'package:timey_rider/features/mealtime/config/app_feature_flags.dart'
    as meal;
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
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/profile/shared_purchase_status.dart';
import 'package:timey_rider/shared/session/session_texts.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';
import 'package:timey_rider/shared/session/presentation_lease.dart';
import 'package:timey_rider/shared/session/session_navigation.dart';
import 'package:timey_rider/widgets/app/app_bouncy_button.dart';
import 'package:timey_rider/widgets/road_view.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'package:timey_rider/shared/audio/timer_bgm_lifecycle_coordinator.dart';
import '../support/fake_audio_interruption_monitor.dart';
import '../support/active_timer_card_checks.dart';
import '../support/active_timer_dialog_checks.dart';
import '../support/road_test_fixtures.dart';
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
  late _AuditAlarmAudio alarm;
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
  Future<void> mount(
    WidgetTester t, {
    Future<LocalStateDatabase> Function(LocalStateDatabase)? openOnLaunch,
    Locale locale = const Locale('ko'),
    Size size = const Size(1000, 1800),
    double textScaleFactor = 1.0,
  }) async {
    SharedPreferences.setMockInitialValues({'legacySentinel': 'preserve'});
    t.platformDispatcher.localeTestValue = locale;
    t.platformDispatcher.localesTestValue = [locale];
    t.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
    addTearDown(t.platformDispatcher.clearLocaleTestValue);
    addTearDown(t.platformDispatcher.clearLocalesTestValue);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.physicalSize = size;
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
      alarm = _AuditAlarmAudio();
      SharedAppController createApp(
        Future<LocalStateDatabase> Function() openDatabase,
      ) => SharedAppController(
        openDatabase: openDatabase,
        documentsDirectory: () async => dir,
        purchaseClientFactory: () => client,
        restoreEventTimeout: const Duration(milliseconds: 20),
        createSessionCoordinator: (db, avatars) =>
            sessions = _ExitTestCoordinator(
              db,
              avatars: avatars,
              now: () => clock,
              audio: alarm,
            ),
      );
      app = createApp(() async => db);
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
      if (openOnLaunch != null) {
        await app.close();
        await client.close();
        client = SharedTestPurchaseClient();
        app = createApp(() => openOnLaunch(db));
      }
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

  Future<UnifiedSessionHandle> running(
    WidgetTester t,
    AppMode mode, {
    bool sound = false,
    Duration? dailyDuration,
  }) async {
    late UnifiedSessionHandle h;
    await t.runAsync(() async {
      h = await app.sessions.prepare(
        mode,
        mode == AppMode.daily
            ? ActiveActivityTimerSession.encodeConfig(
                dailyConfig.copyWith(
                  soundEnabled: sound,
                  bgmEnabled: sound,
                  endAlarmEnabled: sound,
                  duration: dailyDuration,
                ),
              )
            : ActiveMealTimerSession.encodeConfig(
                mealConfig.copyWith(
                  soundEnabled: sound,
                  bgmEnabled: sound,
                  endAlarmEnabled: sound,
                ),
              ),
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

  Future<void> auditWidget(
    WidgetTester t,
    Future<void> Function() check,
  ) async {
    await mount(t);
    try {
      await check();
    } finally {
      await finish(t);
    }
  }

  for (final locale in meal.AppTexts.supportedLocales) {
    testWidgets(
      'meal timer shows the full course title in ${locale.toLanguageTag()}',
      (t) async {
        await mount(t, locale: locale);
        final semantics = t.ensureSemantics();
        try {
          final handle = await running(t, AppMode.mealtime);
          unawaited(reviewUnifiedSession(context(t), handle.key));
          await settleShared(
            t,
            () => find.byType(meal.TimerScreen).evaluate().isNotEmpty,
          );

          final title = meal.AppTexts.forLocale(locale).timer.courseTitle;
          final titleFinder = find.text(title);
          final homeButton = find.byKey(const ValueKey('timerHomeButton'));
          final soundButton = find.byKey(
            const ValueKey('timerSoundToggleButton'),
          );
          final courseButton = find.byKey(
            const ValueKey('courseOverviewButton'),
          );
          final motivationButton = find.byKey(
            const ValueKey('motivationSettingsButton'),
          );
          final localizedHome = ModeTexts.forLocale(locale);
          expect(
            find.descendant(
              of: homeButton,
              matching: find.text(localizedHome.timerHome),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: homeButton,
              matching: find.byIcon(Icons.arrow_back_rounded),
            ),
            findsOneWidget,
          );
          expect(
            t.getSemantics(homeButton).label,
            localizedHome.timerHomeSemantics,
          );
          expect(
            t.getRect(titleFinder).center.dy,
            closeTo(t.getRect(soundButton).center.dy, 1),
          );
          expect(
            t.getRect(titleFinder).center.dy,
            closeTo(t.getRect(homeButton).center.dy, 1),
          );

          for (final (size, scale) in [
            (const Size(375, 812), 1.0),
            (const Size(320, 568), 2.0),
            (const Size(430, 932), 2.0),
          ]) {
            t.view.physicalSize = size;
            t.platformDispatcher.textScaleFactorTestValue = scale;
            await t.pump();

            final titleRect = t.getRect(titleFinder);
            final homeRect = t.getRect(homeButton);
            final soundRect = t.getRect(soundButton);
            final appBarRect = t.getRect(find.byType(AppBar));
            final paragraph = t.renderObject<RenderParagraph>(titleFinder);
            expect(paragraph.didExceedMaxLines, isFalse);
            expect(paragraph.textScaler.scale(22), 22 * scale);
            expect(titleRect.left, greaterThanOrEqualTo(appBarRect.left));
            expect(titleRect.right, lessThanOrEqualTo(appBarRect.right));
            expect(homeRect.right, lessThanOrEqualTo(soundRect.left));
            expect(homeRect.width, greaterThanOrEqualTo(48));
            expect(homeRect.height, greaterThanOrEqualTo(48));
            if (size.width == 320) {
              expect(titleRect.top, greaterThanOrEqualTo(appBarRect.bottom));
            }
            expect(homeButton.hitTestable(), findsOneWidget);
            expect(soundButton.hitTestable(), findsOneWidget);
            expect(courseButton.hitTestable(), findsOneWidget);
            expect(
              motivationButton.hitTestable(),
              meal.AppFeatureFlags.motivationMediaAvailable
                  ? findsOneWidget
                  : findsNothing,
            );
            final controls = find.byType(meal_controls.TimerControlBar);
            await t.ensureVisible(controls);
            await t.pump();
            expect(controls.hitTestable(), findsOneWidget);
            expect(t.takeException(), isNull);
          }

          await t.tap(homeButton);
          final resumeButton = find.byKey(
            const ValueKey('activeTimerResumeButton'),
          );
          await settleShared(t, () => resumeButton.evaluate().isNotEmpty);
          expect(app.sessions.handle, same(handle));
          await t.ensureVisible(resumeButton);
          await t.pump();
          await t.tap(resumeButton);
          await settleShared(t, () => titleFinder.evaluate().isNotEmpty);
          expect(homeButton.hitTestable(), findsOneWidget);
        } finally {
          semantics.dispose();
          await finish(t);
        }
      },
    );
  }

  testWidgets('selector retries initialization before enabling either mode', (
    t,
  ) async {
    final release = Completer<void>();
    var attempts = 0;
    await mount(
      t,
      openOnLaunch: (db) async {
        if (++attempts == 1) {
          throw StateError('injected initialization failure');
        }
        await release.future;
        return db;
      },
    );
    try {
      final notice = find.byKey(const ValueKey('sessionInitializationRetry'));
      final retry = find.descendant(
        of: notice,
        matching: find.byType(TextButton),
      );
      await settleShared(t, () => notice.evaluate().isNotEmpty);
      for (final mode in AppMode.values) {
        final card = find.byKey(ValueKey('selectMode_${mode.name}'));
        expect(t.widget<Semantics>(card).properties.enabled, isFalse);
      }
      expect(attempts, 1);
      final invoke = t.widget<TextButton>(retry).onPressed!;
      invoke();
      invoke();
      await drain(t);
      expect(attempts, 2);
      expect(t.widget<TextButton>(retry).onPressed, isNull);
      release.complete();
      await settleShared(t, () => app.isReady);
      await drain(t);
      expect(notice, findsNothing);
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);
      expect(find.byType(daily.HomeScreen), findsOneWidget);
    } finally {
      if (!release.isCompleted) release.complete();
      await finish(t);
    }
  });

  testWidgets('CD-13 disposing the selector clears its navigation reference', (
    t,
  ) async {
    await auditWidget(t, () async {
      expect(app.navigation, isNotNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      expect(app.navigation, isNull);
    });
  });

  testWidgets('HR-03 Daily settings show live pending purchase status', (
    t,
  ) async {
    await auditWidget(t, () async {
      await t.tap(find.byKey(const ValueKey('modeSettingsButton')));
      await drain(t);
      await t.tap(find.byKey(const ValueKey('modeSettings_daily')));
      await drain(t);
      client.emit(
        sharedTestPurchase(status: IapPurchaseStatus.pending, needsAck: false),
      );
      await drain(t);
      final status = find.descendant(
        of: find.byType(daily.SettingsScreen),
        matching: find.byType(SharedPurchaseStatus),
      );
      expect(status, findsOneWidget);
      expect(find.text('구매 승인을 기다리고 있어요.'), findsOneWidget);
    });
  });

  Future<void> passRestoreGate(WidgetTester t) async {
    final question = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          RegExp(r'^\d+ \+ \d+ = \?$').hasMatch(widget.data ?? ''),
    );
    final operands = RegExp(r'\d+').allMatches(t.widget<Text>(question).data!);
    final answer = operands
        .map((m) => int.parse(m.group(0)!))
        .reduce((a, b) => a + b);
    await t.enterText(
      find.byKey(const ValueKey('parentGateAnswerField')),
      '$answer',
    );
    await t.tap(find.byKey(const ValueKey('parentGateContinueButton')));
    await drain(t);
  }

  testWidgets('HR-03 Meal restore gives feedback next to the current view', (
    t,
  ) async {
    await auditWidget(t, () async {
      await t.tap(find.byKey(const ValueKey('modeSettingsButton')));
      await drain(t);
      await t.tap(find.byKey(const ValueKey('modeSettings_mealtime')));
      await drain(t);
      final restore = find.byKey(const ValueKey('settingsRestorePurchaseTile'));
      await t.ensureVisible(restore);
      client.restoreAction = () async =>
          client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await t.tap(restore);
      await drain(t);
      await passRestoreGate(t);
      expect(client.restores, 1);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('차량팩 구매를 복원했어요.'),
        ),
        findsOneWidget,
      );
    });
  });

  for (final mode in AppMode.values) {
    testWidgets('IRV-01 ${mode.name} restore succeeds after a save retry', (
      t,
    ) async {
      await auditWidget(t, () async {
        await t.tap(find.byKey(const ValueKey('modeSettingsButton')));
        await drain(t);
        await t.tap(find.byKey(ValueKey('modeSettings_${mode.name}')));
        await drain(t);
        final restore = find.byKey(
          ValueKey(
            mode == AppMode.daily
                ? 'restorePurchaseSettingsTile'
                : 'settingsRestorePurchaseTile',
          ),
        );
        await t.ensureVisible(restore);

        final before = (await t.runAsync(db.shared.load))!;
        db.onTransactionStage = (stage) {
          if (stage == 'shared') throw StateError('injected save failure');
        };
        final native = Completer<void>();
        client.restoreAction = () {
          client.emit(
            sharedTestPurchase(
              status: IapPurchaseStatus.restored,
              needsAck: false,
            ),
          );
          return native.future;
        };
        await t.tap(restore);
        await drain(t);
        await passRestoreGate(t);
        expect(client.restores, 1);
        expect(app.purchases.state.error?.code, 'purchase_cache_failed');
        expect(app.purchases.state.vehiclePackUnlocked, isFalse);
        final failedSave = (await t.runAsync(db.shared.load))!;
        expect(failedSave.revision, before.revision);

        final result = app.purchases.restoreVehiclePack();
        db.onTransactionStage = null;
        await t.runAsync(app.purchases.recoverPurchases);
        await drain(t);
        expect(app.purchases.state.vehiclePackUnlocked, isTrue);
        final saved = (await t.runAsync(db.shared.load))!;
        expect(saved.revision, before.revision + 1);
        expect(client.completions, 0);
        expect(find.byType(SnackBar), findsNothing);

        native.complete();
        await drain(t);
        final message = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(Text),
        );
        expect(
          (await result, t.widget<Text>(message).data),
          (VehiclePackRestoreResult.restored, '차량팩 구매를 복원했어요.'),
        );
        expect(client.restores, 1);
        expect(client.completions, 0);
      });
    });
  }

  Future<SessionKey> completedResult(
    WidgetTester t,
    AppMode mode, {
    bool awardSticker = false,
  }) async {
    final h = await running(t, mode);
    await t.runAsync(() async {
      if (mode == AppMode.daily) {
        final snapshot = h.dailySnapshot();
        final result = h.daily!.complete().copyWith(
          sessionId: h.key.sessionId,
          receiveSticker: awardSticker,
        );
        await CoordinatedDailyStore(app.sessions).savePendingResult(
          PendingActivityResult(session: snapshot, result: result),
        );
        await app.dailyProgress.recordActivityResult(
          result,
          vehicleId: snapshot.config.vehicleId,
        );
      } else {
        final snapshot = h.mealSnapshot();
        final result = h.meal!
            .complete(mealCompleted: awardSticker)
            .copyWith(sessionId: h.key.sessionId);
        await CoordinatedMealStore(
          app.sessions,
        ).save(snapshot.copyWith(pendingCompletion: result));
        await app.mealProgress.recordMealResult(
          result,
          vehicleId: snapshot.config.vehicleId,
        );
      }
    });
    return h.key;
  }

  for (final active in [false, true]) {
    testWidgets(
      'narrow selector uses the full viewport with ${active ? 'a timer' : 'past results'}',
      (t) async {
        await auditWidget(t, () async {
          await completedResult(t, AppMode.daily);
          if (active) await running(t, AppMode.mealtime);

          const size = Size(320, 568);
          t.view.physicalSize = size;
          t.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await drain(t);

          final selector = find.byType(ModeSelectionScreen);
          final list = find.descendant(
            of: selector,
            matching: find.byType(ListView),
          );
          expect(t.getRect(list), Offset.zero & size);
          for (final mode in AppMode.values) {
            final action = find.byKey(ValueKey('modeEntryAction_${mode.name}'));
            await t.scrollUntilVisible(action, 160);
            await t.pump();
            final bounds = t.getRect(action);
            expect(bounds.top, greaterThanOrEqualTo(0));
            expect(bounds.bottom, lessThanOrEqualTo(size.height));
          }
          final footnote = find.text(ModeTexts.ko.selectorFootnote);
          await t.scrollUntilVisible(footnote, 120);
          await t.pump();
          expect(t.getRect(footnote).bottom, lessThanOrEqualTo(size.height));
          expect(find.textContaining('결과 확인'), findsNothing);
          if (active) {
            final mealEntry = find.byKey(
              const ValueKey('modeEntryAction_mealtime'),
            );
            await t.scrollUntilVisible(mealEntry, -160);
            await t.pump();
            await t.tapAt(t.getCenter(mealEntry));
            await drain(t);
            clock = clock.add(const Duration(hours: 1));
            app.sessions.refreshFromClock();
            await drain(t);
            final button = find.byKey(
              const ValueKey('activeTimerResumeButton'),
            );
            final label = find.descendant(
              of: button,
              matching: find.text('타이머 열기'),
            );
            await t.ensureVisible(button);
            await t.pump();
            expect(t.getRect(button).bottom, lessThanOrEqualTo(size.height));
            expect(
              find.byKey(const ValueKey('sessionAlarmMute')),
              findsNothing,
            );
            final focus = Focus.of(t.element(label));
            final semantics = t.ensureSemantics();
            try {
              focus.requestFocus();
              await t.pump();
              expect(focus.hasPrimaryFocus, isTrue);
              expect(t.getSemantics(label).label, contains('타이머 열기'));
              await t.sendKeyEvent(LogicalKeyboardKey.enter);
              await drain(t);
              expect(find.byType(meal.TimerScreen), findsOneWidget);
            } finally {
              semantics.dispose();
            }
          }
        });
      },
    );
  }

  for (final mode in AppMode.values) {
    final resultType = mode == AppMode.daily
        ? daily.ResultScreen
        : meal.ResultScreen;
    for (final exit in ['home', 'back']) {
      testWidgets('${mode.name} committed result acknowledges only on $exit', (
        t,
      ) async {
        await auditWidget(t, () async {
          final key = await completedResult(t, mode);
          final store = mode == AppMode.daily ? db.daily : db.mealtime;
          expect((await store.outcome(key.sessionId))!.acknowledgedAt, isNull);
          unawaited(reviewUnifiedSession(context(t), key));
          await drain(t);
          expect(find.byType(resultType), findsOneWidget);
          expect((await store.outcome(key.sessionId))!.acknowledgedAt, isNull);
          if (exit == 'home') {
            final home = find.widgetWithText(FilledButton, '홈으로').hitTestable();
            expect(home, findsOneWidget);
            await t.tap(home);
          } else {
            await t.binding.handlePopRoute();
          }
          await drain(t);
          expect(
            (await store.outcome(key.sessionId))!.acknowledgedAt,
            isNotNull,
          );
          expect(app.sessions.outcomes, isEmpty);
          expect(find.byType(resultType), findsNothing);
          expect(
            find.byKey(const ValueKey('activeTimerResumeCard')),
            findsNothing,
          );
          await t.runAsync(() => app.sessions.retryRecovery());
          unawaited(app.navigation!.showSelector());
          await drain(t);
          expect(find.byType(ModeSelectionScreen), findsOneWidget);
          expect(find.byType(resultType), findsNothing);
        });
      });
    }

    testWidgets('${mode.name} shows both past results only in history', (
      t,
    ) async {
      await auditWidget(t, () async {
        final first = await completedResult(t, mode);
        final second = await completedResult(t, mode);
        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        const locale = Locale('ko');
        final pastResultCopy = find.textContaining(
          RegExp('결과 확인|확인할 결과|결과를 확인해 주세요'),
        );
        await drain(t);
        expect(app.sessions.outcomes, hasLength(2));
        expect(pastResultCopy, findsNothing);
        unawaited(reviewUnifiedSession(context(t), second));
        await drain(t);
        expect(find.byType(resultType), findsOneWidget);
        expect((await store.outcome(second.sessionId))!.acknowledgedAt, isNull);
        await t.binding.handlePopRoute();
        await drain(t);
        expect(app.sessions.outcomes.single.key, first);
        expect((await store.outcome(first.sessionId))!.acknowledgedAt, isNull);
        expect(
          (await store.outcome(second.sessionId))!.acknowledgedAt,
          isNotNull,
        );
        expect(pastResultCopy, findsNothing);
        expect(
          find.byKey(const ValueKey('activeTimerResumeCard')),
          findsNothing,
        );

        final history = find.text(
          mode == AppMode.daily
              ? daily.AppTexts.forLocale(locale).home.progressTitle('하루')
              : meal.AppTexts.forLocale(locale).home.progressTitle('하루'),
        );
        await t.ensureVisible(history);
        await t.tap(history);
        await drain(t);
        for (final key in [first, second]) {
          final deletePrefix = mode == AppMode.daily
              ? 'deleteActivityHistoryEntry'
              : 'deleteMealHistoryEntry';
          final entry = find.byKey(ValueKey('$deletePrefix-${key.sessionId}'));
          await t.scrollUntilVisible(entry, 100);
          expect(entry, findsOneWidget);
        }
      });
    });

    testWidgets('${mode.name} confirmed result retries only from its home', (
      t,
    ) async {
      await auditWidget(t, () async {
        final handle = await running(t, mode);
        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        db.onTransactionStage = (stage) {
          if (stage == 'completionProgress') {
            throw StateError('injected result write failure');
          }
        };
        await t.runAsync(() async {
          if (mode == AppMode.daily) {
            final result = handle.daily!.complete().copyWith(
              sessionId: handle.key.sessionId,
              receiveSticker: true,
            );
            final activeStore = CoordinatedDailyStore(app.sessions);
            await activeStore.savePendingResult(
              PendingActivityResult(
                session: handle.dailySnapshot(),
                result: result,
              ),
            );
            await activeStore.updatePendingResultIfSessionMatches(
              handle.key.sessionId,
              result,
            );
          } else {
            final result = handle.meal!
                .complete(mealCompleted: true)
                .copyWith(sessionId: handle.key.sessionId);
            await CoordinatedMealStore(
              app.sessions,
            ).save(handle.mealSnapshot().copyWith(pendingCompletion: result));
          }
          await expectLater(
            app.sessions.retryRecovery(expectedKey: handle.key),
            throwsStateError,
          );
        });
        expect(app.sessions.active?.pendingResult?['confirmed'], isTrue);
        expect(await store.outcome(handle.key.sessionId), isNull);

        final notice = find.byKey(ValueKey(handle.key));
        expect(notice, findsNothing);
        unawaited(
          app.navigation!.selectMode(
            mode == AppMode.daily ? AppMode.mealtime : AppMode.daily,
          ),
        );
        await drain(t);
        expect(notice, findsNothing);
        await t.tap(find.byKey(const ValueKey('switchModeButton')));
        await drain(t);
        final retry = find.descendant(
          of: notice,
          matching: find.byType(TextButton),
        );
        await t.ensureVisible(retry);
        await t.tap(retry);
        await drain(t);
        expect(notice, findsOneWidget);
        expect(await store.outcome(handle.key.sessionId), isNull);

        db.onTransactionStage = null;
        await t.tap(retry);
        await drain(t);
        expect(notice, findsNothing);
        expect(app.sessions.active, isNull);
        expect(
          (await store.outcome(handle.key.sessionId))?.status,
          OutcomeStatus.completed,
        );
        await t.runAsync(() => app.sessions.retryRecovery());
        if (mode == AppMode.daily) {
          final snapshot = (await t.runAsync(app.dailyProgress.loadSnapshot))!;
          expect(snapshot.history.single.id, handle.key.sessionId);
          expect(snapshot.inventory, hasLength(1));
        } else {
          final snapshot = (await t.runAsync(app.mealProgress.loadSnapshot))!;
          expect(snapshot.history.single.id, handle.key.sessionId);
          expect(snapshot.inventory, hasLength(1));
        }
      });
    });

    testWidgets(
      'CD-11 ${mode.name} Home then new start uses the latest entitled profile',
      (t) async {
        await auditWidget(t, () async {
          final key = await completedResult(t, mode, awardSticker: true);
          final store = mode == AppMode.daily ? db.daily : db.mealtime;
          final history = (await store.outcome(key.sessionId))!;
          await t.runAsync(
            () => app.saveProfile({
              'childName': '새 이름',
              'vehicleId': 'bus',
            }, baseline: app.presentationProfile),
          );
          // Daily uses an owned bus. Meal must fall back from the same locked vehicle.
          if (mode == AppMode.daily) {
            client.emit(sharedTestPurchase());
            await drain(t);
            expect(app.purchases.state.vehiclePackUnlocked, isTrue);
          }
          unawaited(reviewUnifiedSession(context(t), key));
          await drain(t);
          expect(find.byType(resultType), findsOneWidget);
          final home = find.widgetWithText(FilledButton, '홈으로').hitTestable();
          expect(home, findsOneWidget);
          await t.tap(home);
          await drain(t);
          expect(find.byType(resultType), findsNothing);
          expect(
            find.byType(
              mode == AppMode.daily ? daily.HomeScreen : meal.HomeScreen,
            ),
            findsOneWidget,
          );
          expect(app.sessions.active, isNull);
          expect(app.sessions.outcomes, isEmpty);

          if (mode == AppMode.daily) {
            final create = find.byKey(const ValueKey('createTimerButton'));
            await t.ensureVisible(create);
            await t.tap(create);
            await drain(t);
            final start = find.byKey(const ValueKey('timerBuilderStartButton'));
            await t.ensureVisible(start);
            await t.tap(start);
          } else {
            final course = find.text('15분');
            await t.ensureVisible(course);
            await t.tap(course);
            await drain(t);
            final start = find.byKey(
              const ValueKey('randomStartMealIngredientsButton'),
            );
            await t.ensureVisible(start);
            await t.tap(start);
          }
          await settleShared(t, () => app.sessions.active != null);
          final active = (await db.loadSession()).active!;
          expect(active.key, isNot(key));
          expect(active.key.mode, mode);
          expect(active.config['childName'], '새 이름');
          expect(
            active.config['vehicleId'],
            mode == AppMode.daily ? 'bus' : 'motorcycle',
          );
          if (mode == AppMode.daily) {
            final selected = (await SqliteDailyServices(
              db,
            ).recentTimer.load())!;
            expect(active.config['activityId'], selected.activityId);
            expect(
              active.config['durationMs'],
              selected.duration.inMilliseconds,
            );
            expect(
              (await app.dailyProgress.loadSnapshot()).inventory.single.count,
              1,
            );
          } else {
            expect(
              active.config['durationMs'],
              const Duration(minutes: 15).inMilliseconds,
            );
            expect(
              (await app.mealProgress.loadSnapshot()).inventory.single.count,
              1,
            );
          }
          final original = (await store.outcome(key.sessionId))!;
          expect(original.config, history.config);
          expect(original.result, history.result);
        });
      },
    );

    testWidgets('HR-02 ${mode.name} result rebuild retains its lease', (
      t,
    ) async {
      await auditWidget(t, () async {
        final key = await completedResult(t, mode);
        unawaited(reviewUnifiedSession(context(t), key));
        await drain(t);
        final result = find.byType(resultType);
        PresentationLease lease() =>
            (mode == AppMode.daily
                    ? t.widget<daily.ResultScreen>(result).orientationService
                    : t.widget<meal.ResultScreen>(result).orientationService)
                as PresentationLease;
        final first = lease();
        final route = ModalRoute.of(t.element(result))!;
        route.changedExternalState();
        await drain(t);
        expect(lease(), same(first));
        expect(first.isCurrent, isTrue);
      });
    });
  }

  for (final choice in [
    'sessionStay',
    'sessionReview',
    'dismissDialog',
    'reservationFailure',
    'recentWriteFailure',
    'sessionReplace',
  ]) {
    testWidgets('CD-12 recent only changes on reservation after $choice', (
      t,
    ) async {
      await auditWidget(t, () async {
        final runningMeal = await running(t, AppMode.mealtime);
        final recent = SqliteDailyServices(db).recentTimer;
        await t.runAsync(
          () => recent.save(
            ActivityTimerPreset(
              activityId: 'brushing',
              duration: const Duration(minutes: 9),
              markerMode: dailyConfig.markerMode,
              updatedAt: clock,
            ),
          ),
        );
        await t.tap(find.byKey(const ValueKey('selectMode_daily')));
        await drain(t);
        final builder = find.byKey(const ValueKey('createTimerButton'));
        await t.ensureVisible(builder);
        await t.tap(builder);
        await drain(t);
        final start = find.byKey(const ValueKey('timerBuilderStartButton'));
        await t.ensureVisible(start);
        await t.tap(start);
        await drain(t);
        if (choice == 'dismissDialog') {
          Navigator.of(t.element(find.byType(AlertDialog))).pop();
        } else if (choice == 'reservationFailure') {
          db.onTransactionStage = (stage) {
            if (stage == 'replacement') throw StateError('reservation failure');
          };
          await t.tap(find.byKey(const ValueKey('sessionReplace')));
        } else if (choice == 'recentWriteFailure') {
          db.onTransactionStage = (stage) {
            if (stage == 'presets') throw StateError('recent write failure');
          };
          await t.tap(find.byKey(const ValueKey('sessionReplace')));
        } else {
          await t.tap(find.byKey(ValueKey(choice)));
        }
        await drain(t);
        db.onTransactionStage = null;
        final saved = (await recent.load())!;
        if (choice == 'sessionReplace') {
          expect(app.sessions.active!.key.mode, AppMode.daily);
          expect(
            saved.duration.inMilliseconds,
            app.sessions.active!.config['durationMs'],
          );
          expect(saved.updatedAt, isNot(clock));
        } else {
          expect(saved.duration, const Duration(minutes: 9));
          expect(saved.updatedAt, clock);
          if (choice == 'recentWriteFailure') {
            expect(app.sessions.active?.key.mode, AppMode.daily);
            expect(find.byType(daily.TimerScreen), findsOneWidget);
          } else {
            expect(app.sessions.active?.key, runningMeal.key);
          }
        }
      });
    });
  }

  testWidgets('CD-01 Daily sound change permits durable early completion', (
    t,
  ) async {
    await auditWidget(t, () async {
      final h = await running(t, AppMode.daily, sound: true);
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      await t.tap(find.byIcon(Icons.volume_up_rounded));
      await drain(t);
      await t.tap(find.byIcon(Icons.volume_off_rounded));
      await drain(t);
      final active = (await db.loadSession()).active!;
      expect(active.config['soundEnabled'], isTrue);
      expect(
        (active.motivationState['runtimeSettings'] as Map)['rideMuted'],
        isFalse,
      );

      clock = clock.add(const Duration(minutes: 1));
      app.sessions.refreshFromClock();
      await t.pump();
      t
          .widget<daily_controls.TimerControlBar>(
            find.byType(daily_controls.TimerControlBar),
          )
          .onComplete!();
      await t.pump();
      await t.tap(find.byType(FilledButton).last);
      await drain(t);
      await t.pump(const Duration(seconds: 10));
      await settleShared(
        t,
        () => find.byType(daily.ResultScreen).evaluate().isNotEmpty,
      );

      expect(app.sessions.active?.phase, SessionPhase.awaitingStickerChoice);
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      expect(
        t
            .widget<daily.ResultScreen>(find.byType(daily.ResultScreen))
            .config
            .soundEnabled,
        isTrue,
      );
      await settleShared(
        t,
        () => find.text('이번엔 차량 스티커 받지 않기').evaluate().isNotEmpty,
      );
      await t.tap(find.text('이번엔 차량 스티커 받지 않기'));
      await drain(t);
      expect(
        (await db.daily.outcome(h.key.sessionId))?.status,
        OutcomeStatus.completed,
      );
      final progress = await app.dailyProgress.loadSnapshot();
      expect(progress.history.single.id, h.key.sessionId);
      expect(progress.inventory, isEmpty);
    });
  });

  testWidgets('CD-01 Daily can award a sticker after muted arrival', (t) async {
    await auditWidget(t, () async {
      final h = await running(t, AppMode.daily, sound: true);
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      await t.tap(find.byIcon(Icons.volume_up_rounded));
      await drain(t);
      final original = (await db.loadSession()).active!;
      expect(original.config['soundEnabled'], isTrue);
      expect(
        (original.motivationState['runtimeSettings'] as Map)['rideMuted'],
        isTrue,
      );

      clock = clock.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      final arrive = find.byKey(const ValueKey('arrivalPrimaryButton'));
      await settleShared(t, () => arrive.evaluate().isNotEmpty);
      await t.tap(arrive);
      final choose = find.text('차량 스티커 받기');
      await settleShared(t, () => choose.evaluate().isNotEmpty);
      expect(
        t
            .widget<daily.ResultScreen>(find.byType(daily.ResultScreen))
            .config
            .effectsAudible,
        isFalse,
      );
      await t.tap(choose);
      await settleShared(t, () => app.sessions.active == null);

      final outcome = (await db.daily.outcome(h.key.sessionId))!;
      expect(outcome.status, OutcomeStatus.completed);
      expect(outcome.config, original.config);
      expect(outcome.presentationConfig['rideMuted'], isTrue);
      final progress = await app.dailyProgress.loadSnapshot();
      expect(
        progress.history.single.actualDuration,
        Duration(milliseconds: original.config['durationMs'] as int),
      );
      expect(progress.inventory.single.count, 1);
    });
  });

  testWidgets('CD-14 Daily completion persists once and finishes its drive', (
    t,
  ) async {
    await auditWidget(t, () async {
      final h = await running(t, AppMode.daily);
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      clock = clock.add(const Duration(minutes: 1));
      app.sessions.refreshFromClock();
      await t.pump();
      final complete = t
          .widget<daily_controls.TimerControlBar>(
            find.byType(daily_controls.TimerControlBar),
          )
          .onComplete!;
      complete();
      await drain(t);
      final before = sessions.viewWriteRequests;
      final release = Completer<void>();
      sessions.holdWrite = release.future;
      try {
        await t.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          ),
        );
        await settleShared(t, () => sessions.heldWrites == 1);
        expect(sessions.heldWrites, 1);
        expect((await db.loadSession()).active!.pendingResult, isNull);
        // Also exercise a callback retained from the frame before the save.
        complete();
        await t.pump();
      } finally {
        release.complete();
        await drain(t);
      }

      expect(sessions.viewWriteRequests - before, 1);
      expect(find.byType(daily.TimerScreen), findsOneWidget);
      expect(find.byType(daily.ResultScreen), findsNothing);
      await t.pump(const Duration(seconds: 10));
      await settleShared(
        t,
        () => find.byType(daily.ResultScreen).evaluate().isNotEmpty,
      );
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      expect(app.sessions.active?.phase, SessionPhase.awaitingStickerChoice);
    });
  });

  testWidgets('CD-14 Daily retries the same failed completion once', (t) async {
    await auditWidget(t, () async {
      final h = await running(t, AppMode.daily);
      unawaited(reviewUnifiedSession(context(t), h.key));
      await drain(t);
      final finishedAt = clock.add(const Duration(minutes: 1));
      clock = finishedAt;
      app.sessions.refreshFromClock();
      await t.pump();
      final before = sessions.viewWriteRequests;
      var pendingWrites = 0;
      db.onTransactionStage = (stage) {
        if (stage == 'session' && pendingWrites++ == 0) {
          throw StateError('injected pending write failure');
        }
      };
      t
          .widget<daily_controls.TimerControlBar>(
            find.byType(daily_controls.TimerControlBar),
          )
          .onComplete!();
      await drain(t);
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await drain(t);
      expect(pendingWrites, 1);
      expect((await db.loadSession()).active!.pendingResult, isNull);
      expect(find.byType(daily.ResultScreen), findsNothing);

      clock = clock.add(const Duration(seconds: 10));
      await t.tap(find.byType(SnackBarAction));
      await settleShared(
        t,
        () => find.byType(daily.ResultScreen).evaluate().isNotEmpty,
      );
      expect(pendingWrites, 2);
      expect(sessions.viewWriteRequests - before, 2);

      final result = t
          .widget<daily.ResultScreen>(find.byType(daily.ResultScreen))
          .result;
      expect(result.sessionId, h.key.sessionId);
      expect(result.endedAt, finishedAt);
      expect(app.sessions.active?.phase, SessionPhase.awaitingStickerChoice);
    });
  });

  testWidgets('CD-03 a stale Daily cancel dialog preserves the replacement', (
    t,
  ) async {
    await auditWidget(t, () async {
      final original = await running(t, AppMode.daily);
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);
      await t.tap(find.byKey(const ValueKey('activeTimerCancelButton')));
      await drain(t);
      final replacement = (await t.runAsync(
        () => app.sessions.prepare(
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(dailyConfig),
          replacing: original.key,
          expectedRevision: app.sessions.revision,
        ),
      ))!;
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await drain(t);

      expect((await db.loadSession()).active?.key, replacement.key);
      expect(await db.daily.outcome(replacement.key.sessionId), isNull);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets(
    'CD-04 Meal long preview retry releases the previous controller',
    (t) async {
      await auditWidget(t, () async {
        var beginAttempts = 0;
        db.onTransactionStage = (stage) {
          if (stage == 'beginPrepared' && ++beginAttempts == 1) {
            throw StateError('injected begin failure');
          }
        };
        final created = <AnimationController>{};
        final disposed = <Object>{};
        void onAllocation(ObjectEvent event) {
          final object = event.object;
          if (event is ObjectCreated &&
              object is AnimationController &&
              object.duration == const Duration(seconds: 2)) {
            created.add(object);
          } else if (event is ObjectDisposed && created.contains(object)) {
            disposed.add(object);
          }
        }

        FlutterMemoryAllocations.instance.addListener(onAllocation);
        try {
          unawaited(
            startUnifiedTimer(
              context(t),
              AppMode.mealtime,
              ActiveMealTimerSession.encodeConfig(
                mealConfig.copyWith(duration: const Duration(minutes: 10)),
              ),
            ),
          );
          await settleShared(
            t,
            () => find.byType(SnackBarAction).evaluate().isNotEmpty,
          );
          expect(beginAttempts, 1);
          final key = app.sessions.active!.key;
          final firstPreview = created.single;
          await t.tap(find.byType(SnackBarAction));
          await settleShared(
            t,
            () => app.sessions.active?.phase == SessionPhase.running,
          );

          expect(beginAttempts, 2);
          expect((await db.loadSession()).active?.key, key);
          expect(disposed, contains(firstPreview));
          await t.tap(find.byKey(const ValueKey('timerHomeButton')));
          await drain(t);
          expect(find.byType(meal.TimerScreen), findsNothing);
        } finally {
          FlutterMemoryAllocations.instance.removeListener(onAllocation);
        }
      });
    },
  );

  for (final mode in AppMode.values) {
    testWidgets('CD-03 ${mode.name} home can cancel after arrival', (t) async {
      await auditWidget(t, () async {
        final h = await running(t, mode);
        await t.tap(find.byKey(ValueKey('selectMode_${mode.name}')));
        await drain(t);
        final cancel = find.byKey(const ValueKey('activeTimerCancelButton'));
        expect(cancel, findsOneWidget);
        final before = app.sessions.revision;
        clock = clock.add(const Duration(hours: 1));
        app.sessions.refreshFromClock();
        await drain(t);
        expect(app.sessions.active?.phase, SessionPhase.arrived);
        expect(app.sessions.revision, greaterThan(before));
        expect(find.text('시간이 끝났어요'), findsOneWidget);
        expect(find.text('타이머 열기'), findsOneWidget);

        await t.ensureVisible(cancel);
        await t.tap(cancel);
        await t.pumpAndSettle();
        await t.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          ),
        );
        await drain(t);

        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        expect(t.takeException(), isNull);
        expect((await db.loadSession()).active, isNull);
        expect(
          (await store.outcome(h.key.sessionId))?.status,
          OutcomeStatus.canceled,
        );
      });
    });

    testWidgets('CD-04 ${mode.name} can leave if begin retry is dismissed', (
      t,
    ) async {
      await auditWidget(t, () async {
        var failures = 0;
        db.onTransactionStage = (stage) {
          if (stage == 'beginPrepared' && failures++ == 0) {
            throw StateError('injected begin failure');
          }
        };
        unawaited(
          startUnifiedTimer(
            context(t),
            mode,
            mode == AppMode.daily
                ? ActiveActivityTimerSession.encodeConfig(dailyConfig)
                : ActiveMealTimerSession.encodeConfig(
                    mealConfig.copyWith(duration: const Duration(minutes: 5)),
                  ),
          ),
        );
        await settleShared(
          t,
          () => find.byType(SnackBarAction).evaluate().isNotEmpty,
        );
        expect(failures, 1);
        final key = app.sessions.active!.key;
        expect(app.sessions.handle!.preparing, isTrue);
        await t.pump(const Duration(seconds: 6));
        expect(find.byType(SnackBarAction), findsOneWidget);
        final snack = find.byType(SnackBar);
        await t.drag(snack, const Offset(0, 200));
        await t.pump(const Duration(milliseconds: 500));
        await drain(t);
        expect(find.byType(SnackBarAction), findsNothing);

        await t.tap(find.byKey(const ValueKey('timerHomeButton')));
        await drain(t);

        expect(app.sessions.active?.key, key);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsNothing);
        expect(app.sessions.handle?.preparing, isTrue);
        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        expect(await store.outcome(key.sessionId), isNull);

        final resume = find.byKey(const ValueKey('activeTimerResumeButton'));
        await t.ensureVisible(resume);
        await t.tap(resume);
        await settleShared(
          t,
          () => app.sessions.active?.phase == SessionPhase.running,
        );
        expect(app.sessions.active?.key, key);
        expect(app.sessions.active?.phase, SessionPhase.running);
        expect(failures, 2);
      });
    });

    testWidgets(
      '${mode.name} merges audio atomically and rejects stale targets',
      (t) async {
        await auditWidget(t, () async {
          await t.runAsync(() async {
            final initial = mode == AppMode.daily
                ? ActiveActivityTimerSession.encodeConfig(dailyConfig)
                : ActiveMealTimerSession.encodeConfig(mealConfig);
            initial.remove('bgmEnabled');
            initial.remove('endAlarmEnabled');
            final handle = await sessions.prepare(mode, initial);
            final generation = handle.attach();
            await sessions.begin(handle, generation);
            clock = clock.add(const Duration(minutes: 1));
            sessions.refreshFromClock();
            final running = sessions.active!;
            final seeded = running.toJson()
              ..['phase'] = SessionPhase.paused.name
              ..['pausedAt'] = clock.toIso8601String()
              ..['totalPausedDurationMs'] = 10000
              ..['motivationState'] = {
                'shownMotivationMilestones': [1],
                'lastMotivationVideoShownAtMs': 20000,
                'motivationScheduleStartedAtMs': 1000,
                'runtimeSettings': {'rideMuted': true, 'bgmYielded': true},
              };
            await sessions.command(() async {
              await db.updateSession(
                SessionEnvelope.fromJson(seeded),
                expectedRevision: sessions.revision,
              );
            });
            final staleDaily = handle.daily == null
                ? null
                : handle.dailySnapshot();
            final staleMeal = handle.meal == null
                ? null
                : handle.mealSnapshot();
            final defaultsBefore = app.modeConfig(mode);

            Future<void> edit(String key, bool value) => app
                .saveModeAudioSetting(mode, key, value, sessionKey: handle.key);
            for (final stage in [
              mode == AppMode.daily ? 'configDaily' : 'configMealtime',
              'configSessionAudio',
            ]) {
              db.onTransactionStage = (writeStage) {
                if (writeStage == stage) throw StateError('rollback $stage');
              };
              await expectLater(edit('soundEnabled', true), throwsStateError);
              expect((await db.loadSession()).active!.toJson(), seeded);
              expect(app.modeConfig(mode), defaultsBefore);
            }
            db.onTransactionStage = null;
            // Simulate failure after the transaction returned but before reload.
            sessions.failSettingsReload = true;
            await edit('soundEnabled', true);
            await app.pendingSettings;
            expect(app.modeConfig(mode)['soundEnabled'], isTrue);
            final committed = sessions.active!;
            expect(
              committed.effectiveConfig,
              containsPair('soundEnabled', true),
            );
            expect(
              committed.effectiveConfig,
              containsPair('bgmEnabled', false),
            );
            expect(
              committed.effectiveConfig,
              containsPair('endAlarmEnabled', false),
            );
            expect(committed.key, running.key);
            expect(committed.config, running.config);
            expect(committed.startedAt, running.startedAt);
            expect(committed.phase, SessionPhase.paused);
            expect(committed.pausedAt, clock);
            expect(committed.totalPausedDurationMs, 10000);
            expect(
              committed.motivationState,
              containsPair('shownMotivationMilestones', [1]),
            );
            expect(committed.effectiveConfig, containsPair('rideMuted', true));
            expect(committed.effectiveConfig, containsPair('bgmYielded', true));

            if (staleDaily != null) {
              await CoordinatedDailyStore(sessions).save(staleDaily);
            } else {
              await CoordinatedMealStore(sessions).save(staleMeal!);
            }
            final afterStaleSave = sessions.active!;
            expect(afterStaleSave.effectiveConfig, committed.effectiveConfig);
            JsonMap withoutRuntime(SessionEnvelope envelope) {
              final json = envelope.toJson();
              (json['motivationState'] as JsonMap).remove('runtimeSettings');
              return json;
            }

            expect(withoutRuntime(afterStaleSave), withoutRuntime(committed));
            final other = mode == AppMode.daily
                ? AppMode.mealtime
                : AppMode.daily;
            await app.saveModeAudioSetting(
              other,
              'endAlarmEnabled',
              true,
              sessionKey: handle.key,
            );
            expect(sessions.active!.toJson(), afterStaleSave.toJson());
            final replacement = await sessions.prepare(
              mode,
              initial,
              replacing: handle.key,
              expectedRevision: sessions.revision,
            );
            handle.detach(generation);
            await edit('endAlarmEnabled', true);
            expect(sessions.active!.key, replacement.key);
            expect(
              sessions.active!.effectiveConfig['endAlarmEnabled'],
              isFalse,
            );
            expect(app.modeConfig(mode)['endAlarmEnabled'], isTrue);
          });
        });
      },
    );

    testWidgets('${mode.name} orders the settings commit and arrival commit', (
      t,
    ) async {
      await auditWidget(t, () async {
        for (final settingsFirst in [true, false]) {
          for (final enabled in [true, false]) {
            final handle = await running(t, mode, sound: !enabled);
            final duration =
                handle.daily?.config.duration ?? handle.meal!.config.duration;
            final initialStarts = alarm.starts;
            final staleDaily = handle.daily == null
                ? null
                : handle.dailySnapshot();
            final staleMeal = handle.meal == null
                ? null
                : handle.mealSnapshot();
            await t.runAsync(() async {
              final beforeArrival = Completer<void>();
              if (settingsFirst) {
                // Expire after the settings command entered the session queue
                // but while its transaction is still open.
                db.onTransactionStage = (stage) {
                  if (stage == 'configSessionAudio') {
                    clock = clock.add(duration);
                    sessions.refreshFromClock();
                    beforeArrival.complete();
                  }
                };
              } else {
                clock = clock.add(duration);
                sessions.refreshFromClock();
                beforeArrival.complete();
              }
              await app.saveModeAudioSetting(
                mode,
                'endAlarmEnabled',
                enabled,
                sessionKey: handle.key,
              );
              await beforeArrival.future;
              await sessions.pendingCommands;
              db.onTransactionStage = null;
              expect(sessions.active!.phase, SessionPhase.arrived);
              if (staleDaily != null) {
                await CoordinatedDailyStore(sessions).save(staleDaily);
              } else {
                await CoordinatedMealStore(sessions).save(staleMeal!);
              }
              expect(sessions.active!.phase, SessionPhase.arrived);
            });
            await drain(t);
            final plays = settingsFirst ? enabled : !enabled;
            expect(alarm.starts - initialStarts, plays ? 1 : 0);
            await t.runAsync(() async {
              await sessions.acknowledgeAlarm(expectedKey: handle.key);
              expect(sessions.active!.alarmAcknowledged, isTrue);
              await app.saveModeAudioSetting(
                mode,
                'endAlarmEnabled',
                !enabled,
                sessionKey: handle.key,
              );
              expect(sessions.active!.alarmAcknowledged, isTrue);
            });
            await drain(t);
            expect(alarm.starts - initialStarts, plays ? 1 : 0);
            await t.runAsync(() => sessions.cancel(handle.key));
            await drain(t);
          }
        }
      });
    });

    testWidgets(
      '${mode.name} keeps completion and rewards after editing audio',
      (t) async {
        await auditWidget(t, () async {
          final h = await running(t, mode);
          await t.runAsync(() async {
            final store = mode == AppMode.daily ? db.daily : db.mealtime;
            final progressBefore = (await store.load()).payload['progress'];
            final dailySnapshot = h.daily == null ? null : h.dailySnapshot();
            final mealSnapshot = h.meal == null ? null : h.mealSnapshot();
            await app.saveModeAudioSetting(
              mode,
              'soundEnabled',
              true,
              sessionKey: h.key,
            );
            expect((await store.load()).payload['progress'], progressBefore);
            expect(await store.outcome(h.key.sessionId), isNull);
            expect(sessions.active!.pendingResult, isNull);
            clock = clock.add(
              h.daily?.config.duration ?? h.meal!.config.duration,
            );
            sessions.refreshFromClock();
            await sessions.pendingCommands;

            if (dailySnapshot != null) {
              final results = CoordinatedDailyStore(sessions);
              final result = h.daily!.complete().copyWith(
                sessionId: h.key.sessionId,
              );
              await results.savePendingResult(
                PendingActivityResult(session: dailySnapshot, result: result),
              );
              final pending = sessions.active!;
              await app.saveModeAudioSetting(
                mode,
                'soundEnabled',
                false,
                sessionKey: h.key,
              );
              expect(sessions.active!.toJson(), pending.toJson());
              final confirmed = result.copyWith(receiveSticker: true);
              await results.savePendingResult(
                PendingActivityResult(
                  session: dailySnapshot,
                  result: confirmed,
                ),
              );
              final awarded = await app.dailyProgress.recordActivityResult(
                confirmed,
                vehicleId: dailySnapshot.config.vehicleId,
              );
              expect(awarded.entry.id, h.key.sessionId);
              expect(awarded.entry.actualDuration, confirmed.actualDuration);
              expect(awarded.entry.startedAt, confirmed.startedAt);
              expect(awarded.awardedRewards, hasLength(1));
              await app.dailyProgress.recordActivityResult(
                confirmed,
                vehicleId: dailySnapshot.config.vehicleId,
              );
              expect(
                (await app.dailyProgress.loadSnapshot()).history,
                hasLength(1),
              );
            } else {
              final result = h.meal!.complete().copyWith(
                sessionId: h.key.sessionId,
              );
              await CoordinatedMealStore(
                sessions,
              ).save(mealSnapshot!.copyWith(pendingCompletion: result));
              final pending = sessions.active!;
              await app.saveModeAudioSetting(
                mode,
                'soundEnabled',
                false,
                sessionKey: h.key,
              );
              expect(sessions.active!.toJson(), pending.toJson());
              final awarded = await app.mealProgress.recordMealResult(
                result,
                vehicleId: mealSnapshot.config.vehicleId,
              );
              expect(awarded.entry.id, h.key.sessionId);
              expect(awarded.entry.actualDuration, result.actualDuration);
              expect(awarded.entry.startedAt, result.startedAt);
              expect(awarded.entry.rewardIds, hasLength(1));
              await app.mealProgress.recordMealResult(
                result,
                vehicleId: mealSnapshot.config.vehicleId,
              );
              expect(
                (await app.mealProgress.loadSnapshot()).history,
                hasLength(1),
              );
            }
            final saved = (await store.outcome(h.key.sessionId))!;
            expect(saved.presentationConfig['soundEnabled'], isTrue);
            expect(sessions.active, isNull);
            expect(app.modeConfig(mode)['soundEnabled'], isFalse);
          });
        });
      },
    );

    testWidgets(
      '${mode.name} rechecks independent audio in the shared compensation queue',
      (t) async {
        await auditWidget(t, () async {
          final handle = await running(t, mode, sound: true);
          final generation = handle.attach();
          final lease = sessions.presentation.acquire();
          final monitor = FakeAudioInterruptionMonitor()
            ..holdReactivations = true;
          final block = Completer<void>();
          var audible = false;
          var queued = false;
          var completed = false;
          final bgm = TimerBgmLifecycleCoordinator(
            monitor: monitor,
            initialLifecycleState: AppLifecycleState.resumed,
            startOrResumeBgm: (current) async =>
                fail('Stale recovery must not play'),
            pauseBgm: () async {},
            stopBgm: () async {},
            readConditions: () => const TimerBgmConditions(
              isDisposing: false,
              soundEnabled: true,
              isStartupPreviewing: false,
              isFinishDriving: false,
              isFinalized: false,
              isRunning: true,
              isPaused: false,
              isStoppedState: false,
            ),
            canDeactivateAudioSessionSafely: () => !audible && lease.isCurrent,
            serializeCompensation: (action) {
              queued = true;
              return sessions.presentationAudio(lease, (_) async {
                await action();
                completed = true;
              });
            },
          );
          try {
            expect(handle.canStartBgm(generation, lease), isTrue);
            monitor.emitBegan();
            await t.pump();
            monitor.emitEnded(shouldResume: true);
            await t.pump();
            final request = monitor.pendingReactivations.single;
            monitor.emitBegan();
            await t.pump();
            unawaited(sessions.presentationAudio(lease, (_) => block.future));
            request.completer.complete(true);
            await t.pump();
            expect(queued, isTrue);
            audible = true;
            block.complete();
            await settleShared(t, () => completed);
            expect(
              monitor.calls.where(
                (c) => c.startsWith('deactivateAudioSession'),
              ),
              isEmpty,
            );
            expect(monitor.deactivatedIds, isEmpty);
          } finally {
            if (!block.isCompleted) block.complete();
            bgm.dispose();
            handle.detach(generation);
            expect(handle.canStartBgm(generation, lease), isFalse);
            await monitor.dispose();
          }
        });
      },
    );

    testWidgets('${mode.name} applies audio settings to the existing timer', (
      t,
    ) async {
      await auditWidget(t, () async {
        final handle = await running(t, mode);
        final before = app.sessions.active!;
        await t.tap(find.byKey(ValueKey('selectMode_${mode.name}')));
        await drain(t);
        final settings = find.byKey(const ValueKey('modeSettingsButton'));
        final hint = find.byKey(const ValueKey('activeTimerAudioHint'));
        final back = find.byType(BackButton);
        final bgm = find.byKey(const ValueKey('bgmEnabledSetting'));
        final effects = find.byKey(const ValueKey('soundEnabledSetting'));
        final endAlarm = find.byKey(const ValueKey('endAlarmEnabledSetting'));
        final sound = find.byKey(const ValueKey('timerSoundToggleButton'));
        final home = find.byKey(const ValueKey('timerHomeButton'));
        final resume = find.byKey(const ValueKey('activeTimerResumeButton'));

        Future<void> openSettings() async {
          await t.tap(settings);
          await drain(t);
          expect(hint, findsOneWidget);
        }

        Future<void> openTimer() async {
          await t.tap(back);
          await t.pumpAndSettle();
          await t.ensureVisible(resume);
          await t.tap(resume);
          await drain(t);
          expect(home, findsOneWidget);
        }

        await openSettings();
        await t.ensureVisible(bgm);
        // Fire consecutive toggles without waiting for either transaction.
        t.widget<SwitchListTile>(bgm).onChanged!(true);
        t.widget<SwitchListTile>(effects).onChanged!(true);
        t.widget<SwitchListTile>(effects).onChanged!(false);
        await openTimer();
        expect(app.sessions.handle, same(handle));
        expect(app.sessions.active!.startedAt, before.startedAt);
        expect(app.sessions.active!.effectiveConfig['soundEnabled'], isFalse);
        expect(alarm.bgmPlaying, isTrue);
        expect(
          find.descendant(
            of: sound,
            matching: find.byIcon(Icons.volume_up_rounded),
          ),
          findsOneWidget,
        );

        final start = Completer<void>();
        final stop = Completer<void>();
        alarm.holdBgmStart = start.future;
        alarm.holdBgmStop = stop.future;
        void setBgm(bool value) {
          unawaited(
            app.saveModeAudioSetting(
              mode,
              'bgmEnabled',
              value,
              sessionKey: handle.key,
            ),
          );
        }

        try {
          setBgm(false);
          await settleShared(t, () => alarm.waitingForBgmStop);
          final startsBeforeRelease = alarm.bgmStarts;
          setBgm(true);
          await settleShared(
            t,
            () => app.sessions.active!.effectiveConfig['bgmEnabled'] == true,
          );
          expect(alarm.bgmStarts, startsBeforeRelease);
          stop.complete();
          await settleShared(t, () => alarm.waitingForBgmStart);
          setBgm(false);
          await settleShared(
            t,
            () => app.sessions.active!.effectiveConfig['bgmEnabled'] == false,
          );
          expect(alarm.bgmPlaying, isFalse);
        } finally {
          if (!stop.isCompleted) stop.complete();
          start.complete();
        }
        await drain(t);
        expect(alarm.bgmPlaying, isFalse);

        // Hold a different command so OFF commits before the queued start runs.
        final block = Completer<void>();
        final waiting = sessions.presentationAudio(
          sessions.lastLease!,
          (_) => block.future,
        );
        final prior = alarm.bgmStarts;
        final queued = sessions.queuedStarts;
        try {
          setBgm(true);
          await settleShared(t, () => sessions.queuedStarts > queued);
          setBgm(false);
          await settleShared(
            t,
            () => sessions.active!.effectiveConfig['bgmEnabled'] == false,
          );
          expect(alarm.bgmStarts, prior);
        } finally {
          block.complete();
        }
        await t.pump();
        await drain(t);
        await waiting;
        expect(alarm.bgmStarts, prior, reason: 'No queued BGM start after OFF');
        expect(alarm.bgmPlaying, isFalse);
        expect(
          find.descendant(
            of: sound,
            matching: find.byIcon(Icons.volume_off_rounded),
          ),
          findsOneWidget,
        );

        await t.tap(home);
        await drain(t);
        await openSettings();
        await t.ensureVisible(endAlarm);
        t.widget<SwitchListTile>(endAlarm).onChanged!(true);
        await openTimer();
        expect(alarm.bgmPlaying, isFalse);
        expect(alarm.starts, 0);
        await t.tap(sound);
        await settleShared(
          t,
          () => app.sessions.active!.effectiveConfig['rideMuted'] == true,
        );
        await t.tap(home);
        await drain(t);
        await openSettings();
        await t.ensureVisible(effects);
        t.widget<SwitchListTile>(effects).onChanged!(true);
        t.widget<SwitchListTile>(endAlarm).onChanged!(false);
        await openTimer();
        expect(app.sessions.active!.effectiveConfig['rideMuted'], isTrue);
        expect(app.sessions.active!.effectiveConfig['soundEnabled'], isTrue);
        expect(
          app.sessions.active!.effectiveConfig['endAlarmEnabled'],
          isFalse,
        );
        await t.tap(sound);
        await settleShared(
          t,
          () => app.sessions.active!.effectiveConfig['rideMuted'] == false,
        );
        expect(app.sessions.handle, same(handle));
        expect(alarm.bgmPlaying, isFalse);

        await t.tap(home);
        await drain(t);
        await openSettings();
        await t.ensureVisible(endAlarm);
        t.widget<SwitchListTile>(endAlarm).onChanged!(true);
        await settleShared(
          t,
          () => app.sessions.active!.effectiveConfig['endAlarmEnabled'] == true,
        );
        clock = clock.add(
          handle.daily?.config.duration ?? handle.meal!.config.duration,
        );
        sessions.refreshFromClock();
        await settleShared(t, () => alarm.starts == 1);
        expect(hint, findsNothing);
        t.widget<SwitchListTile>(endAlarm).onChanged!(false);
        await settleShared(
          t,
          () => app.modeConfig(mode)['endAlarmEnabled'] == false,
        );
        expect(app.sessions.active!.effectiveConfig['endAlarmEnabled'], isTrue);
        expect(alarm.starts, 1);
      });
    });

    testWidgets(
      'CD-07 ${mode.name} saves the ride mute without editing defaults',
      (t) async {
        await auditWidget(t, () async {
          final h = await running(t, mode, sound: true);
          final defaults = app.modeConfig(mode);
          unawaited(reviewUnifiedSession(context(t), h.key));
          await drain(t);

          for (final muted in [true, false]) {
            await t.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
            await drain(t);
            final active = (await db.loadSession()).active!;
            final audio = active.effectiveConfig;
            expect(audio['rideMuted'], muted);
            expect(audio['soundEnabled'], isTrue);
            expect(audio['bgmEnabled'], isTrue);
            expect(audio['endAlarmEnabled'], isTrue);
            expect(app.modeConfig(mode), defaults);
          }
        });
      },
    );

    testWidgets('CD-07 ${mode.name} saves ON again while profile changes', (
      t,
    ) async {
      await auditWidget(t, () async {
        final initial = app.modeConfig(mode);
        unawaited(
          app.saveModeConfig(mode, {
            ...initial,
            'soundEnabled': true,
          }, baseline: initial),
        );
        await settleShared(
          t,
          () => app.modeConfig(mode)['soundEnabled'] == true,
        );
        expect(app.modeConfig(mode)['soundEnabled'], isTrue);
        final h = await running(t, mode, sound: true);
        unawaited(reviewUnifiedSession(context(t), h.key));
        await drain(t);
        final previous = app.modeConfig(mode);
        final showRemainingTime = previous['showRemainingTime'] != true;
        await t.tap(find.byIcon(Icons.volume_up_rounded));
        await t.pump();
        unawaited(
          app.saveModeConfig(mode, {
            ...previous,
            'childName': '새 이름',
            'showRemainingTime': showRemainingTime,
          }, baseline: previous),
        );
        await t.tap(find.byIcon(Icons.volume_off_rounded));
        await drain(t);

        final store = mode == AppMode.daily ? db.daily : db.mealtime;
        final settings = (await store.load()).payload['settings'] as Map;
        expect(settings['soundEnabled'], isTrue);
        expect(settings['showRemainingTime'], showRemainingTime);
        expect(
          (await db.shared.load()).payload['profile'],
          containsPair('childName', '새 이름'),
        );
        expect(
          (await db.loadSession()).active!.config['childName'],
          previous['childName'],
        );
      });
    });

    testWidgets('CD-05 ${mode.name} mutes after the clock moves back', (
      t,
    ) async {
      await auditWidget(t, () async {
        final h = await running(t, mode, sound: true);
        if (mode == AppMode.daily) {
          await t.tap(find.byKey(const ValueKey('selectMode_mealtime')));
          await drain(t);
          expect(find.byType(meal.HomeScreen), findsOneWidget);
        } else {
          expect(
            find.byKey(const ValueKey('modeSelectionScreen')),
            findsOneWidget,
          );
        }
        final start = clock;
        clock = start.add(const Duration(hours: 1));
        app.sessions.refreshFromClock();
        await drain(t);
        expect(app.sessions.active?.phase, SessionPhase.arrived);
        expect(alarm.starts, 1);
        clock = start.add(const Duration(minutes: 1));
        app.sessions.refreshFromClock();
        await t.tap(find.byKey(const ValueKey('sessionAlarmMute')));
        await drain(t);

        expect((await db.loadSession()).active?.key, h.key);
        expect((await db.loadSession()).active?.alarmAcknowledged, isTrue);
        expect(alarm.stops, 1);
        final mute = find.byKey(const ValueKey('sessionAlarmMute'));
        expect(mute, findsNothing);
        expect(app.sessions.outcomes, isEmpty);
        expect(
          (await t.runAsync(app.dailyProgress.loadSnapshot))!.inventory,
          isEmpty,
        );
        expect(
          (await t.runAsync(app.mealProgress.loadSnapshot))!.inventory,
          isEmpty,
        );
        unawaited(app.navigation!.selectMode(mode));
        await drain(t);
        final resume = find.byKey(const ValueKey('activeTimerResumeButton'));
        await t.ensureVisible(resume);
        await t.tap(resume);
        await drain(t);
        expect(app.sessions.active?.key, h.key);
        expect(app.sessions.active?.phase, SessionPhase.arrived);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsOneWidget);
        expect(mute, findsNothing);
      });
    });
  }

  testWidgets('CD-05 Meal arrival completion survives a backward clock', (
    t,
  ) async {
    await auditWidget(t, () async {
      final h = await running(t, AppMode.mealtime);
      final start = clock;
      clock = start.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(app.sessions.active?.phase, SessionPhase.arrived);
      final course = h.mealSnapshot().config.duration;
      clock = start.add(course + const Duration(seconds: 30));
      app.sessions.refreshFromClock();
      expect(h.meal!.elapsed, course + const Duration(seconds: 30));
      clock = start.add(const Duration(minutes: 1));
      final snapshot = h.mealSnapshot();
      final result = h.meal!
          .complete(completionStatus: MealCompletionStatus.completedAtArrival)
          .copyWith(sessionId: h.key.sessionId);
      await CoordinatedMealStore(
        app.sessions,
      ).save(snapshot.copyWith(pendingCompletion: result));
      await app.mealProgress.recordMealResult(
        result,
        vehicleId: snapshot.config.vehicleId,
      );
      expect(result.actualDuration, course);
      expect(
        (await db.mealtime.outcome(h.key.sessionId))?.status,
        OutcomeStatus.completed,
      );
    });
  });

  testWidgets('Daily reopens the same arrived session with a portrait course', (
    t,
  ) async {
    const duration = Duration(minutes: 5);
    await mount(t, size: const Size(390, 710), locale: const Locale('en'));
    try {
      final handle = await running(t, AppMode.daily, dailyDuration: duration);
      unawaited(reviewUnifiedSession(context(t), handle.key));
      await drain(t);
      expect(paintedRoadGeometry(t).rowCount, 9);

      await t.tap(find.byKey(const ValueKey('timerHomeButton')));
      await drain(t);
      expect(find.byType(daily.HomeScreen), findsOneWidget);
      expect(find.byType(daily.TimerScreen), findsNothing);

      clock = clock.add(duration);
      app.sessions.refreshFromClock();
      await drain(t);
      expect(app.sessions.active?.phase, SessionPhase.arrived);
      final open = find.byKey(const ValueKey('activeTimerResumeButton'));
      expect(
        find.descendant(of: open, matching: find.text('Open timer')),
        findsOneWidget,
      );
      await t.ensureVisible(open);
      await t.tap(open);
      await drain(t);

      final timer = t.widget<daily.TimerScreen>(find.byType(daily.TimerScreen));
      expect(timer.sessionHandle?.key, handle.key);
      expect((await db.loadSession()).active?.key, handle.key);
      expect(paintedRoadGeometry(t).rowCount, 9);
      expect(t.widget<RoadView>(find.byType(RoadView)).vehicleProgress, 1);
      expect(find.byKey(const ValueKey('arrivalActionPanel')), findsOneWidget);
    } finally {
      await finish(t);
    }
  });

  testWidgets('CD-06 a failed alarm leaves the session review action visible', (
    t,
  ) async {
    await auditWidget(t, () async {
      await running(t, AppMode.daily, sound: true);
      alarm.failStart = true;
      clock = clock.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(alarm.starts, 1);
      expect(app.sessions.active?.phase, SessionPhase.arrived);
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);

      expect(
        find.byKey(const ValueKey('activeTimerResumeButton')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('sessionAlarmMute')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sessionUnscopedRecoveryRetry')),
        findsNothing,
      );
    });
  });

  testWidgets('alarm notice follows foreground, timer pages and session keys', (
    t,
  ) async {
    await auditWidget(t, () async {
      final mute = find.byKey(const ValueKey('sessionAlarmMute'));
      final old = await running(t, AppMode.daily, sound: true);
      unawaited(reviewUnifiedSession(context(t), old.key));
      await drain(t);
      final timerContext = t.element(find.byType(daily.TimerScreen));
      unawaited(
        showDialog<void>(
          context: timerContext,
          builder: (_) => const AlertDialog(content: Text('Timer dialog')),
        ),
      );
      await drain(t);
      clock = clock.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(alarm.starts, 1);
      expect(mute, findsNothing);
      await t.binding.handlePopRoute();
      await drain(t);
      expect(mute, findsNothing);
      unawaited(app.navigation!.showSelector());
      await drain(t);

      expect(mute, findsOneWidget);
      app.sessions.setForeground(false);
      await drain(t);
      expect(mute, findsNothing);
      app.sessions.setForeground(true);
      await drain(t);
      expect(mute, findsOneWidget);
      await t.pump();
      expect(mute, findsOneWidget);
      final staleMute = t.widget<TextButton>(mute).onPressed!;
      await t.runAsync(() => app.sessions.cancel(old.key));
      await drain(t);
      final next = await running(t, AppMode.mealtime, sound: true);
      clock = clock.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      await drain(t);
      staleMute();
      await drain(t);
      expect(app.sessions.active?.key, next.key);
      expect(app.sessions.active?.alarmAcknowledged, isFalse);
      expect(mute, findsOneWidget);
    });
  });

  testWidgets('CD-06 retries failed alarm start and stop independently', (
    t,
  ) async {
    await auditWidget(t, () async {
      await running(t, AppMode.daily, sound: true);
      alarm.failStart = true;
      clock = clock.add(const Duration(hours: 1));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(alarm.starts, 1);
      expect(app.sessions.error, isNull);

      alarm.failStart = false;
      app.sessions.setForeground(true);
      await drain(t);
      expect(alarm.starts, 2);
      alarm.failStop = true;
      unawaited(app.sessions.acknowledgeAlarm());
      await drain(t);
      expect(alarm.stops, 1);
      expect(app.sessions.active?.alarmAcknowledged, isTrue);
      expect(app.sessions.error, isNull);

      alarm.failStop = false;
      app.sessions.setForeground(true);
      await drain(t);
      expect(alarm.stops, 2);
      expect(alarm.starts, 2);
    });
  });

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

    testWidgets('${mode.name} failed pause stays on timer and retries pause', (
      t,
    ) async {
      await auditWidget(t, () async {
        final handle = await running(t, mode);
        unawaited(reviewUnifiedSession(context(t), handle.key));
        await drain(t);

        sessions.writeFailure = StateError('injected pause save failure');
        final pause = mode == AppMode.daily
            ? t
                  .widget<daily_controls.TimerControlBar>(
                    find.byType(daily_controls.TimerControlBar),
                  )
                  .onPauseResume!
            : t
                  .widget<meal_controls.TimerControlBar>(
                    find.byType(meal_controls.TimerControlBar),
                  )
                  .onPauseResume!;
        pause();
        await drain(t);
        expect(app.sessions.active?.phase, SessionPhase.running);
        expect(find.byKey(const ValueKey('timerHomeButton')), findsOneWidget);

        sessions.writeFailure = null;
        await t.tap(find.byType(SnackBarAction));
        await drain(t);
        expect(app.sessions.active?.key, handle.key);
        expect(app.sessions.active?.phase, SessionPhase.paused);
        expect(find.byType(SnackBarAction), findsNothing);
      });
    });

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
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await drain(t);
      final resume = find.byKey(const ValueKey('activeTimerResumeButton'));
      expect(resume, findsNothing);
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await drain(t);
      await t.ensureVisible(resume);
      await t.tap(resume);
      await drain(t);
      expect(app.sessions.active?.key, h.key);
      expect(app.sessions.active?.phase, SessionPhase.paused);
      expect(
        find.byType(
          mode == AppMode.daily ? daily.TimerScreen : meal.TimerScreen,
        ),
        findsOneWidget,
      );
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
      expect(
        find.byKey(const ValueKey('activeTimerAudioHint')),
        mode == AppMode.daily ? findsOneWidget : findsNothing,
      );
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
      expect(find.byType(ModeSelectionScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('activeTimerResumeCard')), findsNothing);
      expect((await SharedPreferences.getInstance()).getKeys(), {
        'legacySentinel',
      });
      await finish(t);
    },
  );
  testWidgets('stale home and conflict actions cannot open a replacement', (
    t,
  ) async {
    await auditWidget(t, () async {
      final previous = await running(t, AppMode.daily);
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);
      final resume = find.byKey(const ValueKey('activeTimerResumeButton'));
      final oldOpen = t.widget<AppBouncyButton>(resume).onPressed!;
      final home = t.element(find.byType(daily.HomeScreen));
      unawaited(
        startUnifiedTimer(
          home,
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(mealConfig),
        ),
      );
      await drain(t);
      await t.runAsync(() => app.sessions.cancel(previous.key));
      final next = await running(t, AppMode.mealtime);
      await t.tap(find.byKey(const ValueKey('sessionReview')));
      await drain(t);
      oldOpen();
      await drain(t);
      expect(app.sessions.active?.key, next.key);
      expect(find.byType(daily.HomeScreen), findsOneWidget);
      expect(resume, findsNothing);
      expect(find.byType(meal.TimerScreen), findsNothing);
    });
  });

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
    'selector stays in place and Daily home restores the pending sticker choice',
    (t) async {
      await mount(t);
      final h = await running(t, AppMode.daily);
      clock = clock.add(const Duration(minutes: 30));
      app.sessions.refreshFromClock();
      await drain(t);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      expect(find.byKey(const ValueKey('activeTimerResumeCard')), findsNothing);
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
      await t.tap(find.byKey(const ValueKey('selectMode_daily')));
      await drain(t);
      final choose = find.byKey(const ValueKey('sessionChooseSticker'));
      await t.ensureVisible(choose);
      await t.tap(choose);
      await drain(t);
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      // No automatic award while Daily awaits the explicit sticker choice.
      expect(app.sessions.active!.phase, SessionPhase.awaitingStickerChoice);
      expect(
        (await t.runAsync(() => app.dailyProgress.loadSnapshot()))!.inventory,
        isEmpty,
      );
      await t.binding.handlePopRoute();
      await drain(t);
      expect(choose, findsOneWidget);
      expect(
        find.byKey(const ValueKey('activeTimerCancelButton')),
        findsNothing,
      );
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await drain(t);
      expect(choose, findsNothing);
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await drain(t);
      await t.ensureVisible(choose);
      await t.tap(choose);
      await drain(t);
      expect(find.byType(daily.ResultScreen), findsOneWidget);
      final sticker = find.byKey(const ValueKey('resultGetStickerButton'));
      await t.ensureVisible(sticker);
      await t.tap(sticker);
      await drain(t);
      final progress = (await t.runAsync(app.dailyProgress.loadSnapshot))!;
      expect(progress.history.single.id, h.key.sessionId);
      expect(progress.inventory, hasLength(1));
      await t.binding.handlePopRoute();
      await drain(t);
      expect(choose, findsNothing);
      expect(
        find.byKey(const ValueKey('activeTimerResumeButton')),
        findsNothing,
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
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('sessionReview')),
          matching: find.text('스티커 선택하기'),
        ),
        findsOneWidget,
      );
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
      expect(find.byKey(const ValueKey('activeTimerResumeCard')), findsNothing);
      expect(app.sessions.active!.key, old.key);
      expect(app.sessions.active!.phase, SessionPhase.arrived);
      expect(find.byType(meal.ResultScreen), findsNothing);
      expect(
        (await t.runAsync(() => app.mealProgress.loadSnapshot()))!.inventory,
        isEmpty,
      );
      await t.tap(find.byKey(const ValueKey('selectMode_mealtime')));
      await drain(t);
      final resume = find.byKey(const ValueKey('activeTimerResumeButton'));
      expect(find.text('시간이 끝났어요'), findsOneWidget);
      await t.ensureVisible(resume);
      await t.tap(resume);
      await drain(t);
      expect(find.byType(meal.TimerScreen), findsOneWidget);
      expect(app.sessions.active!.key, old.key);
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

  for (final locale in const [
    Locale('ko'),
    Locale('en'),
    Locale('ja'),
    Locale('es'),
    Locale('pt', 'BR'),
  ]) {
    testWidgets(
      'unified home action buttons fit without truncation for ${locale.toLanguageTag()} on narrow widths and large text',
      (t) async {
        await mount(t, locale: locale, size: const Size(360, 800));
        try {
          for (final mode in AppMode.values) {
            final expectedCancel = mode == AppMode.daily
                ? daily.AppTexts.forLocale(locale).common.cancel
                : meal.AppTexts.forLocale(locale).common.cancel;
            final expectedResume = mode == AppMode.daily
                ? daily.AppTexts.forLocale(locale).home.activeTimerResumeButton
                : meal.AppTexts.forLocale(locale).home.activeTimerResumeButton;
            await running(t, mode);
            app.navigation!.selectMode(mode);
            await drain(t);

            for (final layoutCase in activeTimerCardCases(
              locale,
              unified: true,
            )) {
              t.view.physicalSize = layoutCase.size;
              t.platformDispatcher.textScaleFactorTestValue = layoutCase.scale;
              await drain(t);

              final contextDesc =
                  '${mode.name} ${locale.toLanguageTag()} ${layoutCase.size.width}x${layoutCase.size.height} @${layoutCase.scale}x';
              await expectActiveTimerCardLayout(
                t,
                cancelLabel: expectedCancel,
                resumeLabel: expectedResume,
                layout: layoutCase,
                reason: contextDesc,
              );
            }

            if (locale.languageCode == 'es' || locale.languageCode == 'pt') {
              clock = clock.add(const Duration(hours: 1));
              app.sessions.refreshFromClock();
              await drain(t);
              expect(app.sessions.active?.phase, SessionPhase.arrived);
              await expectActiveTimerCardLayout(
                t,
                cancelLabel: expectedCancel,
                resumeLabel: SessionTexts(t.element(activeTimerCard)).openTimer,
                layout: (
                  size: const Size(320, 800),
                  scale: 2.0,
                  stacked: true,
                  innerWidth: null,
                ),
                reason: '${mode.name} arrived ${locale.toLanguageTag()}',
              );
              if (mode == AppMode.daily) {
                t.view.physicalSize = const Size(390, 844);
                t.platformDispatcher.textScaleFactorTestValue = 1.0;
                await drain(t);
                await Scrollable.ensureVisible(
                  t.element(activeTimerResume),
                  alignment: 0.5,
                );
                await drain(t);
                expect(activeTimerResume.hitTestable(), findsOneWidget);
                await t.tap(activeTimerResume);
                await drain(t);
                expect(find.byType(daily.TimerScreen), findsOneWidget);
                app.navigation!.navigator.pop();
                await t.pumpAndSettle();
                expect(app.sessions.active?.phase, SessionPhase.arrived);
              }
            }

            final key = app.sessions.active!.key;
            await t.runAsync(() => app.sessions.cancel(key));
            await drain(t);
          }
        } finally {
          await finish(t);
        }
      },
    );

    testWidgets(
      'Unified cancel dialogs fit and preserve sessions for ${locale.toLanguageTag()}',
      (t) async {
        await mount(t, locale: locale, size: const Size(320, 568));
        try {
          for (final mode in AppMode.values) {
            final home = mode == AppMode.daily
                ? daily.AppTexts.forLocale(locale).home
                : null;
            final mealHome = meal.AppTexts.forLocale(locale).home;
            for (final (phase, scale) in [
              (SessionPhase.running, 1.3),
              if (locale.languageCode == 'es') (SessionPhase.running, 2.0),
              if (locale.languageCode == 'ko') ...[
                (SessionPhase.paused, 1.3),
                (SessionPhase.arrived, 1.3),
              ],
            ]) {
              t.platformDispatcher.textScaleFactorTestValue = scale;
              unawaited(app.navigation!.showSelector());
              await drain(t);
              final handle = await running(t, mode);
              unawaited(app.navigation!.selectMode(mode));
              if (phase == SessionPhase.paused) {
                await t.runAsync(() async {
                  if (mode == AppMode.daily) {
                    handle.daily!.pause();
                    await CoordinatedDailyStore(app.sessions).save(
                      handle.dailySnapshot().copyWith(
                        state: ActiveActivityTimerSessionState.paused,
                        pausedAt: clock,
                      ),
                    );
                  } else {
                    handle.meal!.pause();
                    await CoordinatedMealStore(app.sessions).save(
                      handle.mealSnapshot().copyWith(
                        state: ActiveMealTimerSessionState.paused,
                        pausedAt: clock,
                      ),
                    );
                  }
                });
              }
              if (phase == SessionPhase.arrived) {
                clock = clock.add(const Duration(hours: 1));
                app.sessions.refreshFromClock();
              }
              await settleShared(t, () => app.sessions.active?.phase == phase);
              final before = (await db.loadSession()).active!;
              expect(before.key, handle.key);
              expect(before.phase, phase);
              final homeScreen = find.byType(
                mode == AppMode.daily ? daily.HomeScreen : meal.HomeScreen,
              );
              expect(homeScreen, findsOneWidget);
              if (activeTimerCancel.evaluate().isEmpty) {
                await t.scrollUntilVisible(
                  activeTimerCancel,
                  200,
                  scrollable: find
                      .descendant(
                        of: homeScreen,
                        matching: find.byType(Scrollable),
                      )
                      .first,
                );
              }
              await expectActiveTimerCancelFlow(
                t,
                keepLabel:
                    home?.activeTimerKeepButton ??
                    mealHome.activeTimerKeepButton,
                confirmLabel:
                    home?.activeTimerCancelButton ??
                    mealHome.activeTimerCancelButton,
                reason:
                    '${mode.name} ${locale.toLanguageTag()} ${phase.name} @${scale}x',
                testImplicitDismissals: locale.languageCode == 'ko',
                settleAfterCancel: () =>
                    settleShared(t, () => app.sessions.active == null),
                expectPreserved: () async {
                  expect(app.sessions.active?.key, before.key);
                  expect(app.sessions.active?.phase, phase);
                  expect(
                    (await db.loadSession()).active?.toJson(),
                    before.toJson(),
                  );
                },
                expectCanceled: () async {
                  expect(app.sessions.active, isNull);
                  expect((await db.loadSession()).active, isNull);
                },
              );
            }
          }
        } finally {
          await finish(t);
        }
      },
    );
  }
}

class _AuditAlarmAudio extends NoopTimerAudioService {
  bool failStart = false;
  bool failStop = false;
  int starts = 0;
  int stops = 0;
  bool bgmPlaying = false;
  bool waitingForBgmStart = false;
  bool waitingForBgmStop = false;
  int bgmStarts = 0;
  Future<void>? holdBgmStart;
  Future<void>? holdBgmStop;

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) async {
    bgmStarts++;
    final gate = holdBgmStart;
    holdBgmStart = null;
    if (gate != null) {
      waitingForBgmStart = true;
      await gate;
      waitingForBgmStart = false;
    }
    bgmPlaying = true;
  }

  @override
  Future<void> pauseBgm() => stopBgm();

  @override
  Future<void> stopBgm() async {
    final gate = holdBgmStop;
    holdBgmStop = null;
    if (gate != null) {
      waitingForBgmStop = true;
      await gate;
      waitingForBgmStop = false;
    }
    bgmPlaying = false;
  }

  @override
  Future<void> stopAll() => stopBgm();

  @override
  Future<void> startTimerEndAlarm() async {
    starts++;
    if (failStart) throw StateError('injected alarm failure');
  }

  @override
  Future<void> stopTimerEndAlarm() async {
    stops++;
    if (failStop) {
      failStop = false;
      throw StateError('injected alarm stop failure');
    }
  }
}

/// Holds only timer presentation writes; the real SQLite adapters still execute.
class _ExitTestCoordinator extends ActiveSessionCoordinator {
  _ExitTestCoordinator(super.database, {super.avatars, super.now, super.audio});
  Future<void>? holdWrite;
  PresentationLease? lastLease;
  int queuedStarts = 0;
  @override
  Future<void> presentationAudio(
    PresentationLease lease,
    Future<void> Function(TimerAudioService) operation, {
    bool requiresForeground = false,
    bool propagateFailure = false,
  }) {
    lastLease = lease;
    if (propagateFailure) queuedStarts++;
    return super.presentationAudio(
      lease,
      operation,
      requiresForeground: requiresForeground,
      propagateFailure: propagateFailure,
    );
  }

  int heldWrites = 0;
  int failedWrites = 0;
  int viewWriteRequests = 0;
  Object? writeFailure;
  bool failSettingsReload = false;

  @override
  Future<T> command<T>(
    Future<T> Function() operation, {
    bool refreshClock = false,
  }) => super.command(() async {
    final value = await operation();
    if (refreshClock && failSettingsReload) {
      failSettingsReload = false;
      throw StateError('injected failure before settings reload');
    }
    return value;
  }, refreshClock: refreshClock);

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
  ) {
    viewWriteRequests++;
    return super.fromView(handle, generation, () => _held(operation));
  }

  @override
  Future<T> fromCurrentView<T>(
    UnifiedSessionHandle handle,
    int generation,
    Future<T> Function() operation,
  ) => super.fromCurrentView(handle, generation, () => _held(operation));
}
