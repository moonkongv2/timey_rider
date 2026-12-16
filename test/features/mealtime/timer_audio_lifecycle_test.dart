import 'package:timey_rider/features/mealtime/services/motivation_audio_service.dart';
import 'helpers/meal_test_services.dart';
import '../../support/fake_audio_interruption_monitor.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/timer_screen.dart';
import 'package:timey_rider/features/mealtime/services/active_meal_timer_session_store.dart';
import 'package:timey_rider/features/mealtime/services/timer_audio_service.dart';
import 'package:timey_rider/shared/audio/audio_interruption_monitor.dart';

void main() {
  setUp(resetMealTestServices);
  testWidgets('timer BGM starts after preview and not on repeated ticks', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(tester, timerAudioService: audioService);

    expect(audioService.startOrResumeBgmCount, 0);

    await _finishCoursePreview(tester);

    expect(audioService.startOrResumeBgmCount, 1);

    await tester.pump(const Duration(milliseconds: 120));

    expect(audioService.startOrResumeBgmCount, 1);
  });

  testWidgets('sound disabled prevents timer BGM start', (tester) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(
      tester,
      timerAudioService: audioService,
      config: _timerConfig(soundEnabled: false),
    );
    await _finishCoursePreview(tester);

    expect(audioService.startOrResumeBgmCount, 0);
  });

  testWidgets('timer pause pauses BGM and resume resumes existing BGM', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(tester, timerAudioService: audioService);
    await _finishCoursePreview(tester);

    await tester.tap(find.text('일시정지'));
    await tester.pump();

    expect(audioService.pauseBgmCount, 1);

    await tester.pump(const Duration(milliseconds: 120));

    expect(audioService.pauseBgmCount, 1);

    await tester.tap(find.text('재개'));
    await tester.pump();

    expect(audioService.startOrResumeBgmCount, 2);
  });

  testWidgets(
    'restored running session starts BGM and restored paused does not',
    (tester) async {
      var now = DateTime(2026, 1, 1, 8);
      final runningAudioService = _FakeTimerAudioService();
      final runningSession = ActiveMealTimerSession(
        sessionId: 'running-session',
        startedAt: now.subtract(const Duration(minutes: 1)),
        config: _timerConfig(),
        state: ActiveMealTimerSessionState.running,
      );

      await _pumpTimer(
        tester,
        now: () => now,
        restoredSession: runningSession,
        timerAudioService: runningAudioService,
      );
      await tester.pump();

      expect(runningAudioService.startOrResumeBgmCount, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final pausedAudioService = _FakeTimerAudioService();
      final pausedSession = ActiveMealTimerSession(
        sessionId: 'paused-session',
        startedAt: now.subtract(const Duration(minutes: 1)),
        config: _timerConfig(),
        state: ActiveMealTimerSessionState.paused,
        pausedAt: now,
      );

      await _pumpTimer(
        tester,
        now: () => now,
        restoredSession: pausedSession,
        timerAudioService: pausedAudioService,
      );
      await tester.pump();

      expect(pausedAudioService.startOrResumeBgmCount, 0);
    },
  );

  testWidgets('app lifecycle pauses and resumes timer BGM when still running', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(tester, timerAudioService: audioService);
    await _finishCoursePreview(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(audioService.pauseBgmCount, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(audioService.startOrResumeBgmCount, 2);
  });

  testWidgets('arrival stops timer BGM', (tester) async {
    final audioService = _FakeTimerAudioService();
    var now = DateTime(2026, 1, 1, 8);

    await _pumpTimer(tester, now: () => now, timerAudioService: audioService);
    await _finishCoursePreview(tester);

    now = now.add(const Duration(minutes: 6));
    await tester.pump(const Duration(milliseconds: 20));

    expect(audioService.stopBgmCount, 1);
  });

  testWidgets('confirmed exit waits for active session clear before leaving', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();
    final store = _DelayedClearActiveSessionStore();

    await _pumpTimer(
      tester,
      activeSessionStore: store,
      timerAudioService: audioService,
    );
    await _finishCoursePreview(tester);

    expect(await store.load(), isNotNull);

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.tap(find.text('그만하기'));
    await tester.pump();

    expect(store.clearStarted, isTrue);
    expect(find.text(AppTexts.ko.timer.courseTitle), findsOneWidget);
    expect(find.text('타이머 닫힘'), findsNothing);

    store.completeClear();
    await tester.pumpAndSettle();

    expect(find.text('타이머 닫힘'), findsOneWidget);
    expect(await store.load(), isNull);
  });

  testWidgets('course marker crossing plays one marker SFX', (tester) async {
    final audioService = _FakeTimerAudioService();
    var now = DateTime(2026, 1, 1, 8);

    await _pumpTimer(tester, now: () => now, timerAudioService: audioService);
    await _finishCoursePreview(tester);

    now = now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();

    expect(audioService.playMarkerSfxCount, 1);

    await tester.pump(const Duration(milliseconds: 120));

    expect(audioService.playMarkerSfxCount, 1);
  });

  testWidgets(
    'course marker crossing does not play SFX when sound is disabled',
    (tester) async {
      final audioService = _FakeTimerAudioService();
      var now = DateTime(2026, 1, 1, 8);

      await _pumpTimer(
        tester,
        now: () => now,
        timerAudioService: audioService,
        config: _timerConfig(soundEnabled: false),
      );
      await _finishCoursePreview(tester);

      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();

      expect(audioService.playMarkerSfxCount, 0);
    },
  );

  testWidgets('timer sound toggle stops and restarts BGM while running', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();
    final changedConfigs = <MealTimerConfig>[];

    await _pumpTimer(
      tester,
      timerAudioService: audioService,
      onConfigChanged: changedConfigs.add,
    );
    await _finishCoursePreview(tester);

    expect(audioService.startOrResumeBgmCount, 1);

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect(changedConfigs, isEmpty);
    expect(audioService.stopBgmCount, 1);

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect(changedConfigs, isEmpty);
    expect(audioService.startOrResumeBgmCount, 2);
  });

  testWidgets('timer sound toggle persists active session sound setting', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();
    final store = _DelayedClearActiveSessionStore();

    await _pumpTimer(
      tester,
      activeSessionStore: store,
      timerAudioService: audioService,
    );
    await _finishCoursePreview(tester);

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect((await store.load())?.config.rideMuted, isTrue);
  });

  testWidgets('course overview keeps running BGM active', (tester) async {
    final audioService = _FakeTimerAudioService();
    final startedAt = DateTime(2026, 1, 1, 8);
    final now = startedAt.add(const Duration(minutes: 10));
    final session = ActiveMealTimerSession(
      sessionId: 'course-overview-audio-session',
      startedAt: startedAt,
      config: _timerConfig(duration: const Duration(minutes: 30)),
      state: ActiveMealTimerSessionState.running,
    );

    await _pumpTimer(
      tester,
      now: () => now,
      restoredSession: session,
      timerAudioService: audioService,
    );
    await tester.pump();

    expect(audioService.startOrResumeBgmCount, 1);

    await tester.tap(find.byKey(const ValueKey('courseOverviewButton')));
    await tester.pump(const Duration(milliseconds: 800));

    expect(audioService.startOrResumeBgmCount, 1);
    expect(audioService.pauseBgmCount, 0);
    expect(audioService.stopBgmCount, 0);
    expect(audioService.stopAllCount, 0);
  });

  testWidgets(
    '5-minute-plus timer plays course loading audio during startup preview',
    (tester) async {
      final audioService = _FakeTimerAudioService();

      await _pumpTimer(
        tester,
        timerAudioService: audioService,
        config: _timerConfig(duration: const Duration(minutes: 10)),
      );
      await tester.pump();

      expect(audioService.playCourseLoadingCount, 1);
    },
  );

  testWidgets('course loading audio stops before timer BGM starts', (
    tester,
  ) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(
      tester,
      timerAudioService: audioService,
      config: _timerConfig(duration: const Duration(minutes: 10)),
    );
    await _finishLongCoursePreview(tester);

    expect(audioService.stopCourseLoadingCount, greaterThanOrEqualTo(1));
    expect(audioService.startOrResumeBgmCount, 1);
  });

  testWidgets('ready/go beep plays once before timer start', (tester) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(tester, timerAudioService: audioService);
    await _finishCoursePreview(tester);

    expect(audioService.playReadyStartBeepCount, 1);
    expect(audioService.startOrResumeBgmCount, 1);
  });

  testWidgets('sound disabled prevents preview audio and BGM', (tester) async {
    final audioService = _FakeTimerAudioService();

    await _pumpTimer(
      tester,
      timerAudioService: audioService,
      config: _timerConfig(
        soundEnabled: false,
        duration: const Duration(minutes: 10),
      ),
    );
    await _finishLongCoursePreview(tester);

    expect(audioService.playCourseLoadingCount, 0);
    expect(audioService.playReadyStartBeepCount, 0);
    expect(audioService.startOrResumeBgmCount, 0);
  });

  testWidgets('restored running/paused sessions do not play preview audio', (
    tester,
  ) async {
    var now = DateTime(2026, 1, 1, 8);
    final audioService = _FakeTimerAudioService();
    final session = ActiveMealTimerSession(
      sessionId: 'restored-preview-audio-session',
      startedAt: now.subtract(const Duration(minutes: 1)),
      config: _timerConfig(duration: const Duration(minutes: 10)),
      state: ActiveMealTimerSessionState.running,
    );

    await _pumpTimer(
      tester,
      now: () => now,
      restoredSession: session,
      timerAudioService: audioService,
    );
    await tester.pump();

    expect(audioService.playCourseLoadingCount, 0);
    expect(audioService.playReadyStartBeepCount, 0);
    expect(audioService.startOrResumeBgmCount, 1);
  });

  testWidgets(
    '5-minute-or-shorter timers skip course loading but still play beep',
    (tester) async {
      final audioService = _FakeTimerAudioService();

      await _pumpTimer(tester, timerAudioService: audioService);
      await _finishCoursePreview(tester);

      expect(audioService.playCourseLoadingCount, 0);
      expect(audioService.playReadyStartBeepCount, 1);
      expect(audioService.startOrResumeBgmCount, 1);
    },
  );

  group('BGM lifecycle policy, interruptions, and async race safety', () {
    testWidgets(
      'inactive keeps running BGM active without pause or duplicate resume',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final audioService = _FakeTimerAudioService();
        await _pumpTimer(tester, timerAudioService: audioService);
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audioService.pauseBgmCount, 0);
        expect(audioService.startOrResumeBgmCount, 1);
      },
    );

    testWidgets(
      'Android system UI preserves BGM and effects through inactive and resumed',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final audioService = _FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor(
          requiresQuietPlaybackCheck: true,
        );
        addTearDown(monitor.dispose);
        await _pumpTimer(
          tester,
          timerAudioService: audioService,
          audioInterruptionMonitor: monitor,
        );
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);
        expect(audioService.stopEffectsCount, 0);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audioService.pauseBgmCount, 0);
        expect(audioService.startOrResumeBgmCount, 1);
        expect(audioService.stopEffectsCount, 0);
      },
    );

    testWidgets(
      'background pauses once on hidden and only resumes on resumed',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final audioService = _FakeTimerAudioService();
        await _pumpTimer(tester, timerAudioService: audioService);
        await _finishCoursePreview(tester);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audioService.pauseBgmCount, 0);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        expect(audioService.pauseBgmCount, 1);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audioService.pauseBgmCount, 1);
        expect(audioService.startOrResumeBgmCount, 1);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 2);
      },
    );

    testWidgets(
      'timer expiring while inactive stops BGM immediately and defers alarm until resumed',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        var now = DateTime(2026, 1, 1, 8);
        final audioService = _FakeTimerAudioService();
        await _pumpTimer(
          tester,
          now: () => now,
          timerAudioService: audioService,
        );
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audioService.pauseBgmCount, 0);

        now = now.add(const Duration(minutes: 6));
        await tester.pump(const Duration(milliseconds: 250));
        expect(audioService.stopBgmCount, 1);
        expect(audioService.startTimerEndAlarmCount, 0);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 1);
        expect(audioService.startTimerEndAlarmCount, 1);
      },
    );

    testWidgets('rapid lifecycle transitions avoid duplicate BGM commands', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final audioService = _FakeTimerAudioService();
      await _pumpTimer(tester, timerAudioService: audioService);
      await _finishCoursePreview(tester);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }

      expect(audioService.pauseBgmCount, 1);
      expect(audioService.startOrResumeBgmCount, 2);
    });

    testWidgets(
      'initial inactive mount and preview ending during inactive wait until resumed',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final now = DateTime(2026, 1, 1, 8);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        final audioService = _FakeTimerAudioService();
        await _pumpTimer(
          tester,
          now: () => now,
          restoredSession: ActiveMealTimerSession(
            sessionId: 'inactive-mount-session',
            startedAt: now.subtract(const Duration(minutes: 1)),
            config: _timerConfig(),
            state: ActiveMealTimerSessionState.running,
          ),
          timerAudioService: audioService,
        );
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 0);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // Preview ending during inactive does not start BGM until resumed.
        final previewAudio = _FakeTimerAudioService();
        await _pumpTimer(tester, timerAudioService: previewAudio);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await _finishCoursePreview(tester);
        expect(previewAudio.startOrResumeBgmCount, 0);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(previewAudio.startOrResumeBgmCount, 1);
      },
    );

    testWidgets('Mealtime skips startup BGM with external audio', (
      tester,
    ) async {
      final audio = _FakeTimerAudioService();
      final monitor = FakeAudioInterruptionMonitor(
        initialState: const AudioSystemState(isOtherAudioPlaying: true),
      );
      addTearDown(monitor.dispose);
      await _pumpTimer(
        tester,
        timerAudioService: audio,
        audioInterruptionMonitor: monitor,
      );
      await _finishCoursePreview(tester);
      expect(audio.playReadyStartBeepCount, 1);
      expect(audio.startOrResumeBgmCount, 0);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    });

    for (final alarmEnabled in [true, false]) {
      testWidgets(
        'Meal alarm and BGM are independent, alarm enabled: $alarmEnabled',
        (tester) async {
          final audio = _FakeTimerAudioService();
          var now = DateTime(2026, 6, 10, 8);
          await _pumpTimer(
            tester,
            now: () => now,
            timerAudioService: audio,
            config: _timerConfig(soundEnabled: false).copyWith(
              bgmEnabled: !alarmEnabled,
              endAlarmEnabled: alarmEnabled,
            ),
          );
          await _finishCoursePreview(tester);
          expect(audio.playReadyStartBeepCount, 0);
          expect(audio.startOrResumeBgmCount, alarmEnabled ? 0 : 1);
          now = now.add(const Duration(hours: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(audio.startTimerEndAlarmCount, alarmEnabled ? 1 : 0);
        },
      );
    }

    testWidgets(
      'normal background resume checks queryState and suppresses when other audio plays',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final audioService = _FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await _pumpTimer(
          tester,
          timerAudioService: audioService,
          audioInterruptionMonitor: monitor,
        );
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);

        monitor.calls.clear();
        monitor.state = const AudioSystemState(isOtherAudioPlaying: true);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(monitor.calls, ['queryState']);
        expect(audioService.startOrResumeBgmCount, 1);

        monitor.state = const AudioSystemState(isOtherAudioPlaying: false);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 1);
      },
    );

    testWidgets(
      'interruption handling, missed ended two-step verification, and shouldResume:false escape hatches',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final audioService = _FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor(reactivationResult: false);
        addTearDown(monitor.dispose);
        await _pumpTimer(
          tester,
          timerAudioService: audioService,
          audioInterruptionMonitor: monitor,
        );
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);

        // Interruption began pauses BGM; missed ended + failed reactivation stays paused.
        monitor.emitBegan();
        await tester.pump();
        expect(audioService.pauseBgmCount, 1);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.reactivatedIds, [1]);
        expect(audioService.startOrResumeBgmCount, 1);

        // Next resumed succeeds -> resumes BGM.
        monitor.reactivationResult = true;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.reactivatedIds, [1, 2]);
        expect(audioService.startOrResumeBgmCount, 2);

        // interruptionEnded(shouldResume: false) suppresses until sound toggle OFF->ON.
        monitor.emitBegan();
        await tester.pump();
        monitor.emitEnded(shouldResume: false);
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 2);

        await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
        await tester.pump();
        expect(monitor.reactivatedIds, [1, 2, 3]);
        expect(audioService.startOrResumeBgmCount, 3);
      },
    );

    testWidgets('audible voice blocks stale session deactivation', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      var now = DateTime(2026, 1, 1, 8);
      final audioService = _FakeTimerAudioService();
      final monitor = FakeAudioInterruptionMonitor()..holdReactivations = true;
      addTearDown(monitor.dispose);
      await _pumpTimer(
        tester,
        now: () => now,
        voice: _AudibleVoice(),
        timerAudioService: audioService,
        audioInterruptionMonitor: monitor,
      );
      await _finishCoursePreview(tester);
      expect(audioService.startOrResumeBgmCount, 1);

      monitor.holdQueries = true;
      monitor.emitBegan();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(monitor.pendingQueries, hasLength(1));

      // Ticks do not invalidate pending queryState.
      for (var i = 0; i < 3; i++) {
        now = now.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
      monitor.pendingQueries.single.complete(const AudioSystemState());
      await tester.pump();
      expect(monitor.pendingReactivations, hasLength(1));

      // Second interruptionBegan invalidates in-flight reactivation.
      monitor.emitBegan();
      await tester.pump();
      monitor.pendingReactivations.single.completer.complete(true);
      await tester.pump();
      expect(audioService.startOrResumeBgmCount, 1);
      expect(monitor.deactivatedIds, isEmpty);
      expect(
        monitor.calls.where((c) => c.startsWith('deactivateAudioSession')),
        isEmpty,
      );
    });

    testWidgets(
      'async race protection: ticks keep generation, second began invalidates, stale activation compensates safely',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        var now = DateTime(2026, 1, 1, 8);
        final audioService = _FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor()
          ..holdReactivations = true;
        addTearDown(monitor.dispose);
        await _pumpTimer(
          tester,
          now: () => now,
          timerAudioService: audioService,
          audioInterruptionMonitor: monitor,
        );
        await _finishCoursePreview(tester);
        expect(audioService.startOrResumeBgmCount, 1);

        monitor.holdQueries = true;
        monitor.emitBegan();
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(1));

        // Ticks do not invalidate pending queryState.
        for (var i = 0; i < 3; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        monitor.pendingQueries.single.complete(const AudioSystemState());
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(1));

        // Second interruptionBegan invalidates in-flight reactivation -> compensates id:1 when it returns true.
        monitor.emitBegan();
        await tester.pump();
        monitor.pendingReactivations.single.completer.complete(true);
        await tester.pump();
        expect(audioService.startOrResumeBgmCount, 1);
        expect(monitor.deactivatedIds, [1]);

        // Arrival during in-flight reactivation must skip compensation to protect end alarm.
        monitor.deactivatedIds.clear();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        monitor.pendingQueries.last.complete(const AudioSystemState());
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(2));

        now = now.add(const Duration(minutes: 6));
        await tester.pump(const Duration(milliseconds: 250));
        expect(audioService.startTimerEndAlarmCount, 1);

        monitor.pendingReactivations.last.completer.complete(true);
        await tester.pump();
        expect(monitor.deactivatedIds, isEmpty);
      },
    );
  });
}

MealTimerConfig _timerConfig({
  bool soundEnabled = true,
  Duration duration = const Duration(minutes: 5),
}) {
  return MealTimerConfig.defaults().copyWith(
    duration: duration,
    soundEnabled: soundEnabled,
    bgmEnabled: soundEnabled,
    endAlarmEnabled: soundEnabled,
  );
}

class _AudibleVoice extends NoOpMotivationAudioService {
  @override
  bool get isPlaying => true;
}

Future<void> _pumpTimer(
  WidgetTester tester, {
  MealTimerConfig? config,
  DateTime Function()? now,
  ActiveMealTimerSession? restoredSession,
  ActiveMealTimerSessionStore? activeSessionStore,
  ValueChanged<MealTimerConfig>? onConfigChanged,
  AudioInterruptionMonitor? audioInterruptionMonitor,
  MotivationAudioService? voice,
  required TimerAudioService timerAudioService,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: AppTexts.supportedLocales,
      locale: const Locale('ko'),
      home: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (_) => const Scaffold(body: Center(child: Text('타이머 닫힘'))),
        ),
        onGenerateInitialRoutes: (navigator, initialRoute) {
          return [
            MaterialPageRoute<void>(
              builder: (_) =>
                  const Scaffold(body: Center(child: Text('타이머 닫힘'))),
            ),
            MaterialPageRoute<void>(
              builder: (_) => TimerScreen(
                config: config ?? _timerConfig(),
                restoredSession: restoredSession,
                mealProgressService: TestMealProgressService(),
                activeSessionStore: activeSessionStore ?? testActiveSessions,
                motivationAudioService: voice,
                timerAudioService: timerAudioService,
                audioInterruptionMonitor: audioInterruptionMonitor,
                now: now,
                onConfigChanged: onConfigChanged ?? (_) {},
              ),
            ),
          ];
        },
      ),
    ),
  );
  await tester.pump();
}

Future<void> _finishCoursePreview(WidgetTester tester) async {
  for (var i = 0; i < 8; i += 1) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pump();
}

Future<void> _finishLongCoursePreview(WidgetTester tester) async {
  for (var i = 0; i < 30; i += 1) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pump();
}

class _FakeTimerAudioService implements TimerAudioService {
  var startOrResumeBgmCount = 0;
  var pauseBgmCount = 0;
  var stopBgmCount = 0;
  var playMarkerSfxCount = 0;
  var playCourseLoadingCount = 0;
  var stopCourseLoadingCount = 0;
  var playReadyStartBeepCount = 0;
  var stopReadyStartBeepCount = 0;
  var playFinishDriveShortSfxCount = 0;
  var playFinishDriveLongSfxCount = 0;
  var stopFinishDriveSfxCount = 0;
  var playFinishArrivalSfxCount = 0;
  var startTimerEndAlarmCount = 0;
  var stopTimerEndAlarmCount = 0;
  var stopAllCount = 0;
  var disposeCount = 0;
  var stopEffectsCount = 0;

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) async {
    startOrResumeBgmCount += 1;
  }

  @override
  Future<void> pauseBgm() async {
    pauseBgmCount += 1;
  }

  @override
  Future<void> stopBgm() async {
    stopBgmCount += 1;
  }

  @override
  Future<void> playMarkerSfx() async {
    playMarkerSfxCount += 1;
  }

  @override
  Future<void> playCourseLoading() async {
    playCourseLoadingCount += 1;
  }

  @override
  Future<void> stopCourseLoading() async {
    stopCourseLoadingCount += 1;
  }

  @override
  Future<void> playReadyStartBeep() async {
    playReadyStartBeepCount += 1;
  }

  @override
  Future<void> stopReadyStartBeep() async {
    stopReadyStartBeepCount += 1;
  }

  @override
  Future<void> playFinishDriveShortSfx() async {
    playFinishDriveShortSfxCount += 1;
  }

  @override
  Future<void> playFinishDriveLongSfx() async {
    playFinishDriveLongSfxCount += 1;
  }

  @override
  Future<void> stopFinishDriveSfx() async {
    stopFinishDriveSfxCount += 1;
  }

  @override
  Future<void> playFinishArrivalSfx() async {
    playFinishArrivalSfxCount += 1;
  }

  @override
  Future<void> startTimerEndAlarm() async {
    startTimerEndAlarmCount += 1;
  }

  @override
  Future<void> stopTimerEndAlarm() async {
    stopTimerEndAlarmCount += 1;
  }

  @override
  Future<void> stopEffects() async => stopEffectsCount += 1;

  @override
  Future<void> stopAll() async {
    stopAllCount += 1;
  }

  @override
  Future<void> dispose() async {
    disposeCount += 1;
  }
}

class _DelayedClearActiveSessionStore extends ActiveMealTimerSessionStore {
  ActiveMealTimerSession? _session;
  Completer<void>? _clearCompleter;

  bool get clearStarted => _clearCompleter != null;

  @override
  Future<void> save(ActiveMealTimerSession session) async {
    _session = session;
  }

  @override
  Future<ActiveMealTimerSession?> load() async {
    return _session;
  }

  @override
  Future<void> clear() async {
    _clearCompleter = Completer<void>();
    await _clearCompleter!.future;
    _session = null;
  }

  void completeClear() {
    _clearCompleter?.complete();
  }
}
