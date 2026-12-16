import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../shared/audio/mixing_audio_player.dart';
import '../catalogs/timer_audio_asset_catalog.dart';

abstract interface class TimerAudioService {
  Future<void> startOrResumeBgm({bool Function()? canStart});

  Future<void> pauseBgm();

  Future<void> stopBgm();

  Future<void> playMarkerSfx();

  Future<void> playCourseLoading();

  Future<void> stopCourseLoading();

  Future<void> playReadyStartBeep();

  Future<void> stopReadyStartBeep();

  Future<void> playFinishDriveShortSfx();

  Future<void> playFinishDriveLongSfx();

  Future<void> stopFinishDriveSfx();

  Future<void> playFinishArrivalSfx();

  Future<void> startTimerEndAlarm();

  Future<void> stopTimerEndAlarm();

  Future<void> stopEffects();

  Future<void> stopAll();

  Future<void> dispose();
}

class NoopTimerAudioService implements TimerAudioService {
  const NoopTimerAudioService();

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) async {}

  @override
  Future<void> pauseBgm() async {}

  @override
  Future<void> stopBgm() async {}

  @override
  Future<void> playMarkerSfx() async {}

  @override
  Future<void> playCourseLoading() async {}

  @override
  Future<void> stopCourseLoading() async {}

  @override
  Future<void> playReadyStartBeep() async {}

  @override
  Future<void> stopReadyStartBeep() async {}

  @override
  Future<void> playFinishDriveShortSfx() async {}

  @override
  Future<void> playFinishDriveLongSfx() async {}

  @override
  Future<void> stopFinishDriveSfx() async {}

  @override
  Future<void> playFinishArrivalSfx() async {}

  @override
  Future<void> startTimerEndAlarm() async {}

  @override
  Future<void> stopTimerEndAlarm() async {}

  @override
  Future<void> stopEffects() async {}

  @override
  Future<void> stopAll() async {}

  @override
  Future<void> dispose() async {}
}

enum _BgmDesiredState { stopped, paused, playing }

class AudioplayersTimerAudioService implements TimerAudioService {
  AudioplayersTimerAudioService({this.propagateAlarmFailures = false})
    : _bgmPlayer = createMixingAudioPlayer(),
      _markerPlayer = createMixingAudioPlayer(),
      _courseLoadingPlayer = createMixingAudioPlayer(),
      _readyStartBeepPlayer = createMixingAudioPlayer(),
      _finishDrivePlayer = createMixingAudioPlayer(),
      _finishArrivalPlayer = createMixingAudioPlayer(),
      _timerEndAlarmPlayer = createMixingAudioPlayer(),
      _audioContext = AudioContextConfig(
        focus: AudioContextConfigFocus.mixWithOthers,
        respectSilence: false,
      ).build();

  final bool propagateAlarmFailures;
  final AudioPlayer _bgmPlayer;
  final AudioPlayer _markerPlayer;
  final AudioPlayer _courseLoadingPlayer;
  final AudioPlayer _readyStartBeepPlayer;
  final AudioPlayer _finishDrivePlayer;
  final AudioPlayer _finishArrivalPlayer;
  final AudioPlayer _timerEndAlarmPlayer;
  final AudioContext _audioContext;

  bool _bgmSourceLoaded = false;
  bool _bgmPlaying = false;
  _BgmDesiredState _bgmDesiredState = _BgmDesiredState.stopped;
  int _bgmRequestId = 0;
  bool _disposed = false;
  Future<void> _bgmOperation = Future.value();
  Future<void> _alarmOperation = Future.value();
  Future<void> _effectsOperation = Future.value();
  bool _alarmRequested = false;
  bool _alarmPlaying = false;
  bool _disposing = false;

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) {
    if (_disposed || _disposing) {
      return _bgmOperation;
    }
    _bgmDesiredState = _BgmDesiredState.playing;
    final requestId = ++_bgmRequestId;
    bool current() =>
        !_disposed &&
        !_disposing &&
        _bgmDesiredState == _BgmDesiredState.playing &&
        requestId == _bgmRequestId &&
        (canStart?.call() ?? true);

    final operation = _bgmOperation.then((_) async {
      if (_bgmPlaying || !current()) return;
      try {
        if (!_bgmSourceLoaded) {
          await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
          if (!current()) return;
          await _bgmPlayer.setPlayerMode(PlayerMode.mediaPlayer);
          await _bgmPlayer.setVolume(TimerAudioAssetCatalog.bgmVolume);
          await _bgmPlayer.setAudioContext(_audioContext);
          if (!current()) return;
          await _bgmPlayer.setSource(
            AssetSource(_assetSourcePath(TimerAudioAssetCatalog.bgmPath)),
          );
          _bgmSourceLoaded = true;
        }
        if (!current()) return;
        final player = _bgmPlayer;
        if (player is IosMixingAudioPlayer) {
          await player.resume(canStart: current);
        } else {
          await player.resume();
        }
        _bgmPlaying = player.state == PlayerState.playing;
      } catch (error, stackTrace) {
        _bgmPlaying = false;
        debugPrint('Timer BGM playback failed: $error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }
    });
    _bgmOperation = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<void> pauseBgm() {
    if (_disposed) {
      return _bgmOperation;
    }
    _bgmDesiredState = _BgmDesiredState.paused;
    ++_bgmRequestId;
    _bgmOperation = _bgmOperation.then((_) async {
      if (_disposed || !_bgmPlaying) {
        return;
      }
      try {
        await _bgmPlayer.pause();
        _bgmPlaying = false;
      } catch (error, stackTrace) {
        debugPrint('Timer BGM pause failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    return _bgmOperation;
  }

  @override
  Future<void> stopBgm() {
    if (_disposed) {
      return _bgmOperation;
    }
    _bgmDesiredState = _BgmDesiredState.stopped;
    ++_bgmRequestId;
    _bgmOperation = _bgmOperation.then((_) async {
      if (_disposed || (!_bgmPlaying && !_bgmSourceLoaded)) {
        return;
      }
      try {
        await _bgmPlayer.stop();
        _bgmPlaying = false;
        _bgmSourceLoaded = false;
      } catch (error, stackTrace) {
        debugPrint('Timer BGM stop failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    return _bgmOperation;
  }

  @override
  Future<void> playMarkerSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _markerPlayer.stop();
      await _markerPlayer.setReleaseMode(ReleaseMode.stop);
      await _markerPlayer.play(
        AssetSource(_assetSourcePath(TimerAudioAssetCatalog.markerSfxPath)),
        volume: TimerAudioAssetCatalog.markerSfxVolume,
        ctx: _audioContext,
        mode: PlayerMode.lowLatency,
      );
    } catch (error, stackTrace) {
      debugPrint('Timer marker SFX playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> playCourseLoading() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _courseLoadingPlayer.stop();
      await _courseLoadingPlayer.setReleaseMode(ReleaseMode.stop);
      await _courseLoadingPlayer.play(
        AssetSource(_assetSourcePath(TimerAudioAssetCatalog.courseLoadingPath)),
        volume: TimerAudioAssetCatalog.courseLoadingVolume,
        ctx: _audioContext,
        mode: PlayerMode.mediaPlayer,
      );
    } catch (error, stackTrace) {
      debugPrint('Timer course loading playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> stopCourseLoading() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _courseLoadingPlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer course loading stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> playReadyStartBeep() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _readyStartBeepPlayer.stop();
      await _readyStartBeepPlayer.setReleaseMode(ReleaseMode.stop);
      await _readyStartBeepPlayer.play(
        AssetSource(
          _assetSourcePath(TimerAudioAssetCatalog.readyStartBeepPath),
        ),
        volume: TimerAudioAssetCatalog.readyStartBeepVolume,
        ctx: _audioContext,
        mode: PlayerMode.lowLatency,
      );
    } catch (error, stackTrace) {
      debugPrint('Timer ready/start beep playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> stopReadyStartBeep() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _readyStartBeepPlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer ready/start beep stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> playFinishDriveShortSfx() {
    return _playFinishDriveSfx(
      TimerAudioAssetCatalog.finishDriveShortAssetPath,
      'Timer finish-drive short SFX playback failed',
    );
  }

  @override
  Future<void> playFinishDriveLongSfx() {
    return _playFinishDriveSfx(
      TimerAudioAssetCatalog.finishDriveLongAssetPath,
      'Timer finish-drive long SFX playback failed',
    );
  }

  @override
  Future<void> stopFinishDriveSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _finishDrivePlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer finish-drive SFX stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> playFinishArrivalSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }
    try {
      await _finishArrivalPlayer.stop();
      await _finishArrivalPlayer.setReleaseMode(ReleaseMode.stop);
      await _finishArrivalPlayer.play(
        AssetSource(
          _assetSourcePath(TimerAudioAssetCatalog.finishArrivalAssetPath),
        ),
        volume: TimerAudioAssetCatalog.finishArrivalVolume,
        ctx: _audioContext,
        mode: PlayerMode.lowLatency,
      );
    } catch (error, stackTrace) {
      debugPrint('Timer finish-arrival SFX playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> startTimerEndAlarm() {
    if (_disposed || _disposing || _alarmRequested) {
      return _alarmOperation;
    }
    _alarmRequested = true;
    final operation = _alarmOperation.then((_) async {
      if (!_alarmRequested || _disposed || _disposing || _alarmPlaying) return;
      try {
        await stopBgm();
        if (!_alarmRequested || _disposing) return;
        await _timerEndAlarmPlayer.setReleaseMode(ReleaseMode.loop);
        if (!_alarmRequested || _disposing) return;
        await _timerEndAlarmPlayer.play(
          AssetSource(
            _assetSourcePath(TimerAudioAssetCatalog.timerEndAlarmPath),
          ),
          volume: TimerAudioAssetCatalog.timerEndAlarmVolume,
          ctx: _audioContext,
          mode: PlayerMode.mediaPlayer,
        );
        _alarmPlaying = true;
      } catch (error, stackTrace) {
        if (propagateAlarmFailures) {
          _alarmRequested = false;
          rethrow;
        }
        debugPrint('Timer end alarm playback failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    _alarmOperation = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<void> stopTimerEndAlarm() {
    _alarmRequested = false;
    final operation = _alarmOperation.then((_) async {
      if (_disposed) return;
      try {
        await _timerEndAlarmPlayer.stop();
        _alarmPlaying = false;
      } catch (error, stackTrace) {
        if (propagateAlarmFailures) {
          _alarmPlaying = false;
          rethrow;
        }
        debugPrint('Timer end alarm stop failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    _alarmOperation = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _enqueueEffect(Future<void> Function() command) {
    final operation = _effectsOperation.then((_) => command());
    _effectsOperation = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<void> stopEffects() => Future.wait([
    stopCourseLoading(),
    stopReadyStartBeep(),
    stopFinishDriveSfx(),
    _enqueueEffect(() async {
      if (_disposed) return;
      await Future.wait([_stopMarkerSfx(), _stopFinishArrivalSfx()]);
    }),
  ]);

  @override
  Future<void> stopAll() async {
    await Future.wait([stopBgm(), stopTimerEndAlarm(), stopEffects()]);
  }

  @override
  Future<void> dispose() async {
    if (_disposed || _disposing) {
      return;
    }
    _disposing = true;
    _bgmDesiredState = _BgmDesiredState.stopped;
    ++_bgmRequestId;
    try {
      await stopAll();
    } catch (error) {
      debugPrint('Timer audio stop during disposal failed: $error');
    }
    await Future.wait([
      _disposePlayer(_bgmPlayer, 'Timer BGM player dispose failed'),
      _disposePlayer(
        _timerEndAlarmPlayer,
        'Timer end alarm player dispose failed',
      ),
      _disposePlayer(_markerPlayer, 'Timer marker player dispose failed'),
      _disposePlayer(
        _courseLoadingPlayer,
        'Timer course loading player dispose failed',
      ),
      _disposePlayer(
        _readyStartBeepPlayer,
        'Timer ready/start beep player dispose failed',
      ),
      _disposePlayer(
        _finishDrivePlayer,
        'Timer finish-drive player dispose failed',
      ),
      _disposePlayer(
        _finishArrivalPlayer,
        'Timer finish-arrival player dispose failed',
      ),
    ]);
    _disposed = true;
  }

  Future<void> _playFinishDriveSfx(String assetPath, String message) =>
      _enqueueEffect(() async {
        if (_disposed) {
          return;
        }
        try {
          await _finishDrivePlayer.stop();
          await _finishDrivePlayer.setReleaseMode(ReleaseMode.stop);
          await _finishDrivePlayer.play(
            AssetSource(_assetSourcePath(assetPath)),
            volume: TimerAudioAssetCatalog.finishDriveVolume,
            ctx: _audioContext,
            mode: PlayerMode.lowLatency,
          );
        } catch (error, stackTrace) {
          debugPrint('$message: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      });

  Future<void> _stopMarkerSfx() async {
    if (_disposed) {
      return;
    }
    try {
      await _markerPlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer marker SFX stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _stopFinishArrivalSfx() async {
    if (_disposed) {
      return;
    }
    try {
      await _finishArrivalPlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer finish-arrival SFX stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _disposePlayer(AudioPlayer player, String message) async {
    try {
      await player.dispose();
    } catch (error, stackTrace) {
      debugPrint('$message: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

String _assetSourcePath(String assetPath) {
  const assetPrefix = 'assets/';
  return assetPath.startsWith(assetPrefix)
      ? assetPath.substring(assetPrefix.length)
      : assetPath;
}
