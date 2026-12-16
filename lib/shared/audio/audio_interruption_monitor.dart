import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AudioInterruptionEventType { began, ended, externalAudioBegan }

class AudioInterruptionEvent {
  const AudioInterruptionEvent({required this.type, this.shouldResume = false});

  final AudioInterruptionEventType type;
  final bool shouldResume;
}

class AudioSystemState {
  const AudioSystemState({
    this.isOtherAudioPlaying = false,
    this.isOtherAudioKnown = true,
    this.secondaryAudioShouldBeSilencedHint = false,
    this.isCallActive = false,
    this.supportsSessionReactivation = true,
  });

  final bool isOtherAudioPlaying;
  final bool isOtherAudioKnown;
  final bool secondaryAudioShouldBeSilencedHint;
  final bool isCallActive;
  final bool supportsSessionReactivation;

  bool get isOtherAudioActive =>
      isOtherAudioPlaying || secondaryAudioShouldBeSilencedHint;
}

abstract class AudioInterruptionMonitor {
  int _lastActivationId = 0;

  Stream<AudioInterruptionEvent> get events;

  bool get isSupported;

  int nextActivationId() => ++_lastActivationId;

  // Allocation alone does not change native ownership. Swift advances this
  // fence on submission, even when setActive subsequently fails.
  int get latestActivationRequest => 0;

  Future<AudioSystemState> queryState();

  bool get requiresQuietPlaybackCheck => false;

  Future<AudioSystemState> queryStateWithAppAudioStopped() => queryState();

  Future<bool> reactivateAudioSession(int activationId);

  Future<void> deactivateAudioSessionIfMatching(int activationId);
}

class NoopAudioInterruptionMonitor extends AudioInterruptionMonitor {
  @override
  Stream<AudioInterruptionEvent> get events =>
      const Stream<AudioInterruptionEvent>.empty();

  @override
  bool get isSupported => false;

  @override
  Future<AudioSystemState> queryState() async => const AudioSystemState(
    isOtherAudioKnown: false,
    supportsSessionReactivation: false,
  );

  @override
  Future<bool> reactivateAudioSession(int activationId) async => true;

  @override
  Future<void> deactivateAudioSessionIfMatching(int activationId) async {}
}

class PlatformAudioInterruptionMonitor extends AudioInterruptionMonitor {
  PlatformAudioInterruptionMonitor({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    @visibleForTesting bool? isIOSOverride,
    @visibleForTesting bool? isAndroidOverride,
  }) : _methodChannel =
           methodChannel ??
           const MethodChannel('com.timeyrider.app/audio_interruption'),
       _eventChannel =
           eventChannel ??
           const EventChannel('com.timeyrider.app/audio_interruption_events'),
       _isIOS = isIOSOverride ?? (!kIsWeb && Platform.isIOS),
       _isAndroid = isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);

  static final PlatformAudioInterruptionMonitor instance =
      PlatformAudioInterruptionMonitor();

  static int _lastPlatformActivationId = 0;
  static int _latestRequest = 0;

  @override
  int get latestActivationRequest => _latestRequest;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final bool _isIOS;
  final bool _isAndroid;
  Stream<AudioInterruptionEvent>? _broadcastEvents;

  @override
  bool get isSupported => _isIOS || _isAndroid;

  @override
  int nextActivationId() {
    // The native bridge can outlive a Dart hot restart. Keep its IDs ordered.
    final now = Timeline.now;
    return _lastPlatformActivationId = now > _lastPlatformActivationId
        ? now
        : _lastPlatformActivationId + 1;
  }

  @override
  Stream<AudioInterruptionEvent> get events {
    if (!_isIOS) {
      return const Stream<AudioInterruptionEvent>.empty();
    }
    return _broadcastEvents ??= _eventChannel
        .receiveBroadcastStream()
        .map(_parseEvent)
        .where((event) => event != null)
        .cast<AudioInterruptionEvent>()
        .handleError((Object error, StackTrace stackTrace) {
          debugPrint('Audio interruption event stream error: $error');
          debugPrintStack(stackTrace: stackTrace);
        });
  }

  @override
  Future<AudioSystemState> queryState() => _queryState();

  @override
  bool get requiresQuietPlaybackCheck => _isAndroid;

  @override
  Future<AudioSystemState> queryStateWithAppAudioStopped() =>
      _queryState(appAudioStopped: true);

  Future<AudioSystemState> _queryState({bool appAudioStopped = false}) async {
    if (!isSupported) {
      return const AudioSystemState(supportsSessionReactivation: false);
    }
    try {
      final result = await _methodChannel
          .invokeMapMethod<String, dynamic>(
            'queryState',
            _isAndroid ? {'appAudioStopped': appAudioStopped} : null,
          )
          .timeout(const Duration(seconds: 2));
      if (result == null) {
        return AudioSystemState(
          isOtherAudioKnown: false,
          supportsSessionReactivation: _isIOS,
        );
      }
      return AudioSystemState(
        isOtherAudioPlaying: result['isOtherAudioPlaying'] == true,
        isOtherAudioKnown: result['isOtherAudioKnown'] != false,
        secondaryAudioShouldBeSilencedHint:
            result['secondaryAudioShouldBeSilencedHint'] == true,
        isCallActive: result['isCallActive'] == true,
        supportsSessionReactivation:
            result['supportsSessionReactivation'] == true,
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to query native audio state: $error');
      debugPrintStack(stackTrace: stackTrace);
      return AudioSystemState(
        isOtherAudioKnown: false,
        supportsSessionReactivation: _isIOS,
      );
    }
  }

  @override
  Future<bool> reactivateAudioSession(int activationId) async {
    if (!_isIOS) {
      return true;
    }
    if (activationId > _latestRequest) _latestRequest = activationId;
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'reactivateAudioSession',
        {
          'activationId': activationId,
          if (!kReleaseMode) 'reportOutputRoute': true,
        },
      );
      return result == true;
    } catch (error, stackTrace) {
      debugPrint('Unable to reactivate native audio session: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  @override
  Future<void> deactivateAudioSessionIfMatching(int activationId) async {
    if (!_isIOS) {
      return;
    }
    try {
      await _methodChannel.invokeMethod<bool>(
        'deactivateAudioSessionIfMatching',
        {'activationId': activationId},
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to deactivate stale native audio session: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  AudioInterruptionEvent? _parseEvent(dynamic raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type == 'began') {
      return const AudioInterruptionEvent(
        type: AudioInterruptionEventType.began,
      );
    }
    if (type == 'externalAudioBegan') {
      return const AudioInterruptionEvent(
        type: AudioInterruptionEventType.externalAudioBegan,
      );
    }
    if (type == 'ended') {
      return AudioInterruptionEvent(
        type: AudioInterruptionEventType.ended,
        shouldResume: raw['shouldResume'] == true,
      );
    }
    return null;
  }
}
