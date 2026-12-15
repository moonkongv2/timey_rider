import 'dart:convert';
import 'dart:math';

import '../../app_mode.dart';

typedef JsonMap = Map<String, Object?>;

const independentAudioSettingKeys = {'bgmEnabled', 'endAlarmEnabled'};
const modeAudioSettingKeys = {'soundEnabled', ...independentAudioSettingKeys};
const resultAudioSettingKeys = {...modeAudioSettingKeys, 'rideMuted'};

JsonMap withInheritedAudioSettings(JsonMap config) => {
  ...config,
  for (final key in independentAudioSettingKeys)
    if (!config.containsKey(key)) key: config['soundEnabled'],
};

const sessionRuntimeSettingKeys = {
  'soundEnabled',
  ...independentAudioSettingKeys,
  'rideMuted',
  'bgmYielded',
  'showRemainingTime',
  'motivationVideoEnabled',
  'motivationVideoUseCustomInterval',
  'motivationVideoIntervalMs',
  'keepScreenAwake',
};

/// The coordinated settings and ride audio commands own these fields.
JsonMap preserveSessionAudio(SessionEnvelope current, JsonMap snapshot) {
  final runtime = current.motivationState['runtimeSettings'] as JsonMap?;
  const keys = {...resultAudioSettingKeys, 'bgmYielded'};
  return {
    for (final entry in snapshot.entries)
      if (!keys.contains(entry.key)) entry.key: entry.value,
    if (runtime != null)
      for (final entry in runtime.entries)
        if (keys.contains(entry.key)) entry.key: entry.value,
  };
}

JsonMap copyJson(JsonMap value) =>
    Map<String, Object?>.from(jsonDecode(jsonEncode(value)) as Map);

bool sameJson(Object? a, Object? b) {
  Object? sorted(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: sorted(value[key])};
    }
    if (value is List) return value.map(sorted).toList();
    return value;
  }

  return jsonEncode(sorted(a)) == jsonEncode(sorted(b));
}

String newUnifiedId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class StorageConflict implements Exception {
  const StorageConflict(this.message);
  final String message;
  @override
  String toString() => 'StorageConflict: $message';
}

class UnifiedDataException implements Exception {
  const UnifiedDataException(this.message);
  final String message;
  @override
  String toString() => 'UnifiedDataException: $message';
}

enum SessionPhase {
  running,
  paused,
  arrived,
  awaitingConfirmation,
  awaitingStickerChoice,
  committing,
}

enum OutcomeStatus { completed, canceled, deleted }

class SessionKey {
  const SessionKey(this.mode, this.sessionId);
  final AppMode mode;
  final String sessionId;
  @override
  bool operator ==(Object other) =>
      other is SessionKey && other.mode == mode && other.sessionId == sessionId;
  @override
  int get hashCode => Object.hash(mode, sessionId);
}

class SessionEnvelope {
  SessionEnvelope({
    required this.key,
    required this.phase,
    required this.config,
    required this.startedAt,
    this.pausedAt,
    this.totalPausedDurationMs = 0,
    this.motivationState = const {},
    this.alarmAcknowledged = false,
    this.pendingResult,
  });

  final SessionKey key;
  final SessionPhase phase;
  final JsonMap config;
  final DateTime startedAt;
  final DateTime? pausedAt;
  final int totalPausedDurationMs;
  final JsonMap motivationState;
  final bool alarmAcknowledged;
  final JsonMap? pendingResult;

  bool get acceptsAudioSettings =>
      pendingResult == null &&
      (phase == SessionPhase.running || phase == SessionPhase.paused);

  JsonMap get effectiveConfig {
    final runtime = motivationState['runtimeSettings'] as JsonMap? ?? {};
    return {
      ...withInheritedAudioSettings(config),
      // Older rides could change the single sound switch at runtime.
      for (final key in independentAudioSettingKeys)
        if (!config.containsKey(key) && runtime.containsKey('soundEnabled'))
          key: runtime['soundEnabled'],
      for (final entry in runtime.entries)
        if (sessionRuntimeSettingKeys.contains(entry.key))
          entry.key: entry.value,
    };
  }

  JsonMap toJson() => copyJson({
    'mode': key.mode.name,
    'sessionId': key.sessionId,
    'phase': phase.name,
    'config': config,
    'startedAt': startedAt.toIso8601String(),
    'pausedAt': pausedAt?.toIso8601String(),
    'totalPausedDurationMs': totalPausedDurationMs,
    'motivationState': motivationState,
    'alarmAcknowledged': alarmAcknowledged,
    'pendingResult': pendingResult,
  });

  factory SessionEnvelope.fromJson(JsonMap json) {
    try {
      final id = json['sessionId'] as String;
      final pausedAt = json['pausedAt'];
      final phase = SessionPhase.values.byName(json['phase'] as String);
      final total = json['totalPausedDurationMs'] as int;
      if (id.trim().isEmpty ||
          total < 0 ||
          (phase == SessionPhase.paused && pausedAt == null)) {
        throw const FormatException('Invalid session identity/pause');
      }
      return SessionEnvelope(
        key: SessionKey(AppMode.values.byName(json['mode'] as String), id),
        phase: phase,
        config: Map<String, Object?>.from(json['config'] as Map),
        startedAt: DateTime.parse(json['startedAt'] as String),
        pausedAt: pausedAt == null ? null : DateTime.parse(pausedAt as String),
        totalPausedDurationMs: total,
        motivationState: Map<String, Object?>.from(
          json['motivationState'] as Map,
        ),
        alarmAcknowledged: json['alarmAcknowledged'] as bool,
        pendingResult: json['pendingResult'] == null
            ? null
            : Map<String, Object?>.from(json['pendingResult'] as Map),
      );
    } catch (_) {
      throw const UnifiedDataException('Invalid unified session');
    }
  }
}

class SessionSnapshot {
  const SessionSnapshot(this.revision, this.active);
  final int revision;
  final SessionEnvelope? active;
}

class StoredOutcome {
  const StoredOutcome({
    required this.key,
    required this.status,
    this.result,
    this.config,
    this.acknowledgedAt,
  });
  final SessionKey key;
  final OutcomeStatus status;
  final JsonMap? result;
  final JsonMap? config;
  final DateTime? acknowledgedAt;
  JsonMap get presentationConfig => {
    ...withInheritedAudioSettings(config!),
    ...?result?['audioSettings'] as JsonMap?,
  };
}

/// A synchronous mode-domain calculation, evaluated against the latest row in
/// the completion transaction. No database handle or other mode is exposed.
class CompletionChange {
  const CompletionChange({required this.progress, required this.result});
  final JsonMap progress;
  final JsonMap result;
}
