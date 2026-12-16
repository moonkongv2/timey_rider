import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/shared/audio/timer_bgm_lifecycle_coordinator.dart';

import '../support/fake_audio_interruption_monitor.dart';

void main() {
  late FakeAudioInterruptionMonitor monitor;
  late TimerBgmLifecycleCoordinator coordinator;
  late List<Completer<void>> playback;
  late List<String> commands;

  late List<bool Function()> guards;
  late List<Future<void> Function()> compensation;
  var independentAudio = false;

  setUp(() {
    guards = [];
    compensation = [];
    independentAudio = false;
    monitor = FakeAudioInterruptionMonitor();
    playback = [];
    commands = [];
    coordinator = TimerBgmLifecycleCoordinator(
      monitor: monitor,
      initialLifecycleState: AppLifecycleState.resumed,
      startOrResumeBgm: (current) {
        guards.add(current);
        commands.add('play');
        final request = Completer<void>();
        playback.add(request);
        return request.future;
      },
      pauseBgm: () async => commands.add('pause'),
      stopBgm: () async => commands.add('stop'),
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
      canDeactivateAudioSessionSafely: () => !independentAudio,
      serializeCompensation: (action) async => compensation.add(action),
    );
  });

  tearDown(() async {
    coordinator.dispose();
    await monitor.dispose();
  });

  test(
    'only successful playback becomes playing and failure waits for a new event',
    () async {
      coordinator.sync();
      await pumpEventQueue();
      expect(coordinator.currentTarget, TimerBgmTarget.stopped);

      playback.single.completeError(StateError('Native playback failed'));
      await pumpEventQueue();
      expect(coordinator.currentTarget, TimerBgmTarget.stopped);
      coordinator.sync();
      coordinator.sync();
      await pumpEventQueue();
      expect(commands, ['play']);

      coordinator.onAppLifecycleStateChanged(AppLifecycleState.inactive);
      coordinator.sync();
      coordinator.onAppLifecycleStateChanged(AppLifecycleState.resumed);
      coordinator.sync();
      await pumpEventQueue();
      expect(commands, ['play', 'pause', 'play']);
      playback.last.complete();
      await pumpEventQueue();
      expect(coordinator.currentTarget, TimerBgmTarget.playing);
    },
  );

  test('late playback result leaves a newer pause in effect', () async {
    coordinator.sync();
    await pumpEventQueue();
    coordinator.onAppLifecycleStateChanged(AppLifecycleState.hidden);
    coordinator.sync();
    playback.single.complete();
    await pumpEventQueue();
    expect(commands, ['play', 'pause']);
    expect(coordinator.currentTarget, TimerBgmTarget.paused);
  });

  test(
    'old start stays invalid on resume and only the latest can play',
    () async {
      coordinator.sync();
      await pumpEventQueue();
      final first = guards.single;
      expect(first(), isTrue);
      coordinator.onAppLifecycleStateChanged(AppLifecycleState.paused);
      coordinator.sync();
      expect(first(), isFalse);
      coordinator.onAppLifecycleStateChanged(AppLifecycleState.resumed);
      coordinator.sync();
      await pumpEventQueue();
      expect(first(), isFalse);
      expect(guards.last(), isTrue);
      playback.first.complete();
      playback.last.complete();
      await pumpEventQueue();
      expect(coordinator.currentTarget, TimerBgmTarget.playing);
    },
  );

  for (final race in [
    'idle',
    'allocated only',
    'voice or alarm',
    'marker',
    'audible marker',
    'marker after scheduling',
    'new success',
    'new failure',
    'disposed',
  ]) {
    test(
      'queued stale activation rechecks ownership before cleanup: $race',
      () async {
        if (race == 'audible marker') {
          coordinator.trackMarkerPlayback(Future<void>.value());
          await pumpEventQueue();
        }
        monitor.holdReactivations = true;
        coordinator.sync();
        await pumpEventQueue();
        playback.single.complete();
        monitor.emitBegan();
        await pumpEventQueue();
        monitor.emitEnded(shouldResume: true);
        await pumpEventQueue();
        final initial = monitor.pendingReactivations.single;
        monitor.emitBegan();
        await pumpEventQueue();
        initial.completer.complete(true);
        await pumpEventQueue();
        if (race == 'audible marker') {
          expect(compensation, isEmpty);
          expect(
            monitor.calls.where((c) => c.startsWith('deactivateAudioSession')),
            isEmpty,
          );
          return;
        }
        expect(compensation, hasLength(1));
        final marker = Completer<void>();
        switch (race) {
          case 'allocated only':
            monitor.nextActivationId();
          case 'voice or alarm':
            independentAudio = true;
          case 'marker after scheduling':
            coordinator.trackMarkerPlayback(Future<void>.value());
            await pumpEventQueue();
          case 'marker':
            coordinator.trackMarkerPlayback(marker.future);
          case 'new success':
          case 'new failure':
            monitor.holdReactivations = false;
            monitor.reactivationResult = race == 'new success';
            expect(
              await monitor.reactivateAudioSession(monitor.nextActivationId()),
              monitor.reactivationResult,
            );
          case 'disposed':
            coordinator.dispose();
        }
        await compensation.single();
        marker.complete();
        final shouldClean = race == 'idle' || race == 'allocated only';
        expect(
          monitor.calls.where((c) => c.startsWith('deactivateAudioSession')),
          hasLength(shouldClean ? 1 : 0),
        );
        expect(
          monitor.deactivatedIds,
          shouldClean ? [initial.activationId] : isEmpty,
        );
        expect(commands, ['play', 'pause']);
      },
    );
  }

  test('disposed presentation ignores a successful late activation', () async {
    monitor.holdReactivations = true;
    coordinator.sync();
    await pumpEventQueue();
    playback.single.complete();
    monitor.emitBegan();
    await pumpEventQueue();
    monitor.emitEnded(shouldResume: true);
    await pumpEventQueue();
    final activation = monitor.pendingReactivations.single.completer;

    coordinator.dispose();
    activation.complete(true);
    await pumpEventQueue();
    expect(commands, ['play', 'pause']);
    expect(compensation, isEmpty);
    expect(monitor.deactivatedIds, isEmpty);
  });
}
