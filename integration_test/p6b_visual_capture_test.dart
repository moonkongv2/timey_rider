import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart' as meal;
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/home_screen.dart' as daily;
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/local_settings_service.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/session_navigation.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import '../test/support/shared_app_test_fakes.dart';

/// P6-b implementation snapshots, over native Flutter/SQLite with an isolated
/// fixture and fake store events. This is not the P6-d device/locale matrix.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('P6-b native approved entry and header snapshots', (t) async {
    final docs = await getApplicationDocumentsDirectory();
    final output = Directory('${docs.path}/p6b_visual')..createSync();
    final database = await LocalStateDatabase.open(
      path:
          '${output.path}/fixture_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final client = SharedTestPurchaseClient();
    final owner = SharedAppController(
      openDatabase: () async => database,
      documentsDirectory: () async => output,
      purchaseClientFactory: () => client,
      createSessionCoordinator: (db, avatars) => ActiveSessionCoordinator(
        db,
        avatars: avatars,
        audio: const NoopTimerAudioService(),
      ),
    );
    await owner.initialize();
    await owner.finishOnboarding();
    await database.mealtime.saveOnboardingSeen(true);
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
    t.platformDispatcher.localeTestValue = const Locale('ko');
    t.platformDispatcher.localesTestValue = const [Locale('ko')];
    final boundary = GlobalKey();
    final measurements = <String, Object?>{};
    Future<void> settle() async {
      await t.pump(const Duration(milliseconds: 350));
      for (var i = 0; i < 12; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> size(Size value, {double top = 47, double bottom = 34}) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = value;
      t.view.padding = FakeViewPadding(top: top, bottom: bottom);
      t.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
      await binding.setSurfaceSize(value);
      await settle();
    }

    Future<void> capture(String name) async {
      await settle();
      expect(t.takeException(), isNull);
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final data = await t.runAsync(() async {
        final image = await render.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        await File(
          '${output.path}/$name.png',
        ).writeAsBytes(png!.buffer.asUint8List());
        return {'width': render.size.width, 'height': render.size.height};
      });
      final metrics = <String, Object?>{...data!};
      for (final key in [
        'unifiedHomeLogo',
        'modeSegmentedControl',
        'mealtimeSubBrand',
        'timerHomeButton',
        'modeEntryAction_mealtime',
        'modeEntryAction_daily',
      ]) {
        final finder = find.byKey(ValueKey(key));
        if (finder.evaluate().isNotEmpty) {
          final rect = t.getRect(finder.first);
          metrics[key] = {
            'x': rect.left,
            'y': rect.top,
            'width': rect.width,
            'height': rect.height,
            'bottom': rect.bottom,
          };
        }
      }
      measurements[name] = metrics;
      await File(
        '${output.path}/measurements.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(measurements));
      debugPrint('P6B_CAPTURE $name ${jsonEncode(metrics)}');
    }

    await size(const Size(390, 844));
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
    await capture('entry-390');
    final dailyAction = t.getRect(
      find.byKey(const ValueKey('modeEntryAction_daily')),
    );
    expect(dailyAction.bottom, lessThanOrEqualTo(810));
    await t.tap(find.byKey(const ValueKey('selectMode_mealtime')));
    await settle();
    expect(find.byType(meal.HomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('mealtimeSubBrand')), findsOneWidget);
    await capture('meal-s1-b2-390');
    await t.tap(find.byKey(const ValueKey('switchModeButton')));
    await settle();
    expect(find.byType(daily.HomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('modeSelectionScreen')), findsNothing);
    await capture('daily-s1-390');

    unawaited(owner.navigation!.showSelector());
    await settle();
    await size(const Size(320, 568), top: 20, bottom: 0);
    await capture('entry-320');
    await size(const Size(834, 1194), top: 24, bottom: 20);
    await capture('entry-ipad');
    await t.tap(find.byKey(const ValueKey('selectMode_mealtime')));
    await capture('meal-s1-b2-ipad');
    await t.tap(find.byKey(const ValueKey('switchModeButton')));
    await capture('daily-s1-ipad');

    for (final mode in AppMode.values) {
      final previous = owner.sessions.active;
      if (previous != null) {
        await owner.sessions.cancel(
          previous.key,
          expectedRevision: owner.sessions.revision,
        );
      }
      final handle = await owner.sessions.prepare(
        mode,
        mode == AppMode.mealtime
            ? ActiveMealTimerSession.encodeConfig(mealConfig)
            : ActiveActivityTimerSession.encodeConfig(dailyConfig),
      );
      final generation = handle.attach();
      await owner.sessions.begin(handle, generation);
      handle.detach(generation);
      await size(const Size(390, 844));
      final context = t.element(
        find.byType(daily.HomeScreen).evaluate().isNotEmpty
            ? find.byType(daily.HomeScreen)
            : find.byType(meal.HomeScreen),
      );
      unawaited(reviewUnifiedSession(context, handle.key));
      await capture('${mode.name}-timer-portrait');
      expect(find.text('홈으로'), findsOneWidget);
      await size(const Size(844, 390), top: 0, bottom: 21);
      await capture('${mode.name}-timer-landscape');
      final target = t.getSize(find.byKey(const ValueKey('timerHomeButton')));
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.height, greaterThanOrEqualTo(48));
      await t.tap(find.byKey(const ValueKey('timerHomeButton')));
      await settle();
      expect(owner.sessions.handle, same(handle));
      expect((await database.loadSession()).active!.key, handle.key);
    }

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
    debugPrint('P6B_OUTPUT ${output.path}');
  });
}
