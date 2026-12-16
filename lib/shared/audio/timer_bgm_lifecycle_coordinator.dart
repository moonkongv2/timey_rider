import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'audio_interruption_monitor.dart';

enum TimerBgmTarget { stopped, paused, playing }

class TimerBgmConditions {
  const TimerBgmConditions({
    required this.isDisposing,
    required this.soundEnabled,
    required this.isStartupPreviewing,
    required this.isFinishDriving,
    required this.isFinalized,
    required this.isRunning,
    required this.isPaused,
    required this.isStoppedState,
  });

  final bool isDisposing;
  final bool soundEnabled;
  final bool isStartupPreviewing;
  final bool isFinishDriving;
  final bool isFinalized;
  final bool isRunning;
  final bool isPaused;
  final bool isStoppedState;

  bool get mustStop =>
      isDisposing ||
      !soundEnabled ||
      isStartupPreviewing ||
      isFinishDriving ||
      isFinalized ||
      isStoppedState;

  bool get canPlayIfActive => !mustStop && isRunning;
}

class _BgmConditionSnapshot {
  const _BgmConditionSnapshot({
    required this.lifecycleState,
    required this.isBgmBackgrounded,
    required this.isBgmInterrupted,
    required this.interruptionEpoch,
    required this.bgmAutoResumeSuppressed,
    required this.isDisposing,
    required this.soundEnabled,
    required this.isStartupPreviewing,
    required this.isFinishDriving,
    required this.isFinalized,
    required this.isRunning,
    required this.isPaused,
    required this.isStoppedState,
  });

  final AppLifecycleState lifecycleState;
  final bool isBgmBackgrounded;
  final bool isBgmInterrupted;
  final int interruptionEpoch;
  final bool bgmAutoResumeSuppressed;
  final bool isDisposing;
  final bool soundEnabled;
  final bool isStartupPreviewing;
  final bool isFinishDriving;
  final bool isFinalized;
  final bool isRunning;
  final bool isPaused;
  final bool isStoppedState;

  @override
  bool operator ==(Object other) {
    return other is _BgmConditionSnapshot &&
        other.lifecycleState == lifecycleState &&
        other.isBgmBackgrounded == isBgmBackgrounded &&
        other.isBgmInterrupted == isBgmInterrupted &&
        other.interruptionEpoch == interruptionEpoch &&
        other.bgmAutoResumeSuppressed == bgmAutoResumeSuppressed &&
        other.isDisposing == isDisposing &&
        other.soundEnabled == soundEnabled &&
        other.isStartupPreviewing == isStartupPreviewing &&
        other.isFinishDriving == isFinishDriving &&
        other.isFinalized == isFinalized &&
        other.isRunning == isRunning &&
        other.isPaused == isPaused &&
        other.isStoppedState == isStoppedState;
  }

  @override
  int get hashCode => Object.hash(
    lifecycleState,
    isBgmBackgrounded,
    isBgmInterrupted,
    interruptionEpoch,
    bgmAutoResumeSuppressed,
    isDisposing,
    soundEnabled,
    isStartupPreviewing,
    isFinishDriving,
    isFinalized,
    isRunning,
    isPaused,
    isStoppedState,
  );
}

class TimerBgmLifecycleCoordinator {
  TimerBgmLifecycleCoordinator({
    required this.monitor,
    required AppLifecycleState? initialLifecycleState,
    required this.startOrResumeBgm,
    this.canStartBgm,
    required this.pauseBgm,
    required this.stopBgm,
    required this.readConditions,
    required this.canDeactivateAudioSessionSafely,
    this.serializeCompensation,
    this.canSampleWithAppAudioStopped,
    bool initialExternalAudioYield = false,
    this.onExternalAudioYieldChanged,
  }) : _yieldedToExternalAudio = initialExternalAudioYield,
       _lifecycleState = initialLifecycleState ?? AppLifecycleState.resumed,
       _isBgmBackgrounded =
           initialLifecycleState != null &&
           initialLifecycleState != AppLifecycleState.resumed {
    if (monitor.isSupported) {
      _interruptionSubscription = monitor.events.listen(
        _handleInterruptionEvent,
      );
    }
  }

  final AudioInterruptionMonitor monitor;
  final Future<bool> Function()? canSampleWithAppAudioStopped;
  final void Function(bool)? onExternalAudioYieldChanged;
  final Future<void> Function(bool Function() current) startOrResumeBgm;
  final bool Function()? canStartBgm;
  final Future<void> Function() pauseBgm;
  final Future<void> Function() stopBgm;
  final TimerBgmConditions Function() readConditions;
  final bool Function() canDeactivateAudioSessionSafely;
  final Future<void> Function(Future<void> Function() action)?
  serializeCompensation;

  AppLifecycleState _lifecycleState;
  bool _isBgmBackgrounded;
  bool _isBgmInterrupted = false;
  bool _bgmAutoResumeSuppressed = false;
  bool _yieldedToExternalAudio;
  Future<AudioSystemState>? _preStartAudioCheck;
  bool _needsSessionReactivation = false;
  int _interruptionEpoch = 0;
  int _bgmSyncGeneration = 0;
  int? _attemptedResumeGeneration;
  int _latestActivationId = 0;
  bool _pendingLifecycleResumeCheck = false;
  bool _pendingExplicitUserResume = false;
  Object? _pendingBgmStart;
  int _pendingMarkerSounds = 0;
  final Stopwatch _sinceMarkerPlayback = Stopwatch();
  TimerBgmTarget _currentTarget = TimerBgmTarget.stopped;
  _BgmConditionSnapshot? _lastSnapshot;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSubscription;
  Future<void> _lastBgmCommand = Future.value();
  bool _disposed = false;

  TimerBgmTarget get currentTarget => _currentTarget;
  bool get isBgmBackgrounded => _isBgmBackgrounded;
  bool get isBgmInterrupted => _isBgmInterrupted;
  bool get isAutoResumeSuppressed =>
      _bgmAutoResumeSuppressed || _yieldedToExternalAudio;

  void onAppLifecycleStateChanged(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.resumed:
        final wasBackgrounded = _isBgmBackgrounded;
        final wasNotResumed = _lifecycleState != AppLifecycleState.resumed;
        _lifecycleState = AppLifecycleState.resumed;
        _isBgmBackgrounded = false;
        if (wasBackgrounded) {
          _bgmAutoResumeSuppressed = false;
          _pendingLifecycleResumeCheck = true;
        } else if (wasNotResumed) {
          _pendingLifecycleResumeCheck = true;
        }
        break;
      case AppLifecycleState.inactive:
        _lifecycleState = AppLifecycleState.inactive;
        // Intentionally preserve _isBgmBackgrounded.
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _lifecycleState = state;
        _isBgmBackgrounded = true;
        _pendingLifecycleResumeCheck = false;
        _pendingExplicitUserResume = false;
        break;
    }
  }

  void onExplicitUserResume() {
    if (_disposed) return;
    _bgmAutoResumeSuppressed = false;
    _setExternalAudioYield(false);
    _preStartAudioCheck = null;
    _bgmSyncGeneration += 1;
    _pendingLifecycleResumeCheck = false;
    _pendingExplicitUserResume = true;
    _attemptedResumeGeneration = null;
  }

  void _setExternalAudioYield(bool yielded) {
    if (_yieldedToExternalAudio == yielded) return;
    _yieldedToExternalAudio = yielded;
    onExternalAudioYieldChanged?.call(yielded);
  }

  void checkBeforeStartupAudio() {
    if (!_disposed && monitor.requiresQuietPlaybackCheck) {
      _preStartAudioCheck = monitor.queryStateWithAppAudioStopped();
    }
  }

  void trackMarkerPlayback(Future<void> playback) {
    _pendingMarkerSounds += 1;
    void finish() {
      _pendingMarkerSounds -= 1;
      _sinceMarkerPlayback
        ..reset()
        ..start();
    }

    unawaited(playback.then((_) => finish(), onError: (Object _) => finish()));
  }

  bool get _markerMayBeAudible =>
      _pendingMarkerSounds > 0 ||
      (_sinceMarkerPlayback.isRunning &&
          // Android SoundPool has no completion event. The bundled cue is 2.52s.
          _sinceMarkerPlayback.elapsed < const Duration(seconds: 3));

  void markStopped() {
    if (_disposed) return;
    _pendingBgmStart = null;
    _currentTarget = TimerBgmTarget.stopped;
    _pendingLifecycleResumeCheck = false;
    _pendingExplicitUserResume = false;
    _bgmSyncGeneration += 1;
    _attemptedResumeGeneration = null;
  }

  void sync() {
    if (_disposed) return;
    final conditions = readConditions();
    final snapshot = _buildSnapshot(conditions);
    if (snapshot != _lastSnapshot) {
      _lastSnapshot = snapshot;
      _bgmSyncGeneration += 1;
      _attemptedResumeGeneration = null;
    }

    if (conditions.mustStop) {
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _transitionTo(TimerBgmTarget.stopped);
      return;
    }

    if (conditions.isPaused) {
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    if (!conditions.canPlayIfActive) {
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _transitionTo(TimerBgmTarget.stopped);
      return;
    }

    if (_lifecycleState == AppLifecycleState.hidden ||
        _lifecycleState == AppLifecycleState.paused ||
        _lifecycleState == AppLifecycleState.detached) {
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    if (isAutoResumeSuppressed) {
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    if (_lifecycleState == AppLifecycleState.inactive) {
      if (_isBgmInterrupted) {
        _transitionTo(TimerBgmTarget.paused);
        return;
      }
      if (!_isBgmBackgrounded && _currentTarget == TimerBgmTarget.playing) {
        return;
      }
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    // Lifecycle is resumed, timer is running, sound enabled, not suppressed.
    if (_pendingBgmStart != null) return;
    if (_currentTarget == TimerBgmTarget.playing &&
        !_isBgmInterrupted &&
        !_needsSessionReactivation &&
        !_pendingLifecycleResumeCheck &&
        !_pendingExplicitUserResume) {
      _pendingExplicitUserResume = false;
      return;
    }

    if (_attemptedResumeGeneration == _bgmSyncGeneration) return;

    if (!monitor.isSupported) {
      _isBgmInterrupted = false;
      _needsSessionReactivation = false;
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _lastSnapshot = _buildSnapshot(conditions);
      _transitionTo(TimerBgmTarget.playing);
      return;
    }

    if (_isBgmInterrupted &&
        !_pendingLifecycleResumeCheck &&
        !_pendingExplicitUserResume) {
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    _pendingExplicitUserResume = false;
    _launchAsyncVerification(
      generation: _bgmSyncGeneration,
      requireSessionReactivation:
          _isBgmInterrupted || _needsSessionReactivation,
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _bgmSyncGeneration += 1;
    _attemptedResumeGeneration = null;
    _pendingLifecycleResumeCheck = false;
    _pendingExplicitUserResume = false;
    unawaited(_interruptionSubscription?.cancel());
    _interruptionSubscription = null;
  }

  void _handleInterruptionEvent(AudioInterruptionEvent event) {
    if (_disposed) return;
    _interruptionEpoch += 1;
    switch (event.type) {
      case AudioInterruptionEventType.externalAudioBegan:
        if (!readConditions().canPlayIfActive) return;
        _setExternalAudioYield(true);
        break;
      case AudioInterruptionEventType.began:
        _isBgmInterrupted = true;
        _needsSessionReactivation = true;
        _pendingLifecycleResumeCheck = false;
        _pendingExplicitUserResume = false;
        break;
      case AudioInterruptionEventType.ended:
        _isBgmInterrupted = false;
        _needsSessionReactivation = true;
        _bgmAutoResumeSuppressed = !event.shouldResume;
        break;
    }
    sync();
  }

  void _launchAsyncVerification({
    required int generation,
    required bool requireSessionReactivation,
  }) {
    if (_attemptedResumeGeneration == generation) {
      return;
    }
    _attemptedResumeGeneration = generation;
    unawaited(
      _verifyAndResumeAsync(
        generation: generation,
        requireSessionReactivation: requireSessionReactivation,
      ),
    );
  }

  Future<void> _verifyAndResumeAsync({
    required int generation,
    required bool requireSessionReactivation,
  }) async {
    await _lastBgmCommand;
    if (!_canContinueVerification(generation)) return;

    AudioSystemState state;
    if (monitor.requiresQuietPlaybackCheck &&
        _currentTarget != TimerBgmTarget.playing) {
      final sample = await _sampleAndroidBeforePlayback(generation);
      if (sample == null || !_canContinueVerification(generation)) return;
      state = sample;
      if (!state.isOtherAudioKnown && !state.isCallActive) {
        // A local clip can finish during the first query. Sample once more
        // without interrupting cues or waiting for them to end.
        final retry = await _sampleAndroidBeforePlayback(generation);
        if (retry == null || !_canContinueVerification(generation)) return;
        state = retry;
      }
      final preStartCheck = _preStartAudioCheck;
      _preStartAudioCheck = null;
      if (!state.isOtherAudioKnown &&
          !state.isCallActive &&
          preStartCheck != null) {
        final initial = await preStartCheck;
        if (!_canContinueVerification(generation)) return;
        if (initial.isOtherAudioActive) state = initial;
      }
    } else {
      state = await monitor.queryState();
    }
    if (!_canContinueVerification(generation)) return;
    if (state.isOtherAudioActive || state.isCallActive) {
      _pendingLifecycleResumeCheck = false;
      _setExternalAudioYield(state.isOtherAudioActive);
      _bgmAutoResumeSuppressed = state.isCallActive;
      if (state.supportsSessionReactivation) {
        _needsSessionReactivation = true;
      }
      _lastSnapshot = _buildSnapshot(readConditions());
      _bgmSyncGeneration += 1;
      _attemptedResumeGeneration = null;
      _transitionTo(TimerBgmTarget.paused);
      return;
    }
    final shouldReactivate =
        requireSessionReactivation && state.supportsSessionReactivation;

    if (shouldReactivate) {
      final activationId = monitor.nextActivationId();
      _latestActivationId = activationId;
      final activated = await monitor.reactivateAudioSession(activationId);
      if (!activated) {
        if (!_disposed && generation == _bgmSyncGeneration) {
          _pendingLifecycleResumeCheck = false;
          _transitionTo(TimerBgmTarget.paused);
        }
        return;
      }

      if (!_canContinueVerification(generation)) {
        _scheduleCompensationDeactivation(activationId);
        return;
      }

      _pendingLifecycleResumeCheck = false;
      _isBgmInterrupted = false;
      _needsSessionReactivation = false;
      _bgmAutoResumeSuppressed = false;
      _lastSnapshot = _buildSnapshot(readConditions());
      _transitionTo(TimerBgmTarget.playing);
      return;
    }

    if (!_canContinueVerification(generation)) return;
    _pendingLifecycleResumeCheck = false;
    _bgmAutoResumeSuppressed = false;
    _lastSnapshot = _buildSnapshot(readConditions());
    _transitionTo(TimerBgmTarget.playing);
  }

  Future<AudioSystemState?> _sampleAndroidBeforePlayback(int generation) async {
    final canSampleQuietly =
        await canSampleWithAppAudioStopped?.call() ?? false;
    if (!_canContinueVerification(generation)) return null;
    return canSampleQuietly && !_markerMayBeAudible
        ? monitor.queryStateWithAppAudioStopped()
        : monitor.queryState();
  }

  void _scheduleCompensationDeactivation(int activationId) {
    if (!_canDeactivateNow(activationId)) {
      return;
    }

    Future<void> runDeactivation() async {
      if (!_canDeactivateNow(activationId)) {
        return;
      }
      await monitor.deactivateAudioSessionIfMatching(activationId);
    }

    final serializer = serializeCompensation;
    if (serializer != null) {
      unawaited(serializer(runDeactivation));
    } else {
      unawaited(_lastBgmCommand.then((_) => runDeactivation()));
    }
  }

  bool _canDeactivateNow(int activationId) {
    if (_disposed || _pendingBgmStart != null) return false;
    if (_pendingMarkerSounds > 0 ||
        activationId != _latestActivationId ||
        activationId < monitor.latestActivationRequest) {
      return false;
    }
    if (_currentTarget == TimerBgmTarget.playing) return false;
    return canDeactivateAudioSessionSafely();
  }

  bool _canContinueVerification(int generation) =>
      !_disposed &&
      generation == _bgmSyncGeneration &&
      _canResumeWithConditions(readConditions());

  bool _canResumeWithConditions(TimerBgmConditions conditions) {
    return _lifecycleState == AppLifecycleState.resumed &&
        !_isBgmBackgrounded &&
        !isAutoResumeSuppressed &&
        conditions.canPlayIfActive;
  }

  _BgmConditionSnapshot _buildSnapshot(TimerBgmConditions conditions) {
    return _BgmConditionSnapshot(
      lifecycleState: _lifecycleState,
      isBgmBackgrounded: _isBgmBackgrounded,
      isBgmInterrupted: _isBgmInterrupted,
      interruptionEpoch: _interruptionEpoch,
      bgmAutoResumeSuppressed: isAutoResumeSuppressed,
      isDisposing: conditions.isDisposing,
      soundEnabled: conditions.soundEnabled,
      isStartupPreviewing: conditions.isStartupPreviewing,
      isFinishDriving: conditions.isFinishDriving,
      isFinalized: conditions.isFinalized,
      isRunning: conditions.isRunning,
      isPaused: conditions.isPaused,
      isStoppedState: conditions.isStoppedState,
    );
  }

  void _transitionTo(TimerBgmTarget target) {
    if (target == TimerBgmTarget.playing) {
      if (_currentTarget == target || _pendingBgmStart != null) return;
      final request = Object();
      final generation = _bgmSyncGeneration;
      _pendingBgmStart = request;
      _attemptedResumeGeneration = generation;
      // An invalidation is permanent for this request, even if ON returns.
      var cancelled = false;
      bool current() {
        if (cancelled ||
            _pendingBgmStart != request ||
            !_canContinueVerification(generation) ||
            _isBgmInterrupted ||
            canStartBgm?.call() == false) {
          cancelled = true;
          return false;
        }
        return true;
      }

      _lastBgmCommand =
          Future<void>.sync(() {
            if (current()) return startOrResumeBgm(current);
          }).then(
            (_) {
              if (_disposed || _pendingBgmStart != request) return;
              final started = current();
              _pendingBgmStart = null;
              if (started) {
                _currentTarget = TimerBgmTarget.playing;
              } else if (generation != _bgmSyncGeneration) {
                sync();
              } else {
                _attemptedResumeGeneration = null;
              }
            },
            onError: (Object _) {
              if (_disposed || _pendingBgmStart != request) return;
              _pendingBgmStart = null;
              if (generation != _bgmSyncGeneration) sync();
            },
          );
      return;
    }

    if (target == _currentTarget && _pendingBgmStart == null) return;
    _pendingBgmStart = null;
    _currentTarget = target;
    final command = target == TimerBgmTarget.paused ? pauseBgm() : stopBgm();
    _lastBgmCommand = command.catchError((Object _) {});
  }
}
