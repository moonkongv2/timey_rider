import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/models/meal_progress_snapshot.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/result_screen.dart'
    as meal;
import 'package:timey_rider/features/mealtime/screens/reward_goal_screen.dart';
import 'package:timey_rider/features/mealtime/screens/sticker_collection_screen.dart';
import 'package:timey_rider/features/mealtime/services/result_audio_service.dart';
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/navigation/app_route_observer.dart';
import 'package:timey_rider/navigation/mode_navigation_controller.dart';
import 'package:timey_rider/screens/child_name_setup_screen.dart';
import 'package:timey_rider/screens/onboarding_screen.dart';
import 'package:video_player/video_player.dart';

import '../features/mealtime/helpers/meal_result_fixture.dart';
import '../features/mealtime/helpers/meal_test_services.dart';
import '../support/result_test_fakes.dart';

void main() {
  for (final onboarding in [true, false]) {
    testWidgets(
      'CD-09 ${onboarding ? 'onboarding' : 'name setup'} retries after a write failure',
      (t) async {
        var attempts = 0;
        Future<void> save() async {
          if (++attempts == 1) throw StateError('write unavailable');
        }

        await t.pumpWidget(
          MaterialApp(
            home: onboarding
                ? OnboardingScreen(onFinished: save)
                : ChildNameSetupScreen(onNameSaved: (_) => save()),
          ),
        );
        final screen = find.byType(
          onboarding ? OnboardingScreen : ChildNameSetupScreen,
        );
        final text = AppTexts.of(t.element(screen));
        final action = onboarding
            ? find.byKey(const ValueKey('onboardingSkipButton'))
            : find.widgetWithText(FilledButton, text.settings.saveChildName);
        if (!onboarding) {
          await t.enterText(find.byType(TextField), 'Timey');
          await t.pump();
        }
        await t.tap(action);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text(text.common.saveFailureMessage), findsOneWidget);
        await t.tap(action);
        await t.pumpAndSettle();
        expect(attempts, 2);
      },
    );
  }

  for (final goals in [true, false]) {
    testWidgets(
      'CD-10 ${goals ? 'Meal goals' : 'Meal stickers'} retries a read error',
      (t) async {
        final progress = _FailingProgress();
        await t.pumpWidget(
          MaterialApp(
            home: goals
                ? RewardGoalScreen(mealProgressService: progress)
                : StickerCollectionScreen(mealProgressService: progress),
          ),
        );
        await t.pumpAndSettle();
        final screen = find.byType(
          goals ? RewardGoalScreen : StickerCollectionScreen,
        );
        final texts = AppTexts.of(t.element(screen));
        expect(find.byType(TextField), findsNothing);
        expect(
          find.text(texts.activityHistory.loadFailureMessage),
          findsOneWidget,
        );
        await t.tap(find.text(texts.common.retry));
        await t.pumpAndSettle();
        expect(progress.attempts, 2);
        expect(
          find.text(texts.activityHistory.loadFailureMessage),
          findsNothing,
        );
        if (goals) expect(find.byType(TextField), findsOneWidget);
      },
    );
  }

  testWidgets('CD-13 a rejected navigation command leaves the queue usable', (
    t,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(navigatorKey: key, home: const Text('Selector')),
    );
    var fail = true;
    final navigation = ModeNavigationController(
      navigator: key.currentState!,
      canNavigate: () {
        if (fail) throw StateError('navigation guard failed');
        return true;
      },
      homeBuilder: (mode, _) => Scaffold(body: Text(mode.name)),
    );
    final first = expectLater(
      navigation.selectMode(AppMode.daily),
      throwsStateError,
    );
    await t.pump();
    await first;
    fail = false;
    final next = navigation
        .selectMode(AppMode.mealtime)
        .then<Object?>((_) => null, onError: (Object e) => e);
    await t.pumpAndSettle();
    expect(await next, isNull);
    expect(find.text('mealtime'), findsOneWidget);
    navigation.dispose();
  });

  for (final lifecycle in [true, false]) {
    testWidgets(
      'CD-15 Meal intro pauses when ${lifecycle ? 'backgrounded' : 'covered'}',
      (t) async {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        final video = installTestVideoPlayerPlatform();
        final audio = _MealAudio();
        final key = GlobalKey<NavigatorState>();
        await t.pumpWidget(
          MaterialApp(
            navigatorKey: key,
            navigatorObservers: [appRouteObserver],
            home: _mealResult(audio),
          ),
        );
        await t.pump();
        expect(audio.calls, contains('playCrowdCheering'));
        expect(find.byKey(const ValueKey('resultIntroScreen')), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Home'), findsNothing);
        audio.calls.clear();
        video.calls.clear();
        if (lifecycle) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        } else {
          unawaited(
            key.currentState!.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Cover')),
              ),
            ),
          );
        }
        await t.pump();
        final audioStopped = audio.calls.contains('stop');
        final videoPaused = video.calls.contains('pause');
        audio.calls.clear();
        video.calls.clear();
        if (!lifecycle) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await t.pump();
          expect(video.calls, isNot(contains('play')));
          key.currentState!.pop();
        } else {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }
        await t.pump(const Duration(milliseconds: 350));
        await t.pump();
        expect(audioStopped, isTrue);
        expect(videoPaused, isTrue);
        expect(video.calls, contains('play'));
        expect(audio.calls, isNot(contains('playCrowdCheering')));
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'CD-15 disposing a Meal result invalidates delayed initialization',
    (t) async {
      final audio = _MealAudio();
      final video = _DelayedIntro();
      await t.pumpWidget(MaterialApp(home: _mealResult(audio, video: video)));
      await t.pump();
      await t.pumpWidget(const SizedBox.shrink());
      video.initialized.complete();
      await t.pump();
      expect(video.commands, 0);
      expect(audio.calls, isNot(contains('playCrowdCheering')));
    },
  );
}

class _FailingProgress extends TestMealProgressService {
  int attempts = 0;
  @override
  Future<MealProgressSnapshot> loadSnapshot() async {
    if (++attempts == 1) throw StateError('read unavailable');
    return snapshot;
  }
}

class _MealAudio extends TestResultAudioService implements ResultAudioService {}

Widget _mealResult(_MealAudio audio, {_DelayedIntro? video}) =>
    meal.ResultScreen(
      result: mealResult().copyWith(sessionId: 'intro-test'),
      config: MealTimerConfig.defaults().copyWith(soundEnabled: true),
      mealProgressService: TestMealProgressService(),
      resultAudioService: audio,
      introControllerFactory: video == null ? null : (_) => video,
    );

class _DelayedIntro extends VideoPlayerController {
  _DelayedIntro() : super.asset('deferred');
  final initialized = Completer<void>();
  int commands = 0;
  @override
  Future<void> initialize() => initialized.future;
  @override
  Future<void> setLooping(bool looping) async => commands++;
  @override
  Future<void> play() async => commands++;
}
