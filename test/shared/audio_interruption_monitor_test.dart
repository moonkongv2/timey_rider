import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/shared/audio/audio_interruption_monitor.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const methodChannel = MethodChannel('com.timeyrider.app/audio_interruption');
  const eventChannel = EventChannel(
    'com.timeyrider.app/audio_interruption_events',
  );

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      methodChannel,
      null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(eventChannel.name),
      null,
    );
  });

  test(
    'PlatformAudioInterruptionMonitor handles iOS channel calls and events',
    () async {
      final calls = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(methodChannel, (
        call,
      ) async {
        calls.add(call);
        return switch (call.method) {
          'queryState' => {
            'isOtherAudioPlaying': true,
            'secondaryAudioShouldBeSilencedHint': false,
            'isCallActive': false,
            'supportsSessionReactivation': true,
          },
          'reactivateAudioSession' => true,
          'deactivateAudioSessionIfMatching' => true,
          _ => null,
        };
      });
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(eventChannel.name),
        (call) async => null,
      );

      final monitor = PlatformAudioInterruptionMonitor(
        isIOSOverride: true,
        isAndroidOverride: false,
      );
      expect(monitor.isSupported, isTrue);

      final events = <AudioInterruptionEvent>[];
      final sub = monitor.events.listen(events.add);
      await Future<void>.delayed(Duration.zero);

      binding.channelBuffers.push(
        eventChannel.name,
        const StandardMethodCodec().encodeSuccessEnvelope({'type': 'began'}),
        (_) {},
      );
      binding.channelBuffers.push(
        eventChannel.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'type': 'ended',
          'shouldResume': true,
        }),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);

      binding.channelBuffers.push(
        eventChannel.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'type': 'externalAudioBegan',
        }),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);

      expect(events, hasLength(3));
      expect(events[0].type, AudioInterruptionEventType.began);
      expect(events[1].type, AudioInterruptionEventType.ended);
      expect(events[1].shouldResume, isTrue);
      expect(events[2].type, AudioInterruptionEventType.externalAudioBegan);

      final state = await monitor.queryState();
      expect(state.isOtherAudioPlaying, isTrue);
      expect(state.isOtherAudioActive, isTrue);
      expect(state.supportsSessionReactivation, isTrue);

      final id = monitor.nextActivationId();
      expect(id, greaterThan(0));
      expect(
        PlatformAudioInterruptionMonitor().nextActivationId(),
        greaterThan(id),
      );
      expect(await monitor.reactivateAudioSession(id), isTrue);
      await monitor.deactivateAudioSessionIfMatching(id);

      expect(calls.map((c) => c.method).toList(), [
        'queryState',
        'reactivateAudioSession',
        'deactivateAudioSessionIfMatching',
      ]);
      await sub.cancel();
    },
  );

  test(
    'PlatformAudioInterruptionMonitor Android mode is read-only queryState',
    () async {
      final calls = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(methodChannel, (
        call,
      ) async {
        calls.add(call);
        final appAudioStopped =
            (call.arguments as Map)['appAudioStopped'] == true;
        return {
          'isOtherAudioPlaying': appAudioStopped,
          'isOtherAudioKnown': appAudioStopped,
          'secondaryAudioShouldBeSilencedHint': false,
          'isCallActive': true,
          'supportsSessionReactivation': false,
        };
      });

      final monitor = PlatformAudioInterruptionMonitor(
        isIOSOverride: false,
        isAndroidOverride: true,
      );
      expect(monitor.isSupported, isTrue);

      final state = await monitor.queryState();
      expect(state.isCallActive, isTrue);
      expect(state.isOtherAudioKnown, isFalse);
      expect(state.isOtherAudioActive, isFalse);
      final quietState = await monitor.queryStateWithAppAudioStopped();
      expect(quietState.isOtherAudioKnown, isTrue);
      expect(quietState.isOtherAudioActive, isTrue);
      expect(state.supportsSessionReactivation, isFalse);

      expect(await monitor.reactivateAudioSession(1), isTrue);
      await monitor.deactivateAudioSessionIfMatching(1);

      expect(calls.map((c) => c.method).toList(), ['queryState', 'queryState']);
    },
  );
  test(
    'Failed lookup stays unknown and leaves iOS activation available',
    () async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        methodChannel,
        (call) async => throw PlatformException(code: 'unavailable'),
      );
      final monitor = PlatformAudioInterruptionMonitor(
        isIOSOverride: true,
        isAndroidOverride: false,
      );
      final state = await monitor.queryState();
      expect(state.isOtherAudioKnown, isFalse);
      expect(state.isOtherAudioActive, isFalse);
      expect(state.supportsSessionReactivation, isTrue);
    },
  );
}
