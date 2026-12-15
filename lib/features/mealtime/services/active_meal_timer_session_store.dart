import '../../../shared/profile/unified_avatar_image_service.dart';
import '../../../app_mode.dart';
import '../../../shared/storage/local_state_database.dart';
import '../../../shared/storage/storage_models.dart';
import '../models/active_meal_timer_session.dart';
import '../models/meal_session_result.dart';
import '../models/meal_completion_status.dart';
import '../domain/meal_completion_validation.dart';

/// Mealtime identity and revisions only. The root session owner is deferred to P5.
class ActiveMealTimerSessionStore {
  ActiveMealTimerSessionStore([LocalStateDatabase? database, this.avatarImages])
    : _database = database;
  final LocalStateDatabase? _database;
  final UnifiedAvatarImageService? avatarImages;
  bool get usesCoordinatedAudio => false;
  LocalStateDatabase get database =>
      _database ?? (throw StateError('Inject the unified database'));
  SessionKey? _observedKey;
  Future<void> _queue = Future.value();
  Future<T> _serialize<T>(Future<T> Function() command) {
    final next = _queue.then((_) => command());
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<ActiveMealTimerSession?> load() => _serialize(() async {
    final active = (await database.loadSession()).active;
    _observedKey = active?.key.mode == AppMode.mealtime ? active!.key : null;
    if (_observedKey == null) return null;
    return decodeMealSession(active!, avatarImages: avatarImages);
  });

  Future<void> save(ActiveMealTimerSession session) => _serialize(() async {
    final key = SessionKey(AppMode.mealtime, session.sessionId);
    final resolved = await database.mealtime.outcome(session.sessionId);
    if (resolved != null) {
      if (resolved.status == OutcomeStatus.completed &&
          session.pendingCompletion != null) {
        return;
      }
      throw const StorageConflict('Resolved Meal session cannot be restarted');
    }
    final current = await database.loadSession();
    var encoded = encodeMealSession(session, avatarImages: avatarImages);
    if (current.active?.key == key) {
      final original = current.active!;
      final runtime = <String, Object?>{
        'rideMuted': session.config.rideMuted,
        'bgmYielded': session.config.bgmYielded,
      };
      for (final entry in encoded.config.entries) {
        if (sessionRuntimeSettingKeys.contains(entry.key)) {
          runtime[entry.key] = entry.value;
        } else if (!sameJson(original.config[entry.key], entry.value)) {
          throw const StorageConflict(
            'Meal session configuration is immutable',
          );
        }
      }
      encoded = SessionEnvelope(
        key: encoded.key,
        phase: encoded.phase,
        config: original.config,
        startedAt: encoded.startedAt,
        pausedAt: encoded.pausedAt,
        totalPausedDurationMs: encoded.totalPausedDurationMs,
        motivationState: {
          ...encoded.motivationState,
          'runtimeSettings': usesCoordinatedAudio
              ? preserveSessionAudio(original, runtime)
              : runtime,
        },
        alarmAcknowledged:
            encoded.alarmAcknowledged || original.alarmAcknowledged,
        pendingResult: encoded.pendingResult,
      );
    }
    if (current.active == null) {
      await database.startSession(encoded, expectedRevision: current.revision);
    } else {
      if (current.active!.key != key) {
        throw const StorageConflict('Another session owns the active slot');
      }
      await database.updateSession(encoded, expectedRevision: current.revision);
    }
    _observedKey = key;
  });

  Future<void> clear() => _serialize(() async {
    final current = await database.loadSession();
    final key = _observedKey;
    if (key == null || current.active == null) return;
    // Atomic completion already cleared this identity. A late cleanup must never cancel a newer session.
    if (await database.mealtime.outcome(key.sessionId) != null) return;
    if (current.active!.key != key) {
      throw const StorageConflict('Stale Meal clear');
    }
    await database.cancelSession(key, expectedRevision: current.revision);
  });
}

SessionEnvelope encodeMealSession(
  ActiveMealTimerSession session, {
  UnifiedAvatarImageService? avatarImages,
}) {
  final pending = session.pendingCompletion;
  if (pending != null) {
    validateMealCompletion(
      pending,
      sessionId: session.sessionId,
      startedAt: session.startedAt,
      config:
          avatarImages?.encodeProfilePaths(
            ActiveMealTimerSession.encodeConfig(session.config),
          ) ??
          ActiveMealTimerSession.encodeConfig(session.config),
    );
  }
  final json = session.toJson();
  return SessionEnvelope(
    key: SessionKey(AppMode.mealtime, session.sessionId),
    phase: session.pendingCompletion == null
        ? SessionPhase.values.byName(session.state.name)
        : SessionPhase.committing,
    config:
        avatarImages?.encodeProfilePaths(
          ActiveMealTimerSession.encodeConfig(session.config),
        ) ??
        ActiveMealTimerSession.encodeConfig(session.config),
    startedAt: session.startedAt,
    pausedAt: session.pausedAt,
    totalPausedDurationMs: session.totalPausedDuration.inMilliseconds,
    motivationState: {
      'runtimeSettings': {
        'rideMuted': session.config.rideMuted,
        'bgmYielded': session.config.bgmYielded,
      },
      for (final key in [
        'shownMotivationMilestones',
        'lastMotivationVideoShownAtMs',
        'motivationScheduleStartedAtMs',
      ])
        key: json[key],
    },
    alarmAcknowledged: session.pendingCompletion != null,
    pendingResult: session.pendingCompletion == null
        ? null
        : {'confirmed': true, 'mealtime': session.pendingCompletion!.toJson()},
  );
}

ActiveMealTimerSession decodeMealSession(
  SessionEnvelope session, {
  UnifiedAvatarImageService? avatarImages,
}) {
  validateMealSettings(session.config);
  final pending = session.pendingResult?['mealtime'];
  if (session.pendingResult != null &&
      (pending is! Map ||
          !MealCompletionStatus.values.any(
            (value) => value.name == pending['completionStatus'],
          ))) {
    throw const UnifiedDataException('Invalid Meal pending completion');
  }
  final decoded = ActiveMealTimerSession.fromJson({
    'sessionId': session.key.sessionId,
    'startedAt': session.startedAt.toIso8601String(),
    'config': {
      ...(avatarImages?.resolveProfilePaths(session.effectiveConfig) ??
          session.effectiveConfig),
    },
    'state': session.phase == SessionPhase.paused
        ? 'paused'
        : session.phase == SessionPhase.running
        ? 'running'
        : 'arrived',
    'pausedAt': session.pausedAt?.toIso8601String(),
    'totalPausedDurationMs': session.totalPausedDurationMs,
    ...session.motivationState,
    'pendingCompletion': session.pendingResult?['mealtime'] == null
        ? null
        : MealSessionResult.fromJson(
            Map<String, Object?>.from(
              session.pendingResult!['mealtime'] as Map,
            ),
          ).toJson(),
  });
  if (decoded.pendingCompletion != null) {
    validateMealCompletion(
      decoded.pendingCompletion!,
      sessionId: session.key.sessionId,
      startedAt: session.startedAt,
      config: session.config,
    );
  }
  return decoded;
}
