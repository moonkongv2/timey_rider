import 'dart:async';

import 'package:timey_rider/shared/audio/audio_interruption_monitor.dart';

class FakeAudioInterruptionMonitor extends AudioInterruptionMonitor {
  FakeAudioInterruptionMonitor({
    this.supported = true,
    this.requiresQuietPlaybackCheck = false,
    AudioSystemState? initialState,
    this.reactivationResult = true,
  }) : state = initialState ?? const AudioSystemState();

  final bool supported;
  @override
  final bool requiresQuietPlaybackCheck;
  AudioSystemState state;
  bool reactivationResult;

  final _controller = StreamController<AudioInterruptionEvent>.broadcast();
  final List<String> calls = [];
  final List<int> reactivatedIds = [];
  final List<int> deactivatedIds = [];
  final List<Completer<AudioSystemState>> pendingQueries = [];
  final List<({int activationId, Completer<bool> completer})>
  pendingReactivations = [];

  bool holdQueries = false;
  bool holdReactivations = false;
  int latestNativeActivationId = 0;

  @override
  int get latestActivationRequest => latestNativeActivationId;

  @override
  bool get isSupported => supported;

  @override
  Stream<AudioInterruptionEvent> get events => _controller.stream;

  void emitExternalAudioBegan() {
    _controller.add(
      const AudioInterruptionEvent(
        type: AudioInterruptionEventType.externalAudioBegan,
      ),
    );
  }

  void emitBegan() {
    _controller.add(
      const AudioInterruptionEvent(type: AudioInterruptionEventType.began),
    );
  }

  void emitEnded({required bool shouldResume}) {
    _controller.add(
      AudioInterruptionEvent(
        type: AudioInterruptionEventType.ended,
        shouldResume: shouldResume,
      ),
    );
  }

  @override
  Future<AudioSystemState> queryState() {
    return _query('queryState');
  }

  @override
  Future<AudioSystemState> queryStateWithAppAudioStopped() =>
      _query('queryStateWithAppAudioStopped');

  Future<AudioSystemState> _query(String method) {
    calls.add(method);
    if (holdQueries) {
      final completer = Completer<AudioSystemState>();
      pendingQueries.add(completer);
      return completer.future;
    }
    return Future<AudioSystemState>.value(state);
  }

  @override
  Future<bool> reactivateAudioSession(int activationId) {
    calls.add('reactivateAudioSession:$activationId');
    reactivatedIds.add(activationId);
    if (activationId > latestNativeActivationId) {
      latestNativeActivationId = activationId;
    }
    if (holdReactivations) {
      final completer = Completer<bool>();
      pendingReactivations.add((
        activationId: activationId,
        completer: completer,
      ));
      return completer.future;
    }
    return Future<bool>.value(reactivationResult);
  }

  @override
  Future<void> deactivateAudioSessionIfMatching(int activationId) async {
    calls.add('deactivateAudioSessionIfMatching:$activationId');
    if (activationId == latestNativeActivationId) {
      deactivatedIds.add(activationId);
    }
  }

  Future<void> dispose() => _controller.close();
}
