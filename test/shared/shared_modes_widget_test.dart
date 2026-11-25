import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/mealtime_access.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart' as meal;
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart'
    as meal;
import 'package:timey_rider/features/mealtime/screens/home_screen.dart' as meal;
import 'package:timey_rider/features/mealtime/screens/avatar_setup_screen.dart'
    as meal;
import 'package:timey_rider/features/mealtime/screens/first_run_onboarding_screen.dart'
    as meal;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/home_screen.dart';
import 'package:timey_rider/screens/avatar_setup_screen.dart';
import 'package:timey_rider/services/avatar_image_picker.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/local_settings_service.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import '../support/shared_app_test_fakes.dart';

Future<void> settleShared(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 200; i++) {
    if (ready()) {
      for (var drain = 0; drain < 12; drain++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue);
}

class _Picked implements AvatarImagePicker {
  _Picked(this.file);
  final XFile file;
  @override
  Future<XFile?> pickAvatarImage() async => file;
}

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late LocalStateDatabase db;
  late SharedAppController owner;
  late SharedTestPurchaseClient client;
  Future<void> mount(
    WidgetTester tester,
    AppMode mode, {
    bool mealtimeOnboardingSeen = true,
  }) async {
    tester.platformDispatcher.localeTestValue = const Locale('ko');
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    SharedPreferences.setMockInitialValues({'preserveLegacy': true});
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('timey-p4-widget-');
      db = await LocalStateDatabase.open(
        path: '${directory.path}/db',
        factory: databaseFactoryFfiNoIsolate,
      );
      client = SharedTestPurchaseClient();
      owner = SharedAppController(
        openDatabase: () async => db,
        documentsDirectory: () async => Directory(directory.path),
        purchaseClientFactory: () => client,
        restoreEventTimeout: const Duration(milliseconds: 30),
      );
      await owner.initialize();
      await owner.finishOnboarding();
      if (mealtimeOnboardingSeen) await owner.finishMealtimeOnboarding();
      await owner.saveProfile({'childName': '하루'}, baseline: {'childName': ''});
    });
    addTearDown(() async {
      await owner.close();
      await client.close();
      await db.close();
      await directory.delete(recursive: true);
    });
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      TimeyRiderApp(
        settingsService: LocalSettingsService(),
        activityProgressService: LocalActivityProgressService(),
        initialConfig: ActivityTimerConfig.defaults(),
        initialHasSeenOnboarding: false,
        showSplashOnStart: false,
        enableUnificationPreview: true,
        sharedController: owner,
      ),
    );
    await tester.tap(find.byKey(ValueKey('selectMode_${mode.name}')));
    await settleShared(
      tester,
      () => find
          .byType(mode == AppMode.daily ? HomeScreen : meal.HomeScreen)
          .evaluate()
          .isNotEmpty,
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await settleShared(tester, () => true);
    var closed = false;
    await tester.runAsync(() async {
      owner.close().then((_) => closed = true);
    });
    await settleShared(tester, () => closed);
  }

  Future<void> switchTo(WidgetTester tester, AppMode mode) async {
    await tester.tap(find.byKey(const ValueKey('switchModeButton')));
    await settleShared(
      tester,
      () => find
          .byType(mode == AppMode.daily ? HomeScreen : meal.HomeScreen)
          .evaluate()
          .isNotEmpty,
    );
  }

  testWidgets('real mode homes stay visible from the first switch frame', (
    tester,
  ) async {
    await mount(tester, AppMode.daily);
    final purchases = owner.purchases;
    final sessions = owner.sessions;
    final logo = find.byKey(const ValueKey('unifiedHomeLogo'));
    final logoRect = tester.getRect(logo);
    for (var cycle = 0; cycle < 6; cycle++) {
      await tester.tap(find.byKey(const ValueKey('switchModeButton')));
      final destination = cycle.isEven ? meal.HomeScreen : HomeScreen;
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(Duration(milliseconds: frame == 0 ? 0 : 16));
        expect(
          find.byType(destination),
          findsOneWidget,
          reason: 'switch $cycle frame $frame must show the destination home',
        );
        expect(find.byKey(const ValueKey('modeSelectionScreen')), findsNothing);
        final image = tester.widget<Image>(
          find.descendant(of: logo, matching: find.byType(Image)),
        );
        expect(
          (image.image as AssetImage).assetName,
          cycle.isEven
              ? 'assets/images/yamyam_logo_eng.webp'
              : 'assets/images/timey_rider_logo.webp',
        );
        expect(
          image.semanticLabel,
          cycle.isEven ? 'Yamyam Rider' : 'Timey Rider',
        );
        expect(tester.getRect(logo), logoRect);
        expect(
          tester
              .widget<RawImage>(
                find.descendant(of: logo, matching: find.byType(RawImage)),
              )
              .image,
          isNotNull,
          reason: 'switch $cycle frame $frame must paint the logo immediately',
        );
        expect(find.byKey(const ValueKey('mealtimeSubBrand')), findsNothing);
      }
      await settleShared(tester, () => true);
      expect(owner.purchases, same(purchases));
      expect(owner.sessions, same(sessions));
    }
    expect(client.streamReads, 1);
    await finish(tester);
  });

  testWidgets('Mealtime keeps its own onboarding and remembers completion', (
    tester,
  ) async {
    await mount(tester, AppMode.daily, mealtimeOnboardingSeen: false);
    expect(owner.hasSeenOnboarding, isTrue);
    expect(owner.hasSeenMealtimeOnboarding, isFalse);
    await tester.tap(find.byKey(const ValueKey('switchModeButton')));
    await tester.pump();
    expect(find.byType(meal.FirstRunOnboardingScreen), findsOneWidget);
    await tester.runAsync(
      tester
          .widget<meal.FirstRunOnboardingScreen>(
            find.byType(meal.FirstRunOnboardingScreen),
          )
          .onCompleted,
    );
    await settleShared(tester, () => true);
    expect(owner.hasSeenMealtimeOnboarding, isTrue);
    expect(find.byType(meal.HomeScreen), findsOneWidget);
    await switchTo(tester, AppMode.daily);
    await tester.tap(find.byKey(const ValueKey('switchModeButton')));
    await tester.pump();
    expect(find.byType(meal.HomeScreen), findsOneWidget);
    expect(find.byType(meal.FirstRunOnboardingScreen), findsNothing);
    await finish(tester);
  });

  testWidgets(
    'actual Daily and Meal homes observe one persistent profile and purchase owner across navigation',
    (tester) async {
      await mount(tester, AppMode.mealtime);
      await tester.runAsync(
        () => owner.saveProfile({
          ...owner.presentationProfile,
          'childName': '공유 이름',
          'vehicleId': 'supercar',
        }, baseline: owner.presentationProfile),
      );
      await tester.pump();
      expect(
        tester
            .widget<meal.HomeScreen>(find.byType(meal.HomeScreen))
            .config
            .childName,
        '공유 이름',
      );
      await switchTo(tester, AppMode.daily);
      var daily = tester.widget<HomeScreen>(find.byType(HomeScreen));
      expect(daily.config.childName, '공유 이름');
      expect(find.text('공유 이름이의 일상 활동'), findsOneWidget);
      expect(daily.config.vehicleId, 'supercar');
      expect(daily.purchaseController, same(owner.purchases));
      await tester.runAsync(() async {
        client.emit(sharedTestPurchase());
        await pumpEventQueue();
        await owner.purchases.pendingUpdates;
      });
      await tester.pump();
      daily = tester.widget<HomeScreen>(find.byType(HomeScreen));
      expect(daily.purchaseState.vehiclePackUnlocked, isTrue);
      await tester.runAsync(
        () => owner.saveProfile(
          {'childName': '지우'},
          baseline: {'childName': '공유 이름'},
        ),
      );
      await tester.pump();
      expect(find.text('지우의 일상 활동'), findsOneWidget);
      expect(find.text('공유 이름이의 일상 활동'), findsNothing);
      await tester.runAsync(
        () => owner.saveProfile(
          {'vehicleId': 'bus'},
          baseline: {'vehicleId': 'supercar'},
        ),
      );
      await tester.pump();
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).config.vehicleId,
        'bus',
      );
      await switchTo(tester, AppMode.mealtime);
      final mealHome = tester.widget<meal.HomeScreen>(
        find.byType(meal.HomeScreen),
      );
      expect(mealHome.config.vehicleId, 'bus');
      expect(
        MealtimeAccess.read(
          tester.element(find.byType(meal.HomeScreen)),
        )!.entitlement.vehiclePackUnlocked,
        isTrue,
      );
      expect(client.streamReads, 1);
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(Navigator), findsOneWidget);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getKeys(), {'preserveLegacy'});
      await finish(tester);
    },
  );
  for (final mode in AppMode.values) {
    testWidgets(
      '${mode.name} avatar route commits before success and stays retryable after DB failure',
      (tester) async {
        await mount(tester, mode);
        late XFile picked;
        await tester.runAsync(() async {
          final file = File('${directory.path}/picked.png');
          await file.writeAsBytes(
            image.encodePng(image.Image(width: 3, height: 3)),
            flush: true,
          );
          picked = XFile(file.path);
        });
        final home = tester.element(
          find.byType(mode == AppMode.daily ? HomeScreen : meal.HomeScreen),
        );
        Navigator.of(home).push(
          MaterialPageRoute<void>(
            builder: (_) => mode == AppMode.daily
                ? AvatarSetupScreen(
                    config: ActiveActivityTimerSession.decodeConfig(
                      owner.modeConfig(mode),
                    ),
                    onConfigChanged: (_) => fail(
                      'Shared profile must be committed by its sole owner',
                    ),
                    imagePicker: _Picked(picked),
                    purchaseController: owner.purchases,
                  )
                : meal.AvatarSetupScreen(
                    config: ActiveMealTimerSession.decodeConfig(
                      owner.modeConfig(mode),
                    ),
                    onConfigChanged: (_) => fail(
                      'Shared profile must be committed by its sole owner',
                    ),
                    imagePicker: _Picked(picked),
                  ),
          ),
        );
        await tester.pumpAndSettle();
        if (find.byType(BottomSheet).evaluate().isNotEmpty) {
          Navigator.of(tester.element(find.byType(BottomSheet).first)).pop();
          await tester.pumpAndSettle();
        }
        if (mode == AppMode.daily) {
          tester
              .widget<SegmentedButton<AvatarImageMode>>(
                find.byType(SegmentedButton<AvatarImageMode>),
              )
              .onSelectionChanged!({AvatarImageMode.custom});
        } else {
          tester
              .widget<SegmentedButton<meal.AvatarImageMode>>(
                find.byType(SegmentedButton<meal.AvatarImageMode>),
              )
              .onSelectionChanged!({meal.AvatarImageMode.custom});
        }
        await tester.pump();
        final upload = find.widgetWithText(
          FilledButton,
          mode == AppMode.daily
              ? AppTexts.ko.avatarSetup.uploadButton
              : meal.AppTexts.ko.avatarSetup.uploadButton,
        );
        for (
          var scroll = 0;
          scroll < 6 && upload.evaluate().isEmpty;
          scroll++
        ) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -500));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(upload);
        await tester.pumpAndSettle();
        await tester.tap(upload);
        await settleShared(
          tester,
          () => find
              .widgetWithText(
                FilledButton,
                mode == AppMode.daily
                    ? AppTexts.ko.avatarSetup.reuploadButton
                    : meal.AppTexts.ko.avatarSetup.reuploadButton,
              )
              .evaluate()
              .isNotEmpty,
        );
        for (
          var scroll = 0;
          scroll < 8 &&
              find
                  .byKey(const ValueKey('avatarConfirmButton'))
                  .evaluate()
                  .isEmpty;
          scroll++
        ) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -500));
          await tester.pumpAndSettle();
        }
        final before = owner.profile;
        db.onTransactionStage = (stage) {
          if (stage == 'shared') throw StateError('injected avatar DB failure');
        };
        final confirm = find.byKey(const ValueKey('avatarConfirmButton'));
        for (
          var scroll = 0;
          scroll < 10 && confirm.hitTestable().evaluate().isEmpty;
          scroll++
        ) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -350));
          await tester.pumpAndSettle();
        }
        await tester.tap(confirm.hitTestable());
        await settleShared(tester, () => owner.error != null);
        expect(owner.profile, before);
        expect(
          find.text(AppTexts.ko.avatarSetup.avatarSavedMessage),
          findsNothing,
        );
        expect(
          find.text(AppTexts.ko.avatarSetup.avatarSaveFailureMessage),
          findsOneWidget,
        );
        db.onTransactionStage = null;
        ScaffoldMessenger.of(tester.element(confirm)).hideCurrentSnackBar();
        await tester.pump(const Duration(milliseconds: 500));
        for (
          var scroll = 0;
          scroll < 10 && confirm.hitTestable().evaluate().isEmpty;
          scroll++
        ) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -350));
          await tester.pumpAndSettle();
        }
        await tester.tap(confirm.hitTestable());
        await settleShared(
          tester,
          () => owner.profile['avatarMode'] == 'custom',
        );
        expect(
          find.text(AppTexts.ko.avatarSetup.avatarSavedMessage),
          findsOneWidget,
        );
        expect(
          owner.profile['customAvatarImagePath'],
          startsWith('unified_avatar_images/'),
        );
        expect(
          await tester.runAsync(
            () => owner.avatars.exists(
              owner.profile['customAvatarImagePath'] as String,
            ),
          ),
          isTrue,
        );
        // CD-16: failed replacement keeps the saved custom preview and profile.
        final saved = owner.profile;
        final useDefault = find.byKey(const ValueKey('avatarUseDefaultButton'));
        await tester.ensureVisible(useDefault);
        ScaffoldMessenger.of(
          tester.element(useDefault),
        ).removeCurrentSnackBar();
        db.onTransactionStage = (stage) {
          if (stage == 'shared') throw StateError('injected avatar DB failure');
        };
        await tester.tap(useDefault.hitTestable());
        await settleShared(tester, () => owner.error != null);
        expect(owner.profile, saved);
        expect(confirm, findsOneWidget);
        expect(
          find.text(AppTexts.ko.avatarSetup.avatarSaveFailureMessage),
          findsOneWidget,
        );
        db.onTransactionStage = null;
        await finish(tester);
      },
    );
  }
  testWidgets(
    'native-purchase status blocks mode switch while pending purchase allows it without a second buy',
    (tester) async {
      await mount(tester, AppMode.daily);
      await owner.purchases.buyVehiclePack(product: sharedTestProduct());
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('switchModeButton')))
            .onPressed,
        isNull,
      );
      await tester.runAsync(() async {
        client.emit(
          sharedTestPurchase(
            status: IapPurchaseStatus.pending,
            needsAck: false,
          ),
        );
        await pumpEventQueue();
        await owner.purchases.pendingUpdates;
      });
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('switchModeButton')))
            .onPressed,
        isNotNull,
      );
      await switchTo(tester, AppMode.mealtime);
      expect(client.buys, 1);
      expect(client.streamReads, 1);
      await finish(tester);
    },
  );
  testWidgets(
    'shared profile edits and mode homes retain an old Daily session snapshot',
    (tester) async {
      await mount(tester, AppMode.daily);
      final services = SqliteDailyServices(db, avatarImages: owner.avatars);
      await tester.runAsync(
        () => services.activeSessions.save(
          ActiveActivityTimerSession(
            sessionId: 'old-daily',
            startedAt: DateTime.utc(2026, 11, 10),
            config: ActiveActivityTimerSession.decodeConfig(
              owner.modeConfig(AppMode.daily),
            ),
            state: ActiveActivityTimerSessionState.running,
          ),
        ),
      );
      await switchTo(tester, AppMode.mealtime);
      await tester.runAsync(
        () => owner.saveProfile(
          {'childName': '새 이름'},
          baseline: {'childName': '하루'},
        ),
      );
      await tester.pump();
      await switchTo(tester, AppMode.daily);
      await tester.runAsync(() async {
        final session = (await services.activeSessions.load())!;
        expect(session.sessionId, 'old-daily');
        expect(session.config.childName, '하루');
        expect(owner.profile['childName'], '새 이름');
        expect((await services.progress.loadSnapshot()).history, isEmpty);
      });
      await finish(tester);
    },
  );
}
