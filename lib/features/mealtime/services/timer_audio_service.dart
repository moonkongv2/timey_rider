import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../catalogs/timer_audio_asset_catalog.dart';
import '../../../shared/audio/mixing_audio_player.dart';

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

class NoOpTimerAudioService implements TimerAudioService {
  const NoOpTimerAudioService();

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
  AudioplayersTimerAudioService({
    this._bgmAssetPath = TimerAudioAssetCatalog.bgmAssetPath,
    this._markerAssetPath = TimerAudioAssetCatalog.markerAssetPath,
    this._courseLoadingAssetPath =
        TimerAudioAssetCatalog.courseLoadingAssetPath,
    this._readyStartBeepAssetPath =
        TimerAudioAssetCatalog.readyStartBeepAssetPath,
    this._finishDriveShortAssetPath =
        TimerAudioAssetCatalog.finishDriveShortAssetPath,
    this._finishDriveLongAssetPath =
        TimerAudioAssetCatalog.finishDriveLongAssetPath,
    this._finishArrivalAssetPath =
        TimerAudioAssetCatalog.finishArrivalAssetPath,
    this._timerEndAlarmAssetPath =
        TimerAudioAssetCatalog.timerEndAlarmAssetPath,
    this._timerEndAlarmVolume = TimerAudioAssetCatalog.timerEndAlarmVolume,
    this._bgmVolume = TimerAudioAssetCatalog.bgmVolume,
    this._markerVolume = TimerAudioAssetCatalog.markerVolume,
    this._courseLoadingVolume = TimerAudioAssetCatalog.courseLoadingVolume,
    this._readyStartBeepVolume = TimerAudioAssetCatalog.readyStartBeepVolume,
    this._finishDriveVolume = TimerAudioAssetCatalog.finishDriveVolume,
    this._finishArrivalVolume = TimerAudioAssetCatalog.finishArrivalVolume,
  }) : _bgmPlayer = createMixingAudioPlayer(),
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

  final String _timerEndAlarmAssetPath;
  final double _timerEndAlarmVolume;
  final AudioPlayer _timerEndAlarmPlayer;
  final String _bgmAssetPath;
  final String _markerAssetPath;
  final String _courseLoadingAssetPath;
  final String _readyStartBeepAssetPath;
  final String _finishDriveShortAssetPath;
  final String _finishDriveLongAssetPath;
  final String _finishArrivalAssetPath;
  final double _bgmVolume;
  final double _markerVolume;
  final double _courseLoadingVolume;
  final double _readyStartBeepVolume;
  final double _finishDriveVolume;
  final double _finishArrivalVolume;
  final AudioPlayer _bgmPlayer;
  final AudioPlayer _markerPlayer;
  final AudioPlayer _courseLoadingPlayer;
  final AudioPlayer _readyStartBeepPlayer;
  final AudioPlayer _finishDrivePlayer;
  final AudioPlayer _finishArrivalPlayer;
  final AudioContext _audioContext;

  Future<void>? _bgmTransition;
  var _bgmPrepared = false;
  var _bgmPlaying = false;
  var _bgmDesiredState = _BgmDesiredState.stopped;
  var _bgmRequestId = 0;
  var _disposed = false;
  var _disposing = false;
  var _alarmRequested = false;
  var _alarmPlaying = false;
  Future<void> _alarmOperation = Future.value();
  Future<void> _effectsOperation = Future.value();

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) {
    if (_disposed || _disposing) {
      return _bgmTransition ?? Future<void>.value();
    }
    _bgmDesiredState = _BgmDesiredState.playing;
    final requestId = ++_bgmRequestId;
    bool current() =>
        !_disposed &&
        !_disposing &&
        _bgmDesiredState == _BgmDesiredState.playing &&
        requestId == _bgmRequestId &&
        (canStart?.call() ?? true);

    return _enqueueBgmTransition(
      () async {
        if (_bgmPlaying || !current()) return;
        try {
          if (!_bgmPrepared) {
            await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
            if (!current()) return;
            await _bgmPlayer.setPlayerMode(PlayerMode.mediaPlayer);
            await _bgmPlayer.setVolume(_bgmVolume);
            await _bgmPlayer.setAudioContext(_audioContext);
            if (!current()) return;
            await _bgmPlayer.setSource(
              AssetSource(_assetSourcePath(_bgmAssetPath)),
            );
            _bgmPrepared = true;
          }
          if (!current()) return;
          final player = _bgmPlayer;
          if (player is IosMixingAudioPlayer) {
            await player.resume(canStart: current);
          } else {
            await player.resume();
          }
          _bgmPlaying = player.state == PlayerState.playing;
        } catch (_) {
          _bgmPlaying = false;
          rethrow;
        }
      },
      'Timer BGM start/resume failed',
      propagateFailure: true,
    );
  }

  @override
  Future<void> pauseBgm() {
    if (_disposed) {
      return _bgmTransition ?? Future<void>.value();
    }
    _bgmDesiredState = _BgmDesiredState.paused;
    ++_bgmRequestId;
    return _enqueueBgmTransition(() async {
      if (_disposed || !_bgmPlaying) {
        return;
      }
      await _bgmPlayer.pause();
      _bgmPlaying = false;
    }, 'Timer BGM pause failed');
  }

  @override
  Future<void> stopBgm() {
    if (_disposed) {
      return _bgmTransition ?? Future<void>.value();
    }
    _bgmDesiredState = _BgmDesiredState.stopped;
    ++_bgmRequestId;
    return _enqueueBgmTransition(() async {
      if (_disposed || (!_bgmPrepared && !_bgmPlaying)) {
        return;
      }
      await _bgmPlayer.stop();
      _bgmPrepared = false;
      _bgmPlaying = false;
    }, 'Timer BGM stop failed');
  }

  @override
  Future<void> playMarkerSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }

    try {
      await _markerPlayer.setReleaseMode(ReleaseMode.stop);
      await _markerPlayer.play(
        AssetSource(_assetSourcePath(_markerAssetPath)),
        volume: _markerVolume,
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
      await _courseLoadingPlayer.setReleaseMode(ReleaseMode.stop);
      await _courseLoadingPlayer.play(
        AssetSource(_assetSourcePath(_courseLoadingAssetPath)),
        volume: _courseLoadingVolume,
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
      await _readyStartBeepPlayer.setReleaseMode(ReleaseMode.stop);
      await _readyStartBeepPlayer.play(
        AssetSource(_assetSourcePath(_readyStartBeepAssetPath)),
        volume: _readyStartBeepVolume,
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
      _finishDriveShortAssetPath,
      'Timer finish drive short SFX playback failed',
    );
  }

  @override
  Future<void> playFinishDriveLongSfx() {
    return _playFinishDriveSfx(
      _finishDriveLongAssetPath,
      'Timer finish drive long SFX playback failed',
    );
  }

  Future<void> _playFinishDriveSfx(String assetPath, String errorMessage) =>
      _enqueueEffect(() async {
        if (_disposed) {
          return;
        }

        try {
          await _finishDrivePlayer.setReleaseMode(ReleaseMode.stop);
          await _finishDrivePlayer.play(
            AssetSource(_assetSourcePath(assetPath)),
            volume: _finishDriveVolume,
            ctx: _audioContext,
            mode: PlayerMode.lowLatency,
          );
        } catch (error, stackTrace) {
          debugPrint('$errorMessage: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      });

  @override
  Future<void> stopFinishDriveSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }

    try {
      await _finishDrivePlayer.stop();
    } catch (error, stackTrace) {
      debugPrint('Timer finish drive SFX stop failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> playFinishArrivalSfx() => _enqueueEffect(() async {
    if (_disposed) {
      return;
    }

    try {
      await _finishArrivalPlayer.setReleaseMode(ReleaseMode.stop);
      await _finishArrivalPlayer.play(
        AssetSource(_assetSourcePath(_finishArrivalAssetPath)),
        volume: _finishArrivalVolume,
        ctx: _audioContext,
        mode: PlayerMode.lowLatency,
      );
    } catch (error, stackTrace) {
      debugPrint('Timer finish arrival SFX playback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  });

  @override
  Future<void> startTimerEndAlarm() {
    if (_disposed || _disposing || _alarmRequested) {
      return _alarmOperation;
    }
    _alarmRequested = true;
    _alarmOperation = _alarmOperation.then((_) async {
      if (!_alarmRequested || _disposed || _disposing || _alarmPlaying) return;
      try {
        await stopBgm();
        if (!_alarmRequested || _disposing) return;
        await _timerEndAlarmPlayer.setReleaseMode(ReleaseMode.loop);
        if (!_alarmRequested || _disposing) return;
        await _timerEndAlarmPlayer.play(
          AssetSource(_assetSourcePath(_timerEndAlarmAssetPath)),
          volume: _timerEndAlarmVolume,
          ctx: _audioContext,
          mode: PlayerMode.mediaPlayer,
        );
        _alarmPlaying = true;
      } catch (error, stackTrace) {
        debugPrint('Timer end alarm playback failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    return _alarmOperation;
  }

  @override
  Future<void> stopTimerEndAlarm() {
    _alarmRequested = false;
    _alarmOperation = _alarmOperation.then((_) async {
      if (_disposed) return;
      try {
        await _timerEndAlarmPlayer.stop();
        _alarmPlaying = false;
      } catch (error, stackTrace) {
        debugPrint('Timer end alarm stop failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    return _alarmOperation;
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
      try {
        await _markerPlayer.stop();
      } catch (error) {
        debugPrint('Timer marker SFX stop failed: $error');
      }
      try {
        await _finishArrivalPlayer.stop();
      } catch (error) {
        debugPrint('Timer finish arrival SFX stop failed: $error');
      }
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
    await stopAll();
    _disposed = true;
    await Future.wait([
      _disposePlayer(_bgmPlayer, 'Timer BGM dispose failed'),
      _disposePlayer(_timerEndAlarmPlayer, 'Timer end alarm dispose failed'),
      _disposePlayer(_markerPlayer, 'Timer marker SFX dispose failed'),
      _disposePlayer(
        _courseLoadingPlayer,
        'Timer course loading dispose failed',
      ),
      _disposePlayer(
        _readyStartBeepPlayer,
        'Timer ready/start beep dispose failed',
      ),
      _disposePlayer(
        _finishDrivePlayer,
        'Timer finish drive SFX dispose failed',
      ),
      _disposePlayer(
        _finishArrivalPlayer,
        'Timer finish arrival SFX dispose failed',
      ),
    ]);
  }

  Future<void> _enqueueBgmTransition(
    Future<void> Function() transition,
    String errorMessage, {
    bool propagateFailure = false,
  }) {
    final nextTransition = (_bgmTransition ?? Future<void>.value()).then((
      _,
    ) async {
      try {
        await transition();
      } catch (error, stackTrace) {
        debugPrint('$errorMessage: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (propagateFailure) rethrow;
      }
    });
    _bgmTransition = nextTransition.catchError((Object _) {});
    return nextTransition;
  }

  Future<void> _disposePlayer(AudioPlayer player, String errorMessage) async {
    try {
      await player.dispose();
    } catch (error, stackTrace) {
      debugPrint('$errorMessage: $error');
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
