import 'presentation_lease.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../app_mode.dart';
import '../../controllers/activity_timer_controller.dart';
import '../../features/mealtime/controllers/meal_timer_controller.dart';
import '../../features/mealtime/models/active_meal_timer_session.dart';
import '../../features/mealtime/services/active_meal_timer_session_store.dart';
import '../../features/mealtime/services/local_meal_progress_service.dart';
import '../../models/active_activity_timer_session.dart';
import '../../services/timer_audio_service.dart';
import '../profile/unified_avatar_image_service.dart';
import '../storage/local_state_database.dart';
import '../storage/sqlite_daily_services.dart';
import '../storage/storage_models.dart';

/// One root owner, one durable slot, one mode-specific calculation controller.
/// Screens borrow a generation-checked handle. No screen owns session lifetime.
class ActiveSessionCoordinator extends ChangeNotifier {
  ActiveSessionCoordinator(
    this.database, {
    this.avatars,
    DateTime Function()? now,
    TimerAudioService? audio,
  }) : now = now ?? DateTime.now {
    _audio = audio;
  }
  final presentation = PresentationLeaseOwner();
  final LocalStateDatabase database;
  final UnifiedAvatarImageService? avatars;
  final DateTime Function() now;
  TimerAudioService? _audio;
  TimerAudioService get _alarmAudio =>
      _audio ??= AudioplayersTimerAudioService(propagateAlarmFailures: true);
  Future<void> _commands = Future.value();
  SessionSnapshot _snapshot = const SessionSnapshot(0, null);
  UnifiedSessionHandle? _handle;
  Timer? _deadline;
  bool _disposed = false;
  bool _closingRequested = false;
  bool _foreground = true;
  // Null means the platform state is unknown after a failed audio command.
  bool? _alarmPlaying = false;
  bool _reloading = false;
  bool _reloadFailed = false;
  bool _arrivalQueued = false;
  Future<void> _audioCommands = Future.value();
  Object? error;
  List<StoredOutcome> outcomes = [];
  UnifiedSessionHandle? get handle => _handle;
  SessionEnvelope? get active => _snapshot.active;
  int get revision => _snapshot.revision;
  bool get isTimerVisible => _handle?._visible ?? false;
  bool get needsUnscopedRecovery => _reloadFailed && error is! StorageConflict;
  bool get pending => active?.pendingResult != null;
  Future<void> get pendingCommands => _commands;

  Future<T> command<T>(
    Future<T> Function() operation, {
    bool refreshClock = false,
  }) {
    if (_closingRequested) {
      return Future.error(StateError('Session owner closing'));
    }
    final next = _commands.then((_) async {
      if (_disposed) throw StateError('Session owner disposed');
      try {
        final result = await operation();
        error = null;
        await _reload();
        if (refreshClock) refreshFromClock();
        return result;
      } catch (failure) {
        error = failure;
        try {
          await _reload(restore: true);
        } catch (reloadFailure) {
          _reloadFailed = true;
          debugPrint('Unable to reload session after failure: $reloadFailure');
          if (!_disposed) notifyListeners();
        }
        rethrow;
      }
    });
    _commands = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<void> initialize() => command(() async {
    await _recoverConfirmed();
  });

  Future<void> _recoverConfirmed({SessionKey? expectedKey}) async {
    final session = (await database.loadSession()).active;
    if (session?.pendingResult?['confirmed'] != true ||
        (expectedKey != null && session?.key != expectedKey)) {
      return;
    }
    if (session!.key.mode == AppMode.mealtime) {
      final meal = decodeMealSession(session, avatarImages: avatars);
      await LocalMealProgressService(database, avatars).recordMealResult(
        meal.pendingCompletion!,
        vehicleId: meal.config.vehicleId,
      );
    } else {
      final pending = await SqliteActiveActivityTimerSessionStore(
        database,
        avatarImages: avatars,
      ).loadPendingResult();
      await SqliteDailyServices(
        database,
        avatarImages: avatars,
      ).progress.recordActivityResult(
        pending!.result,
        vehicleId: pending.session.config.vehicleId,
      );
    }
  }

  Future<void> retryRecovery({SessionKey? expectedKey}) =>
      command(() => _recoverConfirmed(expectedKey: expectedKey));

  Future<void> _reload({bool restore = false}) async {
    _reloading = true;
    try {
      final snapshot = await database.loadSession();
      final unreadOutcomes = [
        ...await database.mealtime.unacknowledgedOutcomes(),
        ...await database.daily.unacknowledgedOutcomes(),
      ];
      final session = snapshot.active;
      final replaceHandle = _handle?.key != session?.key;
      if (replaceHandle) {
        final next = session == null
            ? null
            : UnifiedSessionHandle._(this, session);
        _handle?._retire();
        _handle = next;
      }
      _snapshot = snapshot;
      outcomes = unreadOutcomes;
      _reloadFailed = false;
      if (!replaceHandle && restore && session != null && !pending) {
        _handle?._restore(session);
      }
    } finally {
      _reloading = false;
    }
    _schedule();
    _syncAlarm();
    if (error == null) _changed();
    if (!_disposed) notifyListeners();
  }

  /// Optional replacement identity must come from the conflict dialog's snapshot.
  /// A competing start or a confirmed result invalidates it atomically.
  Future<UnifiedSessionHandle> prepare(
    AppMode mode,
    JsonMap config, {
    SessionKey? replacing,
    int? expectedRevision,
  }) => command(() async {
    if (mode == AppMode.daily && config['activityId'] == 'meal') {
      throw ArgumentError('Meal belongs to Mealtime');
    }
    await (mode == AppMode.daily ? database.daily : database.mealtime).load();
    final current = await database.loadSession();
    final time = now();
    final session = SessionEnvelope(
      key: SessionKey(mode, newUnifiedId()),
      phase: SessionPhase.paused,
      config: avatars?.encodeProfilePaths(config) ?? config,
      startedAt: time,
      pausedAt: time,
      motivationState: const {'preparing': true},
    );
    if (replacing != null) {
      await database.replaceActiveSession(
        replacing,
        session,
        expectedRevision: expectedRevision ?? -1,
      );
    } else {
      await database.startSession(session, expectedRevision: current.revision);
    }
    await _reload();
    return _handle!;
  });

  Future<void> begin(UnifiedSessionHandle handle, int generation) =>
      command(() async {
        _check(handle, generation);
        final time = now();
        final current = await database.loadSession();
        await database.beginPreparedSession(
          handle.key,
          expectedRevision: current.revision,
          startedAt: time,
        );
        handle.daily?.start(startedAt: time);
        handle.meal?.start(startedAt: time);
      });

  /// A timer may leave only after its own view's session or result is durable.
  /// Queue behind completion writes; never replace pending intent with a timer
  /// snapshot or acknowledge a result merely because its screen was closed.
  Future<bool> isPresentationDurableForExit(
    UnifiedSessionHandle handle,
    int generation, {
    bool requireResult = false,
  }) => command(() async {
    if (!handle.isCurrentView(generation)) return false;
    final session = (await database.loadSession()).active;
    if (session?.key == handle.key && _handle == handle) {
      return !requireResult || session!.pendingResult != null;
    }
    final store = handle.key.mode == AppMode.daily
        ? database.daily
        : database.mealtime;
    return (await store.outcome(handle.key.sessionId))?.status ==
        OutcomeStatus.completed;
  });

  void _check(UnifiedSessionHandle handle, int generation) {
    if (_handle != handle ||
        generation != handle._generation ||
        !handle._visible) {
      throw const StorageConflict('Stale timer presentation');
    }
  }

  Future<T> fromCurrentView<T>(
    UnifiedSessionHandle handle,
    int generation,
    Future<T> Function() operation,
  ) async {
    _check(handle, generation);
    return operation();
  }

  Future<T> fromView<T>(
    UnifiedSessionHandle handle,
    int generation,
    Future<T> Function() operation,
  ) => command(() async {
    _check(handle, generation);
    return operation();
  });

  /// Home cards pin the shown key and may use the latest revision of that key.
  Future<void> cancel(SessionKey key, {int? expectedRevision}) =>
      command(() async {
        var revision = expectedRevision;
        if (revision == null) {
          final current = await database.loadSession();
          if (current.active?.key != key) {
            throw const StorageConflict('Stale or foreign active session');
          }
          revision = current.revision;
        }
        await database.cancelSession(key, expectedRevision: revision);
      });

  Future<void> acknowledge(StoredOutcome outcome) => command(
    () =>
        (outcome.key.mode == AppMode.daily ? database.daily : database.mealtime)
            .acknowledge(outcome.key.sessionId, now()),
  );

  Future<void> acknowledgeAlarm({SessionKey? expectedKey}) {
    final key = expectedKey ?? active?.key;
    return command(() async {
      final current = await database.loadSession();
      final session = current.active;
      if (session == null ||
          session.key != key ||
          session.phase != SessionPhase.arrived ||
          session.alarmAcknowledged) {
        return;
      }
      final json = session.toJson()..['alarmAcknowledged'] = true;
      await database.updateSession(
        SessionEnvelope.fromJson(json),
        expectedRevision: current.revision,
      );
    });
  }

  void setForeground(bool value) {
    final changed = _foreground != value;
    _foreground = value;
    _handle?._setTicker();
    _syncAlarm();
    if (value) refreshFromClock();
    if (changed && !_disposed) notifyListeners();
  }

  void refreshFromClock() {
    _handle?.daily?.refreshFromClock();
    _handle?.meal?.refreshFromClock();
    _schedule();
  }

  void presentationChanged() {
    if (!_disposed) notifyListeners();
  }

  void _changed() {
    if (_disposed ||
        _closingRequested ||
        _reloading ||
        pending ||
        active == null) {
      return;
    }
    final arrived =
        _handle?.daily?.hasArrived ?? _handle?.meal?.hasArrived ?? false;
    if (arrived && !_arrivalQueued && active!.phase == SessionPhase.running) {
      _arrivalQueued = true;
      final key = _handle?.key;
      // Only the arrival transition writes. Frame ticks never write SQLite.
      unawaited(
        command(() async {
          final current = await database.loadSession();
          if (current.active?.key != key ||
              current.active?.phase != SessionPhase.running) {
            return;
          }
          final json = current.active!.toJson()
            ..['phase'] = SessionPhase.arrived.name;
          await database.updateSession(
            SessionEnvelope.fromJson(json),
            expectedRevision: current.revision,
          );
        }).catchError((Object _) {}).whenComplete(() {
          _arrivalQueued = false;
        }),
      );
    }
    _schedule();
  }

  void _schedule() {
    _deadline?.cancel();
    final h = _handle;
    if (h == null || pending || h.preparing) return;
    final paused = h.daily?.isPaused ?? h.meal!.isPaused;
    final remaining = h.daily?.remaining ?? h.meal!.remaining;
    if (!paused && remaining > Duration.zero) {
      _deadline = Timer(remaining, refreshFromClock);
    }
  }

  Future<void> presentationAudio(
    PresentationLease lease,
    Future<void> Function(TimerAudioService) operation, {
    bool requiresForeground = false,
    bool propagateFailure = false,
  }) {
    final next = _audioCommands.then<void>((_) async {
      if (lease.isCurrent &&
          !_disposed &&
          (!requiresForeground || _foreground)) {
        await operation(_alarmAudio);
      }
    });
    _audioCommands = next.catchError(_reportAudioFailure);
    return propagateFailure ? next : _audioCommands;
  }

  Future<void> stopPresentationAudio(PresentationLease lease) =>
      presentationAudio(lease, (audio) async {
        _alarmPlaying = null;
        await audio.stopAll();
        _alarmPlaying = false;
        await _applyAlarm();
      });
  Future<void> releasePresentation(PresentationLease lease) async {
    await stopPresentationAudio(lease);
    await lease.release();
  }

  void _syncAlarm() {
    _audioCommands = _audioCommands
        .then<void>((_) async {
          if (!_disposed) await _applyAlarm();
        })
        .catchError(_reportAudioFailure);
  }

  SessionKey? get unacknowledgedAlarmKey {
    final session = active;
    if (!_foreground ||
        session == null ||
        session.phase != SessionPhase.arrived ||
        session.pendingResult != null ||
        session.alarmAcknowledged) {
      return null;
    }
    final config = session.effectiveConfig;
    return config['endAlarmEnabled'] == true && config['rideMuted'] != true
        ? session.key
        : null;
  }

  Future<void> _applyAlarm() async {
    final shouldPlay = unacknowledgedAlarmKey != null;
    if (_alarmPlaying == shouldPlay) return;
    _alarmPlaying = null;
    if (shouldPlay) {
      await _alarmAudio.startTimerEndAlarm();
    } else {
      await _audio?.stopTimerEndAlarm();
    }
    _alarmPlaying = shouldPlay;
  }

  void _reportAudioFailure(Object failure) {
    debugPrint('Unable to update session audio: $failure');
  }

  Future<void>? _closing;
  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _closingRequested = true;
    _deadline?.cancel();
    _handle?.daily?.setPresentationActive(false);
    _handle?.meal?.setPresentationActive(false);
    await _commands;
    dispose();
    await _audioCommands;
    await _audio?.stopTimerEndAlarm().catchError(_reportAudioFailure);
    await _audio?.dispose().catchError(_reportAudioFailure);
    await presentation.pendingCommands;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _deadline?.cancel();
    _handle?._dispose();
    _handle = null;
    super.dispose();
  }
}

class UnifiedSessionHandle {
  UnifiedSessionHandle._(this.owner, SessionEnvelope session)
    : key = session.key {
    if (key.mode == AppMode.daily) {
      daily = session.motivationState['preparing'] == true
          ? ActivityTimerController(
              config: dailySnapshot(session).config,
              now: owner.now,
            )
          : ActivityTimerController.fromSession(
              session: dailySnapshot(session),
              now: owner.now,
            );
      daily!.addListener(owner._changed);
    } else {
      final mealSession = decodeMealSession(
        session,
        avatarImages: owner.avatars,
      );
      meal = session.motivationState['preparing'] == true
          ? MealTimerController(config: mealSession.config, now: owner.now)
          : MealTimerController.fromSession(
              session: mealSession,
              now: owner.now,
            );
      meal!.addListener(owner._changed);
    }
    _setTicker();
  }
  final ActiveSessionCoordinator owner;
  final SessionKey key;
  ActivityTimerController? daily;
  MealTimerController? meal;
  int _generation = 0;
  bool _visible = false;
  bool _retired = false;
  bool _released = false;
  bool get preparing => owner.active?.motivationState['preparing'] == true;
  bool isCurrentView(int generation) =>
      _visible && !_released && generation == _generation;
  bool canStartBgm(int generation, PresentationLease lease) {
    final session = owner.active;
    return isCurrentView(generation) &&
        !_retired &&
        lease.isCurrent &&
        !owner._disposed &&
        owner._foreground &&
        session != null &&
        session.key == key &&
        session.phase == SessionPhase.running &&
        session.effectiveConfig['bgmEnabled'] == true;
  }

  Future<void> setRideMuted(int generation, bool muted) =>
      owner.command(() async {
        if (isCurrentView(generation)) {
          await owner.database.setRideMuted(key, muted);
        }
      });

  Future<void> setBgmYielded(int generation, bool yielded) {
    if (!isCurrentView(generation)) return Future.value();
    return owner.command(() => owner.database.setBgmYielded(key, yielded));
  }

  int attach() {
    _visible = true;
    ++_generation;
    _setTicker();
    return _generation;
  }

  void detach(int generation) {
    if (_generation != generation) return;
    _visible = false;
    _setTicker();
    if (_retired) _dispose();
    scheduleMicrotask(() {
      owner.presentationChanged();
    });
  }

  void _setTicker() {
    daily?.setPresentationActive(
      _visible && !_retired && owner._foreground && !owner.pending,
    );
    meal?.setPresentationActive(
      _visible && !_retired && owner._foreground && !owner.pending,
    );
  }

  ActiveActivityTimerSession dailySnapshot([SessionEnvelope? value]) {
    final s = value ?? owner.active!;
    return ActiveActivityTimerSession.fromJson({
      'sessionId': key.sessionId,
      'startedAt': s.startedAt.toIso8601String(),
      'config': {
        ...(owner.avatars?.resolveProfilePaths(s.effectiveConfig) ??
            s.effectiveConfig),
      },
      'state': s.phase == SessionPhase.paused
          ? 'paused'
          : s.phase == SessionPhase.running
          ? 'running'
          : 'arrived',
      'pausedAt': s.pausedAt?.toIso8601String(),
      'totalPausedDurationMs': s.totalPausedDurationMs,
      ...s.motivationState,
    });
  }

  ActiveMealTimerSession mealSnapshot() =>
      decodeMealSession(owner.active!, avatarImages: owner.avatars);
  void _restore(SessionEnvelope session) {
    if (preparing) return;
    daily?.restoreSession(dailySnapshot(session));
    meal?.restoreSession(
      decodeMealSession(session, avatarImages: owner.avatars),
    );
    _setTicker();
  }

  void _retire() {
    _retired = true;
    daily?.removeListener(owner._changed);
    meal?.removeListener(owner._changed);
    _setTicker();
    if (!_visible) _dispose();
  }

  void _dispose() {
    if (_released) return;
    _released = true;
    daily?.removeListener(owner._changed);
    meal?.removeListener(owner._changed);
    // A completed screen may remain until the route transition finishes. Its
    // borrowed listener is detached by the screen, never by ChangeNotifier.dispose.
    daily?.dispose();
    meal?.dispose();
  }
}
