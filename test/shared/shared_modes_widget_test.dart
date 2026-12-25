import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:timey_rider/catalogs/avatar_prompt_catalog.dart';
import 'package:timey_rider/catalogs/vehicle_catalog.dart';
import 'package:timey_rider/features/mealtime/catalogs/avatar_prompt_catalog.dart'
    as meal;
import 'package:timey_rider/features/mealtime/widgets/avatar/avatar_composite_preview.dart'
    as meal;
import 'package:timey_rider/widgets/avatar/avatar_composite_preview.dart';
import '../support/avatar_test_harness.dart';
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
        try {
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
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -500),
            );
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
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -500),
            );
            await tester.pumpAndSettle();
          }
          final before = owner.profile;
          db.onTransactionStage = (stage) {
            if (stage == 'shared') {
              throw StateError('injected avatar DB failure');
            }
          };
          final confirm = find.byKey(const ValueKey('avatarConfirmButton'));
          for (
            var scroll = 0;
            scroll < 10 && confirm.hitTestable().evaluate().isEmpty;
            scroll++
          ) {
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -350),
            );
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
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -350),
            );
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
          final useDefault = find.byKey(
            const ValueKey('avatarUseDefaultButton'),
          );
          await tester.ensureVisible(useDefault);
          ScaffoldMessenger.of(
            tester.element(useDefault),
          ).removeCurrentSnackBar();
          await tester.pumpAndSettle();
          db.onTransactionStage = (stage) {
            if (stage == 'shared') {
              throw StateError('injected avatar DB failure');
            }
          };
          await tester.tap(useDefault.hitTestable());
          await settleShared(tester, () => owner.error != null);
          expect(owner.profile, saved);
          expect(confirm, findsOneWidget);
          expect(
            find.text(AppTexts.ko.avatarSetup.avatarSaveFailureMessage),
            findsOneWidget,
          );
        } finally {
          db.onTransactionStage = null;
          await finish(tester);
        }
      },
    );
  }
  for (final mode in AppMode.values) {
    for (final legacy in [false, true]) {
      testWidgets('${mode.name} shared rider guide keeps vehicle edits until apply'
          '${legacy ? ' with a legacy rider' : ''}', (tester) async {
        await mount(tester, mode);
        try {
          final isDaily = mode == AppMode.daily;
          final dailyTexts = AppTexts.ko.avatarSetup;
          final mealTexts = meal.AppTexts.ko.avatarSetup;
          final texts = (
            guideTitle: isDaily
                ? dailyTexts.guidePopupTitle
                : mealTexts.guidePopupTitle,
            ai: isDaily
                ? dailyTexts.guidePopupMethod1Body
                : mealTexts.guidePopupMethod1Body,
            manual: isDaily
                ? dailyTexts.guidePopupMethod2Body
                : mealTexts.guidePopupMethod2Body,
            custom: isDaily
                ? dailyTexts.customAvatarMode
                : mealTexts.customAvatarMode,
            defaultMode: isDaily
                ? dailyTexts.defaultImageMode
                : mealTexts.defaultImageMode,
            upload: isDaily ? dailyTexts.uploadButton : mealTexts.uploadButton,
            reupload: isDaily
                ? dailyTexts.reuploadButton
                : mealTexts.reuploadButton,
            defaultPreview: isDaily
                ? dailyTexts.defaultPreviewTitle
                : mealTexts.defaultPreviewTitle,
            saved: isDaily
                ? dailyTexts.avatarSavedMessage
                : mealTexts.avatarSavedMessage,
          );
          final uploads = await tester.runAsync(() async {
            Future<XFile> makeImage(String name, int red) async {
              final file = File('${directory.path}/$name.png');
              final pixels = image.Image(width: 3, height: 3, numChannels: 4);
              pixels.setPixelRgba(1, 1, red, 255 - red, 40, 255);
              await file.writeAsBytes(image.encodePng(pixels), flush: true);
              return XFile(file.path);
            }

            final oldImage = await makeImage('old', 210);
            final newImage = await makeImage('new', 40);
            final oldPath = await owner.avatars.savePickedAvatarImage(oldImage);
            final oldRider = VehicleAvatarConfig(
              imagePath: oldPath,
              scale: 1.15,
              offsetX: -.1,
              offsetY: .075,
              rotationDegrees: -4,
            );
            final oldRiderReference = {
              ...oldRider.toJson(),
              'imagePath': owner.avatars.referenceFor(oldPath),
            };
            await owner.saveProfile({
              'vehicleId': 'motorcycle',
              'avatarMode': 'custom',
              if (legacy) ...{
                'customAvatarImagePath': oldPath,
                'customAvatarVehicleId': 'motorcycle',
                'avatarScale': oldRider.scale,
                'avatarOffsetX': oldRider.offsetX,
                'avatarOffsetY': oldRider.offsetY,
                'avatarRotationDegrees': oldRider.rotationDegrees,
              } else
                'customAvatarsByVehicle': {'motorcycle': oldRider.toJson()},
            }, baseline: const {});
            return (
              newImage,
              oldPath,
              File(oldPath).readAsBytesSync(),
              oldRiderReference,
            );
          });
          final (picked, oldPath, oldBytes, oldRiderReference) = uploads!;
          final rebuild = ValueNotifier(0);
          addTearDown(rebuild.dispose);
          final messenger = tester.binding.defaultBinaryMessenger;
          final copied = <String>[];
          messenger.setMockMethodCallHandler(SystemChannels.platform, (
            call,
          ) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text'] as String);
            }
            return null;
          });
          addTearDown(() {
            messenger.setMockMethodCallHandler(SystemChannels.platform, null);
          });

          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator),
          );
          Future<void> openEditor() async {
            navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => ValueListenableBuilder(
                  valueListenable: rebuild,
                  builder: (_, _, _) => isDaily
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
              ),
            );
            await tester.pumpAndSettle();
          }

          Future<void> dismissGuide() async {
            final guide = find.byType(BottomSheet);
            expect(guide, findsOneWidget);
            navigator.pop();
            await tester.pumpAndSettle();
          }

          Finder modeOption(String label) => find.descendant(
            of: find.byWidgetPredicate((widget) => widget is SegmentedButton),
            matching: find.text(label),
          );

          Future<void> tapEditor(Finder finder) async {
            await tester.scrollUntilVisible(
              finder,
              350,
              scrollable: find.byType(Scrollable).first,
            );
            await tapVisible(tester, finder);
            await tester.pumpAndSettle();
          }

          Future<StateSnapshot> readProfile() async =>
              (await tester.runAsync(db.shared.load))!;

          final pendingUpload = find.widgetWithText(
            FilledButton,
            texts.reupload,
          );
          final upload = find.widgetWithText(FilledButton, texts.upload);
          final confirm = find.byKey(const ValueKey('avatarConfirmButton'));
          final scale = find.byKey(const ValueKey('avatarScaleSlider'));
          final prompt = find.byKey(const ValueKey('avatarPromptToggle'));

          Future<void> importImage() async {
            await tapEditor(upload);
            await settleShared(
              tester,
              () => pendingUpload.evaluate().isNotEmpty,
            );
            await tester.scrollUntilVisible(
              scale,
              350,
              scrollable: find.byType(Scrollable).first,
            );
          }

          Future<void> adjustDraft() async {
            avatarSlider(tester, 'avatarScaleSlider').onChanged!(1.3);
            avatarSlider(tester, 'avatarOffsetYSlider').onChanged!(.125);
            avatarSlider(tester, 'avatarOffsetXSlider').onChanged!(.05);
            avatarSlider(tester, 'avatarRotationSlider').onChanged!(-6);
            await tester.pump();
          }

          // The shared mode harness uses a 1000 × 1800 logical viewport.
          // Select the editor preview among the smaller vehicle previews.
          Finder preview(String path) => find.byWidgetPredicate((widget) {
            return widget is AvatarCompositePreview &&
                    widget.size == 320 &&
                    widget.vehicle.id == 'supercar' &&
                    widget.customAvatarImagePath == path ||
                widget is meal.AvatarCompositePreview &&
                    widget.size == 320 &&
                    widget.vehicle.id == 'supercar' &&
                    widget.customAvatarImagePath == path;
          });

          final oldProfile = (await readProfile()).payload['profile'] as Map;
          await openEditor();
          expect(find.text(texts.guideTitle), findsOneWidget);
          Finder guideText(String text) => find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(text),
          );
          final ai = guideText(texts.ai);
          final manual = guideText(texts.manual);
          expect(
            tester.getTopLeft(ai).dy,
            lessThan(tester.getTopLeft(manual).dy),
          );
          await dismissGuide();
          await tapVisible(tester, modeOption(texts.defaultMode));
          await tester.pumpAndSettle();
          await tapVisible(tester, modeOption(texts.custom));
          await tester.pumpAndSettle();
          await tapEditor(vehicleChoiceFinder('supercar'));
          await settleShared(
            tester,
            () => owner.profile['vehicleId'] == 'supercar',
          );
          final selected = await readProfile();
          expect(selected.payload['profile'], {
            ...oldProfile,
            'vehicleId': 'supercar',
          });

          await tapEditor(prompt);
          final expectedPrompt = isDaily
              ? AvatarPromptCatalog.promptForVehicle(
                  VehicleCatalog.supercar,
                  'ko',
                )
              : meal.AvatarPromptCatalog.promptForVehicle(
                  VehicleCatalog.supercar,
                  'ko',
                );
          expect(avatarPromptText(tester), expectedPrompt);
          await tapEditor(find.byKey(const ValueKey('avatarPromptCopyButton')));
          expect(copied, [expectedPrompt]);

          await importImage();
          final previewPath = tester
              .widgetList<Image>(find.byType(Image))
              .map((widget) => widget.image)
              .whereType<FileImage>()
              .map((provider) => provider.file.path)
              .where((path) => path != oldPath)
              .toSet()
              .single;
          expect(preview(previewPath), findsOneWidget);
          await adjustDraft();
          await tester.tap(
            find.byKey(const ValueKey('avatarGuideReplayButton')),
          );
          await tester.pumpAndSettle();
          await dismissGuide();
          rebuild.value++;
          await tester.pumpAndSettle();
          expect(preview(previewPath), findsOneWidget);
          expect(avatarSliderValue(tester, 'avatarScaleSlider'), 1.3);
          expect(avatarSliderValue(tester, 'avatarOffsetYSlider'), .125);
          expect(avatarSliderValue(tester, 'avatarOffsetXSlider'), .05);
          expect(avatarSliderValue(tester, 'avatarRotationSlider'), -6);
          final pending = await readProfile();
          expect(pending.revision, selected.revision);
          expect(pending.payload, selected.payload);

          // Leaving the route discards the draft, even though the vehicle choice
          // already reached SQLite.
          navigator.pop();
          await tester.pumpAndSettle();
          await openEditor();
          await dismissGuide();
          await tester.scrollUntilVisible(
            find.text(texts.defaultPreview),
            350,
            scrollable: find.byType(Scrollable).first,
          );
          expect(confirm, findsNothing);
          expect(preview(previewPath), findsNothing);

          await tapVisible(tester, modeOption(texts.custom));
          await tester.pumpAndSettle();
          await importImage();
          await adjustDraft();
          rebuild.value++;
          await tester.pumpAndSettle();
          await tapEditor(confirm);
          await settleShared(
            tester,
            () => owner.profile['customAvatarVehicleId'] == 'supercar',
          );
          expect(find.text(texts.saved), findsOneWidget);

          final applied = (await readProfile()).payload['profile'] as Map;
          final avatars = applied['customAvatarsByVehicle'] as Map;
          expect(avatars.keys, unorderedEquals(['motorcycle', 'supercar']));
          expect(avatars['motorcycle'], oldRiderReference);
          final newRider = Map.of(avatars['supercar'] as Map);
          expect(
            newRider.remove('imagePath'),
            startsWith('unified_avatar_images/'),
          );
          expect(newRider, {
            'scale': 1.3,
            'offsetX': .05,
            'offsetY': -.125,
            'rotationDegrees': -6.0,
          });
          final savedPath = owner.avatars.pathFor(
            (avatars['supercar'] as Map)['imagePath'] as String,
          );
          expect(File(savedPath).existsSync(), isTrue);
          expect(File(oldPath).readAsBytesSync(), oldBytes);

          navigator.pop();
          await tester.pumpAndSettle();
          await openEditor();
          await dismissGuide();
          await tester.scrollUntilVisible(
            scale,
            350,
            scrollable: find.byType(Scrollable).first,
          );
          expect(preview(savedPath), findsOneWidget);
          expect(avatarSliderValue(tester, 'avatarOffsetYSlider'), .125);

          final useDefault = find.byKey(
            const ValueKey('avatarUseDefaultButton'),
          );
          Future<void> chooseDefault() async {
            await tester.scrollUntilVisible(
              useDefault,
              350,
              scrollable: find.byType(Scrollable).first,
            );
            ScaffoldMessenger.of(
              tester.element(useDefault),
            ).removeCurrentSnackBar();
            await tester.pumpAndSettle();
            await tapEditor(useDefault);
            await settleShared(tester, () {
              final avatars = owner.profile['customAvatarsByVehicle'] as Map;
              return avatars.length == 1 && avatars.containsKey('motorcycle');
            });
            final defaulted = (await readProfile()).payload['profile'] as Map;
            expect(defaulted['vehicleId'], 'supercar');
            expect(defaulted['customAvatarImagePath'], isNull);
            expect(defaulted['customAvatarsByVehicle'], {
              'motorcycle': oldRiderReference,
            });
          }

          await chooseDefault();
          expect(File(oldPath).readAsBytesSync(), oldBytes);
          expect(File(savedPath).existsSync(), isTrue);

          if (legacy) {
            navigator.pop();
            await tester.pumpAndSettle();
            await tester.runAsync(
              () => owner.saveProfile(
                Map<String, Object?>.from(selected.payload['profile'] as Map),
                baseline: owner.profile,
              ),
            );
            await openEditor();
            await dismissGuide();
            await chooseDefault();
            expect(File(oldPath).readAsBytesSync(), oldBytes);
          }
        } finally {
          await finish(tester);
        }
      });
    }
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
