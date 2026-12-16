import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:timey_rider/navigation/app_route_observer.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/timer_screen.dart' as daily;
import 'package:timey_rider/screens/home_screen.dart' as daily;
import 'package:timey_rider/features/mealtime/screens/home_screen.dart' as meal;
import 'package:timey_rider/screens/mode_selection_screen.dart';
import 'package:timey_rider/features/mealtime/screens/timer_screen.dart'
    as meal;
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/local_settings_service.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/session_navigation.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import '../test/support/shared_app_test_fakes.dart';
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import 'package:timey_rider/shared/widgets/mode_home_header.dart';
import 'package:timey_rider/widgets/app/app_bouncy_button.dart';

/// P6-d matrix over real mode homes and native Flutter/SQLite with an isolated
/// fixture and fake store events. Store events and sound use test doubles; no real purchase.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'P6-d native layout, text scaling, session actions and timer probes',
    (t) async {
      final docs = await getApplicationDocumentsDirectory();
      final output = Directory('${docs.path}/p6d_visual')..createSync();
      final database = await LocalStateDatabase.open(
        path:
            '${output.path}/fixture_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final client = SharedTestPurchaseClient();
      var clock = DateTime.utc(2026, 11, 19, 8);
      final owner = SharedAppController(
        openDatabase: () async => database,
        documentsDirectory: () async => output,
        purchaseClientFactory: () => client,
        createSessionCoordinator: (db, avatars) => ActiveSessionCoordinator(
          db,
          avatars: avatars,
          now: () => clock,
          audio: const NoopTimerAudioService(),
        ),
      );
      await owner.initialize();
      await owner.finishOnboarding();
      await owner.finishMealtimeOnboarding();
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
      await owner.saveModeConfig(
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(dailyConfig),
        baseline: owner.modeConfig(AppMode.daily),
      );
      await owner.saveModeConfig(
        AppMode.mealtime,
        ActiveMealTimerSession.encodeConfig(mealConfig),
        baseline: owner.modeConfig(AppMode.mealtime),
      );

      final boundary = GlobalKey();
      final cases = <Map<String, Object?>>[];
      final issues = <Map<String, Object?>>[];
      final samples = <String>[];
      var current = 'startup';
      final originalErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed by')) {
          issues.add({
            'case': current,
            'error': details.exceptionAsString(),
            'context': details.context?.toDescription(),
            'creator': details.informationCollector
                ?.call()
                .map((e) => e.toString())
                .join('\n'),
          });
        } else {
          originalErrorHandler?.call(details);
        }
      };
      Future<void> settle() async {
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await t.pump(const Duration(milliseconds: 16));
      }

      Future<void> transition({String? to}) async {
        await settle();
        for (var i = 0; i < 90; i++) {
          await t.pump(const Duration(milliseconds: 16));
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 4)),
          );
          final route = appRouteObserver.currentRoute.value;
          if (route is TransitionRoute &&
              route.isCurrent &&
              (to == null || route.settings.name == to) &&
              route.animation?.isCompleted == true) {
            await settle();
            return;
          }
        }
        throw StateError('Route transition did not finish: $current');
      }

      Future<void> write() async {
        await File('${output.path}/matrix.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'platform': Platform.operatingSystem,
            'cases': cases,
            'issues': issues,
            'samples': samples,
            'scope':
                'Native renderer and isolated SQLite with fake store/audio; logical viewport overrides except os-* captures',
          }),
        );
      }

      Future<void> shot(String name) async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await render.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '${output.path}/$name.png',
          ).writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
        samples.add(name);
      }

      Future<void> record(String id, {bool screenshot = false}) async {
        current = id;
        await settle();
        final error = t.takeException();
        if (error != null) {
          issues.add({'case': current, 'error': error.toString()});
        }
        final data = <String, Object?>{
          'id': id,
          'width': t.view.physicalSize.width / t.view.devicePixelRatio,
          'height': t.view.physicalSize.height / t.view.devicePixelRatio,
          'locale': Localizations.localeOf(
            t.element(find.byType(Scaffold).first),
          ).toLanguageTag(),
          'disableAnimations': MediaQuery.of(
            t.element(find.byType(Scaffold).first),
          ).disableAnimations,
          'textScale16':
              MediaQuery.textScalerOf(
                t.element(find.byType(Scaffold).first),
              ).scale(16) /
              16,
        };
        for (final key in [
          'unifiedHomeLogo',
          'modeSegmentedControl',
          'modeSettingsButton',
          'modeEntryAction_mealtime',
          'modeEntryAction_daily',
          'timerHomeButton',
          'activeTimerResumeButton',
          'sessionChooseSticker',
          'sessionAlarmMute',
        ]) {
          final target = find.byKey(ValueKey(key));
          if (target.evaluate().isNotEmpty) {
            final r = t.getRect(target.first);
            data[key] = {
              'x': r.left,
              'y': r.top,
              'width': r.width,
              'height': r.height,
              'bottom': r.bottom,
            };
            if ((key == 'timerHomeButton' || key == 'modeSettingsButton') &&
                (r.width < 47.99 || r.height < 47.99)) {
              issues.add({'case': id, 'error': '$key target < 48: $r'});
            }
          }
        }
        if (id.endsWith('/phone390/1.0/selector')) {
          final r = t.getRect(
            find.byKey(const ValueKey('modeEntryAction_daily')),
          );
          if (r.bottom > 810 || r.top < 47) {
            issues.add({
              'case': id,
              'error': '390 CTA below safe viewport: ${r.bottom}',
            });
          }
        }
        final scope = find.byType(ModeHomeHeader).evaluate().isNotEmpty
            ? find.byType(ModeHomeHeader)
            : find.byKey(const ValueKey('modeSelectionScreen'));
        for (final element
            in find
                .descendant(of: scope, matching: find.byType(RichText))
                .evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          final text = paragraph.text.toPlainText();
          if (paragraph.didExceedMaxLines) {
            issues.add({'case': id, 'error': 'Shared text truncated: $text'});
          }
          // Selection boxes include fallback-font ascent/descent, not ink bounds.
          final natural = paragraph.getDryLayout(
            BoxConstraints(maxWidth: paragraph.size.width),
          );
          if (natural.height > paragraph.size.height + 1 ||
              natural.width > paragraph.size.width + 1) {
            issues.add({
              'case': id,
              'error': 'Shared text layout clipped: $text',
              'allocated': paragraph.size.toString(),
              'natural': natural.toString(),
            });
          }
        }
        cases.add(data);
        if (screenshot ||
            (issues.any((i) => i['case'] == id) &&
                samples.where((s) => s.startsWith('issue-')).length < 8)) {
          await shot(
            screenshot ? id.replaceAll('/', '-') : 'issue-${cases.length}',
          );
        }
        await write();
        if (cases.length % 30 == 0) {
          debugPrint(
            'P6D_PROGRESS ${cases.length} cases / ${issues.length} issues',
          );
        }
      }

      Future<void> seek(Finder target, {bool upward = false}) async {
        for (var i = 0; i < 20 && target.evaluate().isEmpty; i++) {
          final scroll = t
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          scroll.jumpTo(
            (scroll.pixels + (upward ? -250 : 250)).clamp(
              0.0,
              scroll.maxScrollExtent,
            ),
          );
          await settle();
        }
        expect(
          target,
          findsWidgets,
          reason:
              '$current route=${appRouteObserver.currentRoute.value?.settings.name} modes=${t.widgetList<ModeHomeHeader>(find.byType(ModeHomeHeader)).map((h) => h.mode)}',
        );
        await Scrollable.ensureVisible(t.element(target.first), alignment: .5);
        await settle();
      }

      Future<void> choose(AppMode mode) async {
        final card = find.byKey(ValueKey('modeEntryAction_${mode.name}'));
        await seek(card);
        await t.tap(card);
        await transition();
        expect(
          t.widget<ModeHomeHeader>(find.byType(ModeHomeHeader)).mode,
          mode,
        );
      }

      Future<void> selector() async {
        unawaited(owner.navigation!.showSelector());
        await transition();
        final scroll = t
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        scroll.jumpTo(0);
        await settle();
      }

      Future<void> configure(
        Locale locale,
        String name,
        Size size,
        double scale,
      ) async {
        current = '${locale.toLanguageTag()}/$name/$scale/selector';
        await selector();
        t.platformDispatcher.localeTestValue = locale;
        t.platformDispatcher.localesTestValue = [locale];
        t.platformDispatcher.textScaleFactorTestValue = scale;
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        final top = name == 'phone390'
            ? 47.0
            : size.height < 500
            ? 0.0
            : name == 'phone320'
            ? 20.0
            : 24.0;
        final bottom = name == 'phone390'
            ? 34.0
            : size.height < 500
            ? 21.0
            : name.startsWith('phone')
            ? 0.0
            : 20.0;
        t.view.padding = FakeViewPadding(top: top, bottom: bottom);
        t.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
        await binding.setSurfaceSize(size);
        await settle();
      }

      await t.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: TimeyRiderApp(
            settingsService: LocalSettingsService(),
            activityProgressService: LocalActivityProgressService(),
            initialConfig: dailyConfig,
            initialHasSeenOnboarding: true,
            showSplashOnStart: false,
            enableUnificationPreview: true,
            sharedController: owner,
          ),
        ),
      );
      await record('os-selector', screenshot: true);
      await choose(AppMode.mealtime);
      await record('os-mealtime', screenshot: true);
      final switcher = find.byKey(const ValueKey('switchModeButton'));
      await seek(switcher, upward: true);
      await t.tap(switcher);
      await transition();
      await record('os-daily', screenshot: true);
      final sizes = <String, Size>{
        'phone320': const Size(320, 568),
        'phone360': const Size(360, 640),
        'phone390': const Size(390, 844),
        'phoneLandscape': const Size(844, 390),
        'ipadPortrait': const Size(834, 1194),
        'ipadLandscape': const Size(1194, 834),
        'split320': const Size(320, 1024),
        'split375': const Size(375, 1024),
      };
      if (const bool.fromEnvironment('P6D_ENTRIES_ONLY')) {
        for (final locale in AppTexts.supportedLocales) {
          await configure(locale, 'phone390', const Size(390, 844), 1);
          final id = '${locale.toLanguageTag()}/phone390/1.0';
          await record('$id/selector', screenshot: true);
          await choose(AppMode.daily);
          await selector();
          await choose(AppMode.mealtime);
          await record('$id/mealtime', screenshot: true);
          await seek(switcher, upward: true);
          await t.tap(switcher);
          await transition();
          await record('$id/daily', screenshot: true);
        }
      }
      if (!const bool.fromEnvironment('P6D_OS_ONLY') &&
          !const bool.fromEnvironment('P6D_ENTRIES_ONLY')) {
        if (!const bool.fromEnvironment('P6D_TIMERS_ONLY')) {
          for (final locale in AppTexts.supportedLocales) {
            for (final size in sizes.entries) {
              for (final scale in [1.0, 1.3, 2.0]) {
                await configure(locale, size.key, size.value, scale);
                final id = '${locale.toLanguageTag()}/${size.key}/$scale';
                final sample =
                    (size.key == 'phone390' &&
                        scale == 1 &&
                        locale.languageCode == 'ko') ||
                    (size.key == 'phone320' &&
                        scale == 2 &&
                        locale.languageCode == 'pt') ||
                    (size.key == 'ipadPortrait' &&
                        scale == 2 &&
                        locale.languageCode == 'ja') ||
                    (size.key == 'ipadLandscape' &&
                        scale == 1.3 &&
                        locale.languageCode == 'en') ||
                    (size.key == 'split375' &&
                        scale == 2 &&
                        locale.languageCode == 'es');
                await record('$id/selector', screenshot: sample);
                final dailyEntry = find.byKey(
                  const ValueKey('modeEntryAction_daily'),
                );
                await seek(dailyEntry);
                expect(
                  t.getSize(dailyEntry).height,
                  greaterThanOrEqualTo(47.99),
                );
                await t.tap(dailyEntry);
                await transition();
                expect(
                  t.widget<ModeHomeHeader>(find.byType(ModeHomeHeader)).mode,
                  AppMode.daily,
                );
                await selector();
                for (final mode in AppMode.values) {
                  if (mode == AppMode.mealtime) {
                    await choose(mode);
                  } else {
                    await seek(switcher, upward: true);
                    await t.tap(switcher);
                    await transition();
                  }
                  await record('$id/${mode.name}', screenshot: sample);
                  final primary = find.byKey(
                    ValueKey(
                      mode == AppMode.mealtime
                          ? 'startMealtimeButton'
                          : 'createTimerButton',
                    ),
                  );
                  await seek(primary);
                  final actionRect = t.getRect(primary);
                  if (actionRect.height < 47.99 || actionRect.width < 47.99) {
                    issues.add({
                      'case': current,
                      'error': 'Home primary action target <48: $actionRect',
                    });
                  }
                  Scrollable.of(t.element(primary)).position.jumpTo(0);
                  await settle();
                  final settings = find.byKey(
                    const ValueKey('modeSettingsButton'),
                  );
                  await seek(settings, upward: true);
                  final selected = find.byKey(
                    ValueKey('modeSegment_${mode.name}'),
                  );
                  await seek(selected);
                  final r = t.getRect(selected);
                  if (r.height < 47.99 || r.width < 47.99) {
                    issues.add({'case': current, 'error': 'S1 target <48: $r'});
                  }
                }
              }
            }
          }

          await configure(
            const Locale('ko'),
            'phone390',
            const Size(390, 844),
            1,
          );
          t.platformDispatcher.accessibilityFeaturesTestValue =
              FakeAccessibilityFeatures(disableAnimations: true);
          await settle();
          await record('reducedMotion/selector');
          await choose(AppMode.mealtime);
          await record('reducedMotion/mealtime');
          await seek(switcher, upward: true);
          await t.tap(switcher);
          await transition();
          await record('reducedMotion/daily');
          t.platformDispatcher.clearAccessibilityFeaturesTestValue();
          // A past result may coexist with an active timer or sticker choice.
          debugPrint('P6D_PHASE session actions');
          final past = await owner.sessions.prepare(
            AppMode.mealtime,
            ActiveMealTimerSession.encodeConfig(mealConfig),
          );
          var gen = past.attach();
          await owner.sessions.begin(past, gen);
          past.detach(gen);
          final mealSnapshot = past.mealSnapshot();
          final mealResult = past.meal!.complete().copyWith(
            sessionId: past.key.sessionId,
          );
          await CoordinatedMealStore(
            owner.sessions,
          ).save(mealSnapshot.copyWith(pendingCompletion: mealResult));
          await owner.mealProgress.recordMealResult(
            mealResult,
            vehicleId: mealConfig.vehicleId,
          );
          final active = await owner.sessions.prepare(
            AppMode.daily,
            ActiveActivityTimerSession.encodeConfig(
              dailyConfig.copyWith(soundEnabled: true),
            ),
          );
          gen = active.attach();
          await owner.sessions.begin(active, gen);
          active.detach(gen);
          PendingActivityResult? finalIntent;
          for (final state in ['running', 'busy', 'arrived', 'pending']) {
            if (state == 'arrived') {
              clock = clock.add(const Duration(hours: 2));
              owner.sessions.refreshFromClock();
              await owner.sessions.pendingCommands;
            }
            if (state == 'pending') {
              final result = active.daily!.complete().copyWith(
                sessionId: active.key.sessionId,
              );
              finalIntent = PendingActivityResult(
                session: active.dailySnapshot(),
                result: result,
              );
              await CoordinatedDailyStore(
                owner.sessions,
              ).savePendingResult(finalIntent);
            }
            for (final locale in AppTexts.supportedLocales) {
              for (final view in [
                'phone320',
                'ipadPortrait',
                'ipadLandscape',
              ]) {
                await configure(locale, view, sizes[view]!, 2);
                for (final screen in ['selector', 'mealtime', 'daily']) {
                  if (screen == 'mealtime') {
                    await choose(AppMode.mealtime);
                  }
                  if (screen == 'daily') {
                    final mealSwitch = find.descendant(
                      of: find.byType(meal.HomeScreen),
                      matching: switcher,
                    );
                    await seek(mealSwitch, upward: true);
                    await t.tap(mealSwitch);
                    await transition(to: '/mode/daily/home');
                  }
                  final before = (await database.loadSession()).active!;
                  if (state == 'busy') {
                    await owner.purchases.buyVehiclePack(
                      product: sharedTestProduct(),
                    );
                    await settle();
                  }
                  final id =
                      'session/$state/${locale.toLanguageTag()}/$view/$screen';
                  current = id;
                  final page = find.byType(switch (screen) {
                    'daily' => daily.HomeScreen,
                    'mealtime' => meal.HomeScreen,
                    _ => ModeSelectionScreen,
                  });
                  final resume = find.descendant(
                    of: page,
                    matching: find.byKey(
                      const ValueKey('activeTimerResumeButton'),
                    ),
                  );
                  final chooseSticker = find.descendant(
                    of: page,
                    matching: find.byKey(
                      const ValueKey('sessionChooseSticker'),
                    ),
                  );
                  final mute = find.byKey(const ValueKey('sessionAlarmMute'));
                  if (screen == 'daily') {
                    await seek(state == 'pending' ? chooseSticker : resume);
                  }
                  await record(
                    id,
                    screenshot:
                        state == 'arrived' &&
                        view == 'phone320' &&
                        locale.languageCode == 'pt',
                  );
                  expect(
                    resume,
                    screen == 'daily' && state != 'pending'
                        ? findsOneWidget
                        : findsNothing,
                    reason: id,
                  );
                  expect(
                    chooseSticker,
                    screen == 'daily' && state == 'pending'
                        ? findsOneWidget
                        : findsNothing,
                    reason: id,
                  );
                  expect(
                    mute,
                    state == 'arrived' ? findsOneWidget : findsNothing,
                    reason: id,
                  );
                  for (final action in [resume, chooseSticker, mute]) {
                    if (action.evaluate().isEmpty) continue;
                    await Scrollable.ensureVisible(
                      t.element(action),
                      alignment: .55,
                    );
                    await settle();
                    final r = t.getRect(action);
                    expect(r.height, greaterThanOrEqualTo(47.99));
                    expect(
                      r.bottom,
                      lessThanOrEqualTo(sizes[view]!.height + 1),
                    );
                    if (state != 'busy') {
                      expect(action.hitTestable(), findsOneWidget);
                    }
                  }
                  if (state == 'busy') {
                    if (screen != 'selector') {
                      expect(t.widget<TextButton>(switcher).onPressed, isNull);
                    }
                    if (screen == 'daily') {
                      expect(
                        t.widget<AppBouncyButton>(resume).onPressed,
                        isNull,
                      );
                    }
                    client.emit(
                      IapPurchaseUpdate(
                        productId: sharedTestProduct().id,
                        status: IapPurchaseStatus.canceled,
                        isBillingFlowCancellation: true,
                      ),
                    );
                    for (
                      var i = 0;
                      i < 40 &&
                          owner.purchases.state.status ==
                              VehiclePackPurchaseStatus.purchaseInProgress;
                      i++
                    ) {
                      await settle();
                    }
                    expect(
                      owner.purchases.state.status,
                      VehiclePackPurchaseStatus.canceled,
                    );
                    expect(owner.purchases.hasUnresolvedPurchase, isFalse);
                  }
                  final after = (await database.loadSession()).active!;
                  expect(after.key, before.key);
                  expect(after.config, before.config);
                  expect(after.pendingResult, before.pendingResult);
                  expect(owner.sessions.outcomes, hasLength(1));
                }
              }
            }
          }
          final result = finalIntent!.result.copyWith(receiveSticker: false);
          await CoordinatedDailyStore(
            owner.sessions,
          ).updatePendingResultIfSessionMatches(active.key.sessionId, result);
          await owner.dailyProgress.recordActivityResult(
            result,
            vehicleId: dailyConfig.vehicleId,
          );
          for (final outcome in owner.sessions.outcomes.toList()) {
            await owner.sessions.acknowledge(outcome);
          }
        } // matrix and session actions pass
        debugPrint('P6D_PHASE timer');
        await configure(
          const Locale('ko'),
          'phone390',
          const Size(390, 844),
          1,
        );
        await choose(AppMode.daily);
        for (final mode in AppMode.values) {
          final handle = await owner.sessions.prepare(
            mode,
            mode == AppMode.daily
                ? ActiveActivityTimerSession.encodeConfig(dailyConfig)
                : ActiveMealTimerSession.encodeConfig(mealConfig),
          );
          final generation = handle.attach();
          await owner.sessions.begin(handle, generation);
          handle.detach(generation);
          for (final phase in ['running', 'paused']) {
            if (phase == 'paused') {
              if (mode == AppMode.daily) {
                handle.daily!.pause();
                await CoordinatedDailyStore(owner.sessions).save(
                  handle.dailySnapshot().copyWith(
                    state: ActiveActivityTimerSessionState.paused,
                    pausedAt: clock,
                  ),
                );
              } else {
                handle.meal!.pause();
                await CoordinatedMealStore(owner.sessions).save(
                  handle.mealSnapshot().copyWith(
                    state: ActiveMealTimerSessionState.paused,
                    pausedAt: clock,
                  ),
                );
              }
            }
            for (final locale in AppTexts.supportedLocales) {
              for (final scale in [1.0, 2.0]) {
                for (final landscape in [false, true]) {
                  await configure(
                    locale,
                    landscape ? 'phoneLandscape' : 'phone390',
                    landscape ? const Size(844, 390) : const Size(390, 844),
                    scale,
                  );
                  final context = t.element(
                    find.byKey(const ValueKey('modeSelectionScreen')),
                  );
                  unawaited(reviewUnifiedSession(context, handle.key));
                  await transition();
                  expect(
                    find.byType(
                      mode == AppMode.daily
                          ? daily.TimerScreen
                          : meal.TimerScreen,
                    ),
                    findsOneWidget,
                  );
                  final id =
                      'timer/$phase/${mode.name}/${locale.toLanguageTag()}/$scale/${landscape ? 'landscape' : 'portrait'}';
                  await record(
                    id,
                    screenshot: locale.languageCode == 'ko' && scale == 1,
                  );
                  final before = (await database.loadSession()).active!;
                  if (Platform.isAndroid &&
                      const bool.fromEnvironment('P6D_NATIVE_BACK') &&
                      locale.languageCode == 'ko' &&
                      scale == 1 &&
                      !landscape) {
                    debugPrint('P6D_ANDROID_BACK_READY $phase/${mode.name}');
                    for (
                      var wait = 0;
                      wait < 100 &&
                          find
                              .byKey(const ValueKey('timerHomeButton'))
                              .evaluate()
                              .isNotEmpty;
                      wait++
                    ) {
                      await t.pump(const Duration(milliseconds: 50));
                      await t.runAsync(
                        () => Future<void>.delayed(
                          const Duration(milliseconds: 50),
                        ),
                      );
                    }
                    expect(
                      find.byKey(const ValueKey('timerHomeButton')),
                      findsNothing,
                    );
                    cases.add({
                      'id': 'android-system-back/$phase/${mode.name}',
                      'nativeSystemBack': true,
                    });
                  } else {
                    await t.tap(find.byKey(const ValueKey('timerHomeButton')));
                  }
                  await transition();
                  final after = (await database.loadSession()).active!;
                  expect(after.key, before.key);
                  expect(after.config, before.config);
                  expect(after.phase, before.phase);
                  expect(after.pausedAt, before.pausedAt);
                  expect(after.pendingResult, before.pendingResult);
                  expect(owner.sessions.handle, same(handle));
                }
              }
            }
          } // running and paused keep the same handle.
          await owner.sessions.cancel(
            handle.key,
            expectedRevision: owner.sessions.revision,
          );
        }
      } // full matrix; OS-only probes retain the actual native viewport.
      if (const bool.fromEnvironment('P6D_OS_ONLY')) {
        for (final mode in AppMode.values) {
          final handle = await owner.sessions.prepare(
            mode,
            mode == AppMode.daily
                ? ActiveActivityTimerSession.encodeConfig(dailyConfig)
                : ActiveMealTimerSession.encodeConfig(mealConfig),
          );
          final generation = handle.attach();
          await owner.sessions.begin(handle, generation);
          handle.detach(generation);
          await selector();
          final context = t.element(
            find.byKey(const ValueKey('modeSelectionScreen')),
          );
          unawaited(reviewUnifiedSession(context, handle.key));
          await transition();
          await record('os-timer-${mode.name}', screenshot: true);
          await t.tap(find.byKey(const ValueKey('timerHomeButton')));
          await transition();
          expect(owner.sessions.handle, same(handle));
          await owner.sessions.cancel(
            handle.key,
            expectedRevision: owner.sessions.revision,
          );
        }
      }
      await write();
      FlutterError.onError = originalErrorHandler;
      await t.pumpWidget(const SizedBox.shrink());
      await settle();
      await owner.close();
      await client.close();
      await database.close();
      await binding.setSurfaceSize(null);
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
      t.view.resetPadding();
      t.view.resetViewPadding();
      t.platformDispatcher.clearLocaleTestValue();
      t.platformDispatcher.clearLocalesTestValue();
      t.platformDispatcher.clearTextScaleFactorTestValue();
      debugPrint('P6D_OUTPUT ${output.path}');
      debugPrint('P6D_RESULT ${cases.length} cases / ${issues.length} issues');
      expect(issues, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
