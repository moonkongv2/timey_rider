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
    required this.pauseBgm,
    required this.stopBgm,
    required this.readConditions,
    required this.canDeactivateAudioSessionSafely,
    this.serializeCompensation,
    this.prepareQuietPlaybackCheck,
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
  final Future<bool> Function()? prepareQuietPlaybackCheck;
  final void Function(bool)? onExternalAudioYieldChanged;
  final Future<void> Function() startOrResumeBgm;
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

  void markStopped() {
    if (_disposed) return;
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
    if (_currentTarget == TimerBgmTarget.playing &&
        !_isBgmInterrupted &&
        !_needsSessionReactivation &&
        !_pendingLifecycleResumeCheck &&
        !_pendingExplicitUserResume) {
      _pendingExplicitUserResume = false;
      return;
    }

    if (!monitor.isSupported) {
      _isBgmInterrupted = false;
      _needsSessionReactivation = false;
      _pendingLifecycleResumeCheck = false;
      _pendingExplicitUserResume = false;
      _lastSnapshot = _buildSnapshot(conditions);
      _transitionTo(TimerBgmTarget.playing);
      return;
    }

    if (_attemptedResumeGeneration == _bgmSyncGeneration) return;

    if (_isBgmInterrupted &&
        !_pendingLifecycleResumeCheck &&
        !_pendingExplicitUserResume) {
      _transitionTo(TimerBgmTarget.paused);
      return;
    }

    if (monitor.requiresQuietPlaybackCheck &&
        _currentTarget == TimerBgmTarget.playing) {
      _transitionTo(TimerBgmTarget.paused);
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
    if (monitor.requiresQuietPlaybackCheck) {
      final appAudioStopped = await prepareQuietPlaybackCheck?.call() ?? false;
      if (!_canContinueVerification(generation)) return;
      state = appAudioStopped
          ? await monitor.queryStateWithAppAudioStopped()
          : await monitor.queryState();
      if (!_canContinueVerification(generation)) return;
      if (!state.isOtherAudioKnown && !state.isCallActive) {
        // An unfinished local clip can make the first sample ambiguous.
        final quietOnRetry = await prepareQuietPlaybackCheck?.call() ?? false;
        if (!_canContinueVerification(generation)) return;
        state = quietOnRetry
            ? await monitor.queryStateWithAppAudioStopped()
            : await monitor.queryState();
      }
      if (!_canContinueVerification(generation)) return;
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

      final latestConditions = readConditions();
      final isStillValid =
          !_disposed &&
          generation == _bgmSyncGeneration &&
          _canResumeWithConditions(latestConditions);
      if (!isStillValid) {
        _scheduleCompensationDeactivation(activationId);
        return;
      }

      _pendingLifecycleResumeCheck = false;
      _isBgmInterrupted = false;
      _needsSessionReactivation = false;
      _bgmAutoResumeSuppressed = false;
      _lastSnapshot = _buildSnapshot(latestConditions);
      _transitionTo(TimerBgmTarget.playing);
      return;
    }

    final latestConditions = readConditions();
    if (_disposed ||
        generation != _bgmSyncGeneration ||
        !_canResumeWithConditions(latestConditions)) {
      return;
    }
    _pendingLifecycleResumeCheck = false;
    _bgmAutoResumeSuppressed = false;
    _lastSnapshot = _buildSnapshot(latestConditions);
    _transitionTo(TimerBgmTarget.playing);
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
    if (_disposed) return false;
    if (activationId != _latestActivationId) return false;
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
    if (target == _currentTarget) {
      return;
    }
    _currentTarget = target;
    final Future<void> command = switch (target) {
      TimerBgmTarget.playing => startOrResumeBgm(),
      TimerBgmTarget.paused => pauseBgm(),
      TimerBgmTarget.stopped => stopBgm(),
    };
    _lastBgmCommand = command.catchError((Object _) {});
    unawaited(_lastBgmCommand);
  }
}
