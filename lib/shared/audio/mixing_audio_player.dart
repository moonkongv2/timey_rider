import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'audio_interruption_monitor.dart';

AudioPlayer createMixingAudioPlayer() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
    ? IosMixingAudioPlayer(PlatformAudioInterruptionMonitor.instance)
    : AudioPlayer();

class IosMixingAudioPlayer extends AudioPlayer {
  IosMixingAudioPlayer(this._monitor);

  final AudioInterruptionMonitor _monitor;
  int _playbackRequest = 0;

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    final request = ++_playbackRequest;
    if (mode != null) await setPlayerMode(mode);
    if (volume != null) await setVolume(volume);
    if (balance != null) await setBalance(balance);
    if (ctx != null) await setAudioContext(ctx);
    if (request != _playbackRequest) return;
    await setSource(source);
    if (request != _playbackRequest) return;
    if (position != null) await seek(position);
    await _resumeIfCurrent(request);
  }

  @override
  Future<void> resume({bool Function()? canStart}) =>
      _resumeIfCurrent(++_playbackRequest, canStart);

  @override
  Future<void> pause() {
    ++_playbackRequest;
    return super.pause();
  }

  @override
  Future<void> stop() {
    ++_playbackRequest;
    return super.stop();
  }

  Future<void> _resumeIfCurrent(
    int request, [
    bool Function()? canStart,
  ]) async {
    if (request != _playbackRequest || state == PlayerState.disposed) return;
    // Share activation IDs with BGM recovery so its stale cleanup cannot
    // deactivate a session that a newer cue has just activated.
    final activated = await _monitor.reactivateAudioSession(
      _monitor.nextActivationId(),
    );
    if (request != _playbackRequest || state == PlayerState.disposed) return;
    if (canStart?.call() == false) return;
    if (!activated) {
      throw StateError('Could not activate the iOS audio session');
    }
    await super.resume();
  }
}
