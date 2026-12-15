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

  setUp(() {
    monitor = FakeAudioInterruptionMonitor();
    playback = [];
    commands = [];
    coordinator = TimerBgmLifecycleCoordinator(
      monitor: monitor,
      initialLifecycleState: AppLifecycleState.resumed,
      startOrResumeBgm: () {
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
      canDeactivateAudioSessionSafely: () => true,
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
    expect(monitor.deactivatedIds, isEmpty);
  });
}
