import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/audio/mixing_audio_player.dart';

import 'support/fake_audio_interruption_monitor.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('xyz.luan/audioplayers');
  final calls = <MethodCall>[];
  final playerIds = <String>[];
  Completer<void>? releaseModeBlocked;
  Completer<void>? releaseModeEntered;
  bool failPlayback = false;
  void Function()? onPrepare;
  Object? failingStopPlayer;
  late AudioplayersTimerAudioService service;

  setUp(() {
    calls.clear();
    playerIds.clear();
    releaseModeBlocked = null;
    releaseModeEntered = null;
    failPlayback = false;
    failingStopPlayer = null;
    AudioCache.instance.loadedFiles['audio/timer_end.mp3'] = File(
      'assets/audio/timer_end.mp3',
    ).absolute.uri;
    AudioCache.instance.loadedFiles['audio/timer_bgm/timer_bgm_short.mp3'] =
        File('assets/audio/timer_bgm/timer_bgm_short.mp3').absolute.uri;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global/events'),
      (_) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      final args = call.arguments as Map;
      final id = args['playerId'] as String;
      if (call.method == 'create') {
        playerIds.add(id);
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('xyz.luan/audioplayers/events/$id'),
          (_) async => null,
        );
      }
      if (call.method == 'setReleaseMode' && releaseModeBlocked != null) {
        releaseModeEntered!.complete();
        await releaseModeBlocked!.future;
      }
      if (call.method == 'setPlayerMode' && failPlayback) {
        throw PlatformException(code: 'test-playback-failure');
      }
      if (call.method == 'stop' && id == failingStopPlayer) {
        throw PlatformException(code: 'test-stop-failure');
      }
      if (call.method == 'setSourceUrl') {
        onPrepare?.call();
        binding.channelBuffers.push(
          'xyz.luan/audioplayers/events/$id',
          const StandardMethodCodec().encodeSuccessEnvelope({
            'event': 'audio.onPrepared',
            'value': true,
          }),
          (_) {},
        );
      }
      return null;
    });
    service = AudioplayersTimerAudioService();
  });

  test('OFF during BGM source preparation prevents native resume', () async {
    var allowed = true;
    onPrepare = () => allowed = false;
    addTearDown(() => onPrepare = null);
    await service.startOrResumeBgm(canStart: () => allowed);
    expect(allowed, isFalse);
    expect(calls.where((call) => call.method == 'resume'), isEmpty);
    allowed = true;
    await service.startOrResumeBgm(canStart: () => allowed);
    expect(calls.where((call) => call.method == 'resume'), hasLength(1));
  });

  tearDown(() async {
    await service.dispose();
    for (final id in playerIds) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('xyz.luan/audioplayers/events/$id'),
        null,
      );
    }
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    AudioCache.instance.loadedFiles.clear();
  });

  test('iOS playback waits for the mixed session before playing', () async {
    final monitor = FakeAudioInterruptionMonitor()..holdReactivations = true;
    addTearDown(monitor.dispose);
    final player = IosMixingAudioPlayer(monitor);
    addTearDown(player.dispose);

    final play = player.play(AssetSource('audio/timer_end.mp3'));
    await pumpEventQueue();
    expect(calls.where((call) => call.method == 'setSourceUrl'), hasLength(1));
    expect(calls.where((call) => call.method == 'resume'), isEmpty);
    monitor.pendingReactivations.single.completer.complete(true);
    await play;
    expect(calls.where((call) => call.method == 'resume'), hasLength(1));

    await player.pause();
    final resume = player.resume();
    await pumpEventQueue();
    expect(monitor.reactivatedIds, [1, 2]);
    await player.stop();
    monitor.pendingReactivations.last.completer.complete(true);
    await resume;
    expect(calls.where((call) => call.method == 'resume'), hasLength(1));
  });

  test('OFF during iOS activation prevents native BGM resume', () async {
    final monitor = FakeAudioInterruptionMonitor()..holdReactivations = true;
    addTearDown(monitor.dispose);
    final player = IosMixingAudioPlayer(monitor);
    addTearDown(player.dispose);
    var allowed = true;
    final start = player.resume(canStart: () => allowed);
    allowed = false;
    monitor.pendingReactivations.single.completer.complete(true);
    await start;
    expect(calls.where((call) => call.method == 'resume'), isEmpty);
  });

  test('iOS activation failure reaches the caller and permits retry', () async {
    final monitor = FakeAudioInterruptionMonitor(reactivationResult: false);
    addTearDown(monitor.dispose);
    final player = IosMixingAudioPlayer(monitor);
    addTearDown(player.dispose);

    await expectLater(
      player.play(AssetSource('audio/timer_end.mp3')),
      throwsStateError,
    );
    expect(calls.where((call) => call.method == 'resume'), isEmpty);
    monitor.holdReactivations = true;
    final stale = player.resume();
    await player.stop();
    monitor.pendingReactivations.single.completer.complete(false);
    await stale;
    expect(calls.where((call) => call.method == 'resume'), isEmpty);
    monitor.holdReactivations = false;
    monitor.reactivationResult = true;
    await player.play(AssetSource('audio/timer_end.mp3'));
    expect(calls.where((call) => call.method == 'resume'), hasLength(1));
  });

  test('Alarm uses loop/mediaPlayer once and stops before disposal', () async {
    await service.startTimerEndAlarm();
    await service.startTimerEndAlarm();
    expect(calls.where((c) => c.method == 'resume'), hasLength(1));
    expect(
      calls.singleWhere((c) => c.method == 'setReleaseMode').arguments,
      containsPair('releaseMode', 'ReleaseMode.loop'),
    );
    expect(
      calls.singleWhere((c) => c.method == 'setPlayerMode').arguments,
      containsPair('playerMode', 'PlayerMode.mediaPlayer'),
    );
    final alarmId =
        (calls.singleWhere((c) => c.method == 'resume').arguments
            as Map)['playerId'];
    await service.stopAll();
    expect(
      calls
          .where((c) => c.method == 'stop')
          .map((c) => (c.arguments as Map)['playerId']),
      contains(alarmId),
    );
    await service.dispose();
    expect(
      calls
          .where((c) => c.method == 'dispose')
          .map((c) => (c.arguments as Map)['playerId']),
      contains(alarmId),
    );
    final count = calls.length;
    await service.startTimerEndAlarm();
    expect(calls, hasLength(count));
  });

  for (final dispose in [false, true]) {
    test(
      'Pending start is cancelled by ${dispose ? 'dispose' : 'stop'}',
      () async {
        releaseModeBlocked = Completer<void>();
        releaseModeEntered = Completer<void>();
        final starting = service.startTimerEndAlarm();
        await releaseModeEntered!.future;
        final stopping = dispose
            ? service.dispose()
            : service.stopTimerEndAlarm();
        releaseModeBlocked!.complete();
        await Future.wait([starting, stopping]);
        expect(calls.where((c) => c.method == 'resume'), isEmpty);
      },
    );
  }

  test(
    'Rapid start-stop-start finishes playing, final stop finishes stopped',
    () async {
      final start = service.startTimerEndAlarm();
      final stop = service.stopTimerEndAlarm();
      final restart = service.startTimerEndAlarm();
      await Future.wait([start, stop, restart]);
      final playback = calls
          .where((c) => ['resume', 'stop'].contains(c.method))
          .toList();
      expect(playback.last.method, 'resume');
      await service.stopTimerEndAlarm();
      expect(
        calls.where((c) => ['resume', 'stop'].contains(c.method)).last.method,
        'stop',
      );
    },
  );

  test('BGM stops before alarm playback starts', () async {
    await service.startOrResumeBgm();
    final bgmId =
        (calls.singleWhere((c) => c.method == 'resume').arguments
            as Map)['playerId'];
    calls.clear();
    await service.startTimerEndAlarm();
    final stopped = calls.indexWhere(
      (c) => c.method == 'stop' && (c.arguments as Map)['playerId'] == bgmId,
    );
    final resumed = calls.indexWhere((c) => c.method == 'resume');
    expect(stopped, greaterThanOrEqualTo(0));
    expect(resumed, greaterThan(stopped));
  });

  test('Playback failure does not break stop or later restart', () async {
    failPlayback = true;
    await service.startTimerEndAlarm();
    await service.stopTimerEndAlarm();
    failPlayback = false;
    await service.startTimerEndAlarm();
    expect(calls.where((c) => c.method == 'resume'), hasLength(1));
    await service.stopAll();
  });

  test(
    'CD-06 root alarm reports platform failures and accepts retries',
    () async {
      await service.dispose();
      service = AudioplayersTimerAudioService(propagateAlarmFailures: true);
      calls.clear();
      failPlayback = true;
      await expectLater(
        service.startTimerEndAlarm(),
        throwsA(isA<PlatformException>()),
      );
      failPlayback = false;
      await service.startTimerEndAlarm();
      final resumed = calls.singleWhere((call) => call.method == 'resume');
      final alarmId = (resumed.arguments as Map)['playerId'];
      failingStopPlayer = alarmId;
      await expectLater(
        service.stopTimerEndAlarm(),
        throwsA(isA<PlatformException>()),
      );
      failingStopPlayer = null;
      await service.stopTimerEndAlarm();
      expect(
        calls.where(
          (call) =>
              call.method == 'stop' &&
              (call.arguments as Map)['playerId'] == alarmId,
        ),
        hasLength(2),
      );
    },
  );

  test(
    'pauseBgm followed by startOrResumeBgm resumes without reloading source',
    () async {
      await service.startOrResumeBgm();
      expect(calls.where((c) => c.method == 'setSourceUrl'), hasLength(1));
      expect(calls.where((c) => c.method == 'resume'), hasLength(1));

      await service.pauseBgm();
      expect(calls.where((c) => c.method == 'pause'), hasLength(1));

      await service.startOrResumeBgm();
      expect(calls.where((c) => c.method == 'setSourceUrl'), hasLength(1));
      expect(calls.where((c) => c.method == 'resume'), hasLength(2));
    },
  );

  test(
    'consecutive startOrResumeBgm calls do not duplicate playback',
    () async {
      await Future.wait([
        service.startOrResumeBgm(),
        service.startOrResumeBgm(),
        service.startOrResumeBgm(),
      ]);
      await service.startOrResumeBgm();

      expect(calls.where((c) => c.method == 'setSourceUrl'), hasLength(1));
      expect(calls.where((c) => c.method == 'resume'), hasLength(1));
    },
  );

  for (final action in ['pause', 'stop', 'dispose']) {
    test(
      'in-flight startOrResumeBgm cancelled by $action converges without playback',
      () async {
        releaseModeBlocked = Completer<void>();
        releaseModeEntered = Completer<void>();

        final starting = service.startOrResumeBgm();
        await releaseModeEntered!.future;

        final interrupt = switch (action) {
          'pause' => service.pauseBgm(),
          'stop' => service.stopBgm(),
          _ => service.dispose(),
        };
        releaseModeBlocked!.complete();
        await Future.wait([starting, interrupt]);

        expect(calls.where((c) => c.method == 'resume'), isEmpty);
      },
    );
  }

  test('startOrResumeBgm failure does not block subsequent retry', () async {
    failPlayback = true;
    await expectLater(
      service.startOrResumeBgm(),
      throwsA(isA<PlatformException>()),
    );
    expect(calls.where((c) => c.method == 'resume'), isEmpty);

    failPlayback = false;
    await service.startOrResumeBgm();
    expect(calls.where((c) => c.method == 'resume'), hasLength(1));
  });

  test(
    'queued pauseBgm followed immediately by startOrResumeBgm executes both pause and resume',
    () async {
      await service.startOrResumeBgm();
      calls.clear();

      final pausing = service.pauseBgm();
      final resuming = service.startOrResumeBgm();
      await Future.wait([pausing, resuming]);

      expect(
        calls
            .where((c) => c.method == 'pause' || c.method == 'resume')
            .map((c) => c.method)
            .toList(),
        ['pause', 'resume'],
      );
    },
  );
}
