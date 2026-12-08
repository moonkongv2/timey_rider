import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timey_rider/catalogs/vehicle_catalog.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/result_screen.dart'
    as meal;
import 'package:timey_rider/features/mealtime/services/result_audio_service.dart'
    as meal;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/reward_item.dart';
import 'package:timey_rider/screens/result_screen.dart';
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/theme/app_theme.dart';
import 'package:video_player/video_player.dart';

import 'features/mealtime/helpers/meal_result_fixture.dart';
import 'features/mealtime/helpers/meal_test_services.dart';
import 'support/activity_result_test_data.dart';
import 'support/result_test_fakes.dart';

void main() {
  testWidgets('Success result screen uses portrait background after intro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(completedBeforeEnd: true),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
          introControllerFactory: (_) {
            return VideoPlayerController.asset(
              'assets/videos/missing_result_success.mp4',
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('오늘 활동을 기록했어!'), findsOneWidget);
    expect(
      _assetImage('assets/images/result_success_bg_portrait.webp'),
      findsOneWidget,
    );
    expect(
      tester.getSize(
        find.byKey(
          ValueKey(
            'resultRewardImage_${RewardCatalog.vehicleStickerIdForVehicle(VehicleCatalog.motorcycle.id)}',
          ),
        ),
      ),
      const Size.square(132),
    );
  });

  testWidgets('Completed result help explains sticker reward', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(completedBeforeEnd: true),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
          introControllerFactory: (_) {
            return VideoPlayerController.asset(
              'assets/videos/missing_result_success.mp4',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('부모님 응원 팁'), findsOneWidget);
    expect(find.text('아이에게 이렇게 말해보세요'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('completedResultGuardianTipCard')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('completedResultGuardianTipCard')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('appHelpSheet')), findsOneWidget);
    expect(find.text('아이에게 이렇게 말해보세요'), findsWidgets);
    expect(find.text('오늘 활동을 같이 해본 게 좋았어.'), findsOneWidget);
    expect(find.text('빨리 해서 잘했어.'), findsOneWidget);
    expect(find.textContaining('차량 스티커 1장'), findsOneWidget);
  });

  testWidgets('Incomplete result help explains record without sticker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(activityCompleted: false),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('부모님 응원 팁'), findsOneWidget);
    expect(find.text('다음 도전을 부드럽게 응원해요'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('incompleteResultGuardianTipCard')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('incompleteResultGuardianTipCard')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('appHelpSheet')), findsOneWidget);
    expect(find.text('아이에게 이렇게 말해보세요'), findsOneWidget);
    expect(find.textContaining('오늘은 시간이 조금 더 필요했네'), findsOneWidget);
    expect(find.textContaining('미완료는 벌이 아니라 다음 조절을 위한 기록'), findsOneWidget);
    expect(find.text('실패했네.'), findsOneWidget);
  });

  testWidgets('English completed result help shows coaching sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(completedBeforeEnd: true),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
          introControllerFactory: (_) {
            return VideoPlayerController.asset(
              'assets/videos/missing_result_success.mp4',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parent tips'), findsOneWidget);
    expect(find.text('Try saying this'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('completedResultGuardianTipCard')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('appHelpSheet')), findsOneWidget);
    expect(
      find.textContaining(
        "What you check together is saved in today's activity record.",
      ),
      findsOneWidget,
    );
    expect(find.text('Try saying this'), findsWidgets);
    expect(find.text('Try to avoid'), findsOneWidget);
  });

  testWidgets('English incomplete result help frames incomplete as guidance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(activityCompleted: false),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parent tips'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('incompleteResultGuardianTipCard')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('appHelpSheet')), findsOneWidget);
    expect(find.textContaining('not a punishment'), findsWidgets);
  });

  testWidgets('Failed result screen uses selected rider image in landscape', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(852, 393);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(activityCompleted: false),
          config: ActivityTimerConfig.defaults().copyWith(vehicleId: 'bus'),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('compactLandscapeResultCard')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('incompleteResultGuardianTipButton')),
      findsOneWidget,
    );
    expect(find.text('다시 출발'), findsNothing);
    expect(
      find.widgetWithText(FilledButton, '홈으로').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('이번 활동에는 시간이 조금 더 필요했어.'), findsOneWidget);
    expect(
      _assetImage('assets/images/result_failed_bg_landscape.webp'),
      findsOneWidget,
    );
    expect(
      _assetImage(failureRiderAssetPathForVehicle(vehicleId: 'bus')),
      findsOneWidget,
    );
  });

  testWidgets('Success result keeps actions visible in compact landscape', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    tester.view.physicalSize = const Size(852, 393);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(completedBeforeEnd: true),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
          introControllerFactory: (_) {
            return VideoPlayerController.asset(
              'assets/videos/missing_result_success.mp4',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardRect = tester.getRect(
      find.byKey(const ValueKey('compactLandscapeResultCard')),
    );
    final homeButton = find.widgetWithText(FilledButton, '홈으로');
    final guardianTipButton = find.byKey(
      const ValueKey('completedResultGuardianTipButton'),
    );
    final rewardBox = find.byKey(const ValueKey('compactLandscapeRewardBox'));
    final messageBox = find.byKey(const ValueKey('compactLandscapeMessageBox'));

    expect(find.text('오늘 활동을 기록했어!'), findsOneWidget);
    expect(guardianTipButton, findsOneWidget);
    expect(rewardBox, findsOneWidget);
    expect(messageBox, findsOneWidget);
    expect(
      _assetImage('assets/images/result_success_bg_landscape.webp'),
      findsOneWidget,
    );
    expect(
      tester.getSize(
        find.byKey(
          ValueKey(
            'resultRewardImage_${RewardCatalog.vehicleStickerIdForVehicle(VehicleCatalog.motorcycle.id)}',
          ),
        ),
      ),
      const Size.square(160),
    );
    expect(find.text('다시 출발'), findsNothing);
    expect(homeButton.hitTestable(), findsOneWidget);
    final messageRect = tester.getRect(messageBox);
    final homeRect = tester.getRect(homeButton);
    final tipRect = tester.getRect(guardianTipButton);

    expect(homeRect.center.dx, closeTo(cardRect.center.dx, 0.1));
    expect(tipRect.left, closeTo(messageRect.left, 0.1));
    expect(tipRect.right, closeTo(messageRect.right, 0.1));
    expect(cardRect.contains(homeRect.center), isTrue);
    expect(
      tester.getRect(homeButton).bottom,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );
  });

  for (final layoutCase in [
    (size: const Size(852, 393), scale: 1.0, goals: false),
    (size: const Size(852, 393), scale: 1.3, goals: true),
    (size: const Size(568, 320), scale: 1.0, goals: false),
    (size: const Size(568, 320), scale: 1.3, goals: true),
  ]) {
    testWidgets(
      'Landscape sticker fits ${layoutCase.size} at ${layoutCase.scale}x '
      'with goals ${layoutCase.goals}',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'savedActivityTimerPresetsInitialized': true,
        });
        tester.view.physicalSize = layoutCase.size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(
          left: 44,
          right: 44,
          bottom: 21,
        );
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetPadding();
        });
        final service = LocalActivityProgressService();
        if (layoutCase.goals) {
          await service.createRewardGoal(
            requiredStickerCount: 5,
            rewardText: 'Reward',
          );
        }
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: AppTexts.supportedLocales,
            locale: const Locale('ko'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(layoutCase.scale)),
              child: child!,
            ),
            home: ResultScreen(
              result: activityResult(completedBeforeEnd: true),
              config: ActivityTimerConfig.defaults().copyWith(
                vehicleId: 'airplane',
              ),
              activityProgressService: service,
              resultAudioService: TestResultAudioService(),
              introControllerFactory: (_) => VideoPlayerController.asset(
                'assets/videos/missing_result_success.mp4',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final rewardBox = find.byKey(
          const ValueKey('compactLandscapeRewardBox'),
        );
        final rewardRect = tester.getRect(rewardBox);
        final name = find.descendant(
          of: rewardBox,
          matching: find.text('비행기 스티커'),
        );
        final sticker = find.descendant(
          of: rewardBox,
          matching: find.byKey(
            ValueKey(
              'resultRewardImage_${RewardCatalog.vehicleStickerIdForVehicle("airplane")}',
            ),
          ),
        );
        expect(name, findsOneWidget);
        expect(sticker, findsOneWidget);
        for (final element in [name, sticker]) {
          final rect = tester.getRect(element);
          expect(rect.top, greaterThanOrEqualTo(rewardRect.top));
          expect(rect.bottom, lessThanOrEqualTo(rewardRect.bottom));
          expect(rect.left, greaterThanOrEqualTo(rewardRect.left));
          expect(rect.right, lessThanOrEqualTo(rewardRect.right));
        }
        final homeRect = tester.getRect(
          find.widgetWithText(FilledButton, '홈으로'),
        );
        expect(rewardRect.bottom, lessThan(homeRect.top));
        expect(homeRect.bottom, lessThanOrEqualTo(layoutCase.size.height - 21));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final isMeal in [false, true]) {
    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      testWidgets(
        '${isMeal ? 'Meal' : 'Daily'} keeps Home visible at ${size.width}×${size.height} with large text',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 20, bottom: 21);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);
          SharedPreferences.setMockInitialValues({});
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: AppTexts.supportedLocales,
              locale: const Locale('en'),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: isMeal
                  ? meal.ResultScreen(
                      result: mealResult(
                        actualDuration: const Duration(minutes: 20),
                      ).copyWith(sessionId: 'meal-layout'),
                      config: MealTimerConfig.defaults(),
                      mealProgressService: TestMealProgressService(),
                      resultAudioService: const meal.NoOpResultAudioService(),
                      introControllerFactory: (_) =>
                          VideoPlayerController.asset(
                            'assets/videos/missing_result_success.mp4',
                          ),
                    )
                  : ResultScreen(
                      result: activityResult(completedBeforeEnd: true),
                      config: ActivityTimerConfig.defaults(),
                      activityProgressService: LocalActivityProgressService(),
                      resultAudioService: TestResultAudioService(),
                      introControllerFactory: (_) =>
                          VideoPlayerController.asset(
                            'assets/videos/missing_result_success.mp4',
                          ),
                    ),
            ),
          );
          await tester.pumpAndSettle();

          final home = find.widgetWithText(FilledButton, 'Home');
          expect(home, findsOneWidget);
          expect(home.hitTestable(), findsOneWidget);
          expect(find.text('Start again'), findsNothing);
          final homeRect = tester.getRect(home);
          expect(homeRect.bottom, lessThanOrEqualTo(size.height - 21));
          final tip = find.byKey(
            ValueKey(
              size.width > size.height
                  ? 'completedResultGuardianTipButton'
                  : 'completedResultGuardianTipCard',
            ),
          );
          await tester.ensureVisible(tip);
          await tester.pumpAndSettle();
          expect(tip.hitTestable(), findsOneWidget);
          expect(tester.getRect(home), homeRect);
        },
      );
    }
  }

  testWidgets('Meal Home ignores repeated taps and can retry acknowledgment', (
    tester,
  ) async {
    final progress = _RetryMealAcknowledgment();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => meal.ResultScreen(
                  result: mealResult(
                    mealCompleted: false,
                  ).copyWith(sessionId: 'meal-retry'),
                  config: MealTimerConfig.defaults(),
                  mealProgressService: progress,
                  resultAudioService: const meal.NoOpResultAudioService(),
                ),
              ),
            ),
            child: const Text('Open result'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open result'));
    await tester.pumpAndSettle();
    final home = find.widgetWithText(FilledButton, 'Home');

    await tester.tap(home);
    await tester.tap(home);
    await tester.pump();
    expect(progress.attempts, 1);
    expect(tester.widget<FilledButton>(home).onPressed, isNull);

    progress.firstAttempt.completeError(StateError('acknowledgment failed'));
    await tester.pumpAndSettle();
    expect(find.byType(meal.ResultScreen), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.tap(find.byType(SnackBarAction));
    await tester.pumpAndSettle();
    expect(progress.attempts, 2);
    expect(find.byType(meal.ResultScreen), findsNothing);
    expect(find.text('Open result'), findsOneWidget);
  });

  testWidgets('Result screen allows landscape until disposed', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    final orientationService = TestOrientationService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ResultScreen(
          result: activityResult(activityCompleted: false),
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          resultAudioService: TestResultAudioService(),
          orientationService: orientationService,
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(orientationService.calls, ['allowTimerOrientations']);

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(orientationService.calls, [
      'allowTimerOrientations',
      'lockPortrait',
    ]);
  });

  test('Result intro video contains in landscape and covers in portrait', () {
    expect(resultIntroMediaFitForSize(const Size(844, 390)), BoxFit.contain);
    expect(resultIntroMediaFitForSize(const Size(390, 844)), BoxFit.cover);
  });
}

Finder _assetImage(String assetName) {
  return find.byWidgetPredicate((widget) {
    return widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == assetName;
  });
}

class _RetryMealAcknowledgment extends TestMealProgressService {
  final firstAttempt = Completer<void>();
  int attempts = 0;

  @override
  Future<void> acknowledgeResult(String sessionId) async {
    if (++attempts == 1) await firstAttempt.future;
  }
}
