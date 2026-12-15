import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../app_mode.dart';
import '../../models/active_activity_timer_session.dart';
import '../../models/activity_timer_config.dart';
import '../../models/activity_completion_status.dart';
import '../../models/pending_activity_result.dart';
import '../../models/activity_timer_preset.dart';
import 'storage_models.dart';

const profileFields = {
  'vehicleId',
  'childName',
  'avatarMode',
  'customAvatarImagePath',
  'customAvatarVehicleId',
  'avatarScale',
  'avatarOffsetX',
  'avatarOffsetY',
  'avatarRotationDegrees',
  'customAvatarsByVehicle',
};
const progressLists = [
  'history',
  'inventory',
  'activeGoals',
  'earnedGoals',
  'usedGoals',
];

class StateSnapshot {
  const StateSnapshot(this.revision, this.payload);
  final int revision;
  final JsonMap payload;
}

/// One owned connection, two tables and explicit commands. No legacy reads,
/// startup reset, application journal, fallback store or public SQL capability.
class LocalStateDatabase {
  LocalStateDatabase._(this._database);
  final Database _database;

  @visibleForTesting
  void Function(String stage)? onTransactionStage;

  late final ModeStateStore daily = ModeStateStore._(this, AppMode.daily);
  late final ModeStateStore mealtime = ModeStateStore._(this, AppMode.mealtime);
  late final SharedStateStore shared = SharedStateStore._(this);

  static Future<LocalStateDatabase> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final resolvedPath =
        path ??
        paths.join(
          (await getApplicationSupportDirectory()).path,
          'timey_unified.db',
        );
    final database = await (factory ?? databaseFactory).openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onConfigure: (db) async {
          await db.rawQuery('PRAGMA journal_mode=DELETE');
          await db.execute('PRAGMA synchronous=FULL');
          await db.rawQuery('PRAGMA busy_timeout=5000');
        },
        onCreate: (db, version) async {
          await db.execute(
            "CREATE TABLE app_state (scope TEXT PRIMARY KEY CHECK(scope IN ('daily','mealtime','shared','session')), revision INTEGER NOT NULL CHECK(revision >= 0), payload_json TEXT NOT NULL)",
          );
          await db.execute(
            "CREATE TABLE session_outcomes (mode TEXT NOT NULL CHECK(mode IN ('daily','mealtime')), session_id TEXT NOT NULL, status TEXT NOT NULL CHECK(status IN ('completed','canceled','deleted')), result_json TEXT NULL, config_json TEXT NULL, acknowledged_at TEXT NULL, PRIMARY KEY(mode, session_id))",
          );
          for (final entry in _defaults().entries) {
            await db.insert('app_state', {
              'scope': entry.key,
              'revision': 0,
              'payload_json': jsonEncode(entry.value),
            });
          }
        },
        onUpgrade: (_, _, _) => throw const UnifiedDataException(
          'Unsupported unified schema upgrade',
        ),
        onDowngrade: (_, _, _) => throw const UnifiedDataException(
          'Newer unified schema; refusing reset',
        ),
      ),
    );
    final result = LocalStateDatabase._(database);
    try {
      // Existing malformed/missing rows are errors, never seeds or resets.
      await database.transaction((txn) async {
        final rows = await txn.query('app_state', columns: ['scope']);
        if (rows.length != 4) {
          throw const UnifiedDataException('Missing unified state');
        }
        for (final scope in ['daily', 'mealtime', 'shared', 'session']) {
          await result._read(txn, scope);
        }
      });
      return result;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  Future<void> close() => _database.close();

  Future<JsonMap> diagnostics() => _database.transaction(
    (txn) async => {
      'journalMode': (await txn.rawQuery(
        'PRAGMA journal_mode',
      )).single.values.single,
      'synchronous': (await txn.rawQuery(
        'PRAGMA synchronous',
      )).single.values.single,
      'integrityCheck': (await txn.rawQuery(
        'PRAGMA integrity_check',
      )).single.values.single,
      'sqliteVersion': (await txn.rawQuery(
        'SELECT sqlite_version()',
      )).single.values.single,
    },
  );

  Future<StateSnapshot> _read(DatabaseExecutor txn, String scope) async {
    final rows = await txn.query(
      'app_state',
      where: 'scope = ?',
      whereArgs: [scope],
    );
    if (rows.length != 1) throw UnifiedDataException('Missing $scope row');
    try {
      final row = rows.single;
      final revision = row['revision'] as int;
      if (revision < 0) throw const FormatException();
      final payload = Map<String, Object?>.from(
        jsonDecode(row['payload_json'] as String) as Map,
      );
      if (scope == 'daily' || scope == 'mealtime') {
        payload['settings'] = withInheritedAudioSettings(
          Map<String, Object?>.from(payload['settings'] as Map),
        );
      }
      _validateState(scope, payload);
      return StateSnapshot(revision, payload);
    } on UnifiedDataException {
      rethrow;
    } catch (_) {
      throw UnifiedDataException('Invalid $scope payload');
    }
  }

  Future<void> _write(
    DatabaseExecutor txn,
    String scope,
    StateSnapshot previous,
    JsonMap payload,
  ) async {
    _validateState(scope, payload);
    final count = await txn.update(
      'app_state',
      {'revision': previous.revision + 1, 'payload_json': jsonEncode(payload)},
      where: 'scope = ? AND revision = ?',
      whereArgs: [scope, previous.revision],
    );
    if (count != 1) throw const StorageConflict('Stale state revision');
  }

  Future<SessionSnapshot> loadSession() => _database.transaction((txn) async {
    final row = await _read(txn, 'session');
    return SessionSnapshot(row.revision, _active(row));
  });

  SessionEnvelope? _active(StateSnapshot row) => row.payload['active'] == null
      ? null
      : SessionEnvelope.fromJson(
          Map<String, Object?>.from(row.payload['active'] as Map),
        );

  void _expectSession(StateSnapshot row, SessionKey key, int revision) {
    if (row.revision != revision || _active(row)?.key != key) {
      throw const StorageConflict('Stale or foreign active session');
    }
  }

  Future<StoredOutcome?> _outcome(DatabaseExecutor txn, SessionKey key) async {
    final rows = await txn.query(
      'session_outcomes',
      where: 'mode = ? AND session_id = ?',
      whereArgs: [key.mode.name, key.sessionId],
    );
    if (rows.isEmpty) return null;
    try {
      final row = rows.single;
      final status = OutcomeStatus.values.byName(row['status'] as String);
      JsonMap? decode(Object? value) => value == null
          ? null
          : Map<String, Object?>.from(jsonDecode(value as String) as Map);
      final result = decode(row['result_json']);
      final config = decode(row['config_json']);
      if (status == OutcomeStatus.completed &&
          (result == null || config == null)) {
        throw const FormatException();
      }
      if (status == OutcomeStatus.completed) {
        _validateConfig(key.mode, config!);
        final audioSettings = result?['audioSettings'] as Map?;
        if (audioSettings?.entries.any(
              (entry) =>
                  !resultAudioSettingKeys.contains(entry.key) ||
                  entry.value is! bool,
            ) ==
            true) {
          throw const FormatException('Invalid result audio settings');
        }
        if (key.mode == AppMode.daily) {
          if ((result!['entry'] as Map)['id'] != key.sessionId ||
              result['intent'] is! Map) {
            throw const FormatException('Invalid Daily outcome');
          }
          _validateProgress({
            'history': [result['entry']],
            'inventory': result['inventory'],
            'activeGoals': result['updatedRewardGoals'],
            'earnedGoals': result['earnedRewardGoals'],
            'usedGoals': <Object?>[],
          }, key.mode);
        }
      }
      if (status != OutcomeStatus.completed &&
          (result != null || config != null)) {
        throw const FormatException();
      }
      return StoredOutcome(
        key: key,
        status: status,
        result: result,
        config: config,
        acknowledgedAt: row['acknowledged_at'] == null
            ? null
            : DateTime.parse(row['acknowledged_at'] as String),
      );
    } catch (_) {
      throw const UnifiedDataException('Invalid unified outcome');
    }
  }

  Future<void> _putOutcome(
    DatabaseExecutor txn,
    SessionKey key,
    OutcomeStatus status, {
    JsonMap? result,
    JsonMap? config,
  }) async {
    await txn.insert('session_outcomes', {
      'mode': key.mode.name,
      'session_id': key.sessionId,
      'status': status.name,
      'result_json': result == null ? null : jsonEncode(result),
      'config_json': config == null ? null : jsonEncode(config),
      'acknowledged_at': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> startSession(
    SessionEnvelope session, {
    required int expectedRevision,
  }) => _database.transaction((txn) async {
    final row = await _read(txn, 'session');
    if (row.revision != expectedRevision || _active(row) != null) {
      throw const StorageConflict('Session already active');
    }
    if (await _outcome(txn, session.key) != null) {
      throw const StorageConflict('Session ID already resolved');
    }
    await _write(txn, 'session', row, {'active': session.toJson()});
    onTransactionStage?.call('session');
  });

  Future<void> setRideMuted(SessionKey key, bool muted) =>
      _setRideAudioFlag(key, 'rideMuted', muted);

  Future<void> setBgmYielded(SessionKey key, bool yielded) =>
      _setRideAudioFlag(key, 'bgmYielded', yielded);

  Future<void> _setRideAudioFlag(SessionKey key, String field, bool value) =>
      _database.transaction((txn) async {
        final row = await _read(txn, 'session');
        final session = _active(row);
        if (session?.key == key) {
          final active = session!.toJson();
          final motivation = active['motivationState'] as JsonMap;
          motivation['runtimeSettings'] = {
            ...?motivation['runtimeSettings'] as JsonMap?,
            field: value,
          };
          await _write(txn, 'session', row, {'active': active});
          return;
        }

        if (field != 'rideMuted') return;
        final outcome = await _outcome(txn, key);
        if (outcome?.status != OutcomeStatus.completed ||
            outcome!.acknowledgedAt != null) {
          return;
        }
        final result = outcome.result!;
        await txn.update(
          'session_outcomes',
          {
            'result_json': jsonEncode({
              ...result,
              'audioSettings': {
                ...?result['audioSettings'] as JsonMap?,
                field: value,
              },
            }),
          },
          where: 'mode = ? AND session_id = ?',
          whereArgs: [key.mode.name, key.sessionId],
        );
      });

  Future<void> updateSession(
    SessionEnvelope session, {
    required int expectedRevision,
  }) => _database.transaction((txn) async {
    final row = await _read(txn, 'session');
    _expectSession(row, session.key, expectedRevision);
    final current = _active(row)!;
    if (!sameJson(
          withInheritedAudioSettings(current.config),
          withInheritedAudioSettings(session.config),
        ) ||
        current.startedAt != session.startedAt) {
      throw const StorageConflict('Session config is immutable');
    }
    if (current.pendingResult?['confirmed'] == true &&
        !sameJson(current.pendingResult, session.pendingResult)) {
      throw const StorageConflict('Confirmed completion intent is immutable');
    }
    // A timer view can have captured a running snapshot before the queued
    // arrival committed. Keep the arrival boundary for later settings edits.
    if (current.phase == SessionPhase.arrived && session.acceptsAudioSettings) {
      return;
    }
    if (sameJson(current.toJson(), session.toJson())) return;
    await _write(txn, 'session', row, {'active': session.toJson()});
    onTransactionStage?.call('session');
  });

  /// P5: a reserved intro is paused durably; only this one transition may set
  /// the actual start time. Normal updates keep configuration/time immutable.
  Future<void> beginPreparedSession(
    SessionKey key, {
    required int expectedRevision,
    required DateTime startedAt,
  }) => _database.transaction((txn) async {
    final row = await _read(txn, 'session');
    _expectSession(row, key, expectedRevision);
    final current = _active(row)!;
    if (current.phase != SessionPhase.paused ||
        current.motivationState['preparing'] != true ||
        current.pendingResult != null) {
      throw const StorageConflict('Session is not preparing');
    }
    final json = current.toJson();
    json['startedAt'] = startedAt.toIso8601String();
    json['pausedAt'] = null;
    json['phase'] = SessionPhase.running.name;
    (json['motivationState'] as Map).remove('preparing');
    await _write(txn, 'session', row, {'active': json});
    onTransactionStage?.call('beginPrepared');
  });

  Future<void> cancelSession(SessionKey key, {required int expectedRevision}) =>
      _database.transaction((txn) async {
        final previous = await _outcome(txn, key);
        if (previous?.status == OutcomeStatus.canceled) return;
        if (previous != null) {
          throw const StorageConflict('Session already resolved');
        }
        final row = await _read(txn, 'session');
        _expectSession(row, key, expectedRevision);
        if (_active(row)!.pendingResult != null) {
          throw const StorageConflict('Pending result cannot be canceled');
        }
        await _putOutcome(txn, key, OutcomeStatus.canceled);
        onTransactionStage?.call('cancelOutcome');
        await _write(txn, 'session', row, {'active': null});
      });

  Future<void> replaceActiveSession(
    SessionKey oldKey,
    SessionEnvelope next, {
    required int expectedRevision,
  }) => _database.transaction((txn) async {
    final row = await _read(txn, 'session');
    _expectSession(row, oldKey, expectedRevision);
    if (_active(row)!.pendingResult != null) {
      throw const StorageConflict('Pending result must be resolved first');
    }
    if (next.key == oldKey || await _outcome(txn, next.key) != null) {
      throw const StorageConflict('Duplicate replacement ID');
    }
    await _putOutcome(txn, oldKey, OutcomeStatus.canceled);
    onTransactionStage?.call('cancelOutcome');
    await _write(txn, 'session', row, {'active': next.toJson()});
    onTransactionStage?.call('replacement');
  });
}

class ModeStateStore {
  ModeStateStore._(this._owner, this.mode);
  final LocalStateDatabase _owner;
  final AppMode mode;
  String get _scope => mode.name;

  Future<StateSnapshot> load() =>
      _owner._database.transaction((txn) => _owner._read(txn, _scope));
  Future<StoredOutcome?> outcome(String sessionId) =>
      _owner._outcome(_owner._database, SessionKey(mode, sessionId));

  Future<List<StoredOutcome>> unacknowledgedOutcomes() =>
      _owner._database.transaction((txn) async {
        final rows = await txn.query(
          'session_outcomes',
          columns: ['session_id'],
          where: 'mode = ? AND status = ? AND acknowledged_at IS NULL',
          whereArgs: [mode.name, 'completed'],
        );
        return [
          for (final row in rows)
            (await _owner._outcome(
              txn,
              SessionKey(mode, row['session_id'] as String),
            ))!,
        ];
      });

  Future<void> acknowledge(String sessionId, DateTime at) =>
      _owner._database.transaction((txn) async {
        final previous = await _owner._outcome(
          txn,
          SessionKey(mode, sessionId),
        );
        if (previous?.status != OutcomeStatus.completed ||
            previous!.acknowledgedAt != null) {
          return;
        }
        await txn.update(
          'session_outcomes',
          {'acknowledged_at': at.toIso8601String()},
          where: 'mode = ? AND session_id = ? AND status = ?',
          whereArgs: [mode.name, sessionId, 'completed'],
        );
      });

  Future<void> saveSettings(JsonMap settings) => _owner._database.transaction((
    txn,
  ) async {
    if (settings.keys.any(profileFields.contains)) {
      throw ArgumentError('Profile belongs to shared scope');
    }
    final row = await _owner._read(txn, _scope);
    row.payload['settings'] = copyJson(withInheritedAudioSettings(settings));
    await _owner._write(txn, _scope, row, row.payload);
  });

  Future<void> saveOnboardingSeen(bool value) => _owner._database.transaction((
    txn,
  ) async {
    if (mode != AppMode.mealtime) {
      throw const StorageConflict('Daily onboarding belongs to shared scope');
    }
    final row = await _owner._read(txn, _scope);
    row.payload['onboardingSeen'] = value;
    await _owner._write(txn, _scope, row, row.payload);
  });

  Future<T> editPresets<T>(T Function(JsonMap presets) edit) =>
      _owner._database.transaction((txn) async {
        if (mode != AppMode.daily) {
          throw const StorageConflict('Presets belong to Daily');
        }
        final row = await _owner._read(txn, _scope);
        final presets = Map<String, Object?>.from(
          row.payload['presets'] as Map,
        );
        final result = edit(presets);
        row.payload['presets'] = presets;
        await _owner._write(txn, _scope, row, row.payload);
        _owner.onTransactionStage?.call('presets');
        return result;
      });

  Future<T> editRewardGoals<T>(T Function(JsonMap goals) edit) =>
      _owner._database.transaction((txn) async {
        final row = await _owner._read(txn, _scope);
        final progress = Map<String, Object?>.from(
          row.payload['progress'] as Map,
        );
        final goals = <String, Object?>{
          for (final key in ['activeGoals', 'earnedGoals', 'usedGoals'])
            key: progress[key],
        };
        final result = edit(goals);
        for (final key in ['activeGoals', 'earnedGoals', 'usedGoals']) {
          progress[key] = goals[key];
        }
        row.payload['progress'] = progress;
        await _owner._write(txn, _scope, row, row.payload);
        _owner.onTransactionStage?.call('goals');
        return result;
      });

  Future<StoredOutcome> commitCompletion({
    required String sessionId,
    required int expectedSessionRevision,
    required CompletionChange Function(
      JsonMap progress,
      SessionEnvelope session,
    )
    calculate,
  }) => _owner._database.transaction((txn) async {
    final key = SessionKey(mode, sessionId);
    // Dedup precedes active/revision checks so retry after commit works.
    final previous = await _owner._outcome(txn, key);
    if (previous != null) {
      if (previous.status == OutcomeStatus.completed) return previous;
      throw const StorageConflict('Deleted/canceled session cannot complete');
    }
    final sessionRow = await _owner._read(txn, 'session');
    _owner._expectSession(sessionRow, key, expectedSessionRevision);
    final session = _owner._active(sessionRow)!;
    if (session.pendingResult?['confirmed'] != true) {
      throw const StorageConflict('Unconfirmed result');
    }
    final row = await _owner._read(txn, _scope);
    final change = calculate(
      Map<String, Object?>.from(row.payload['progress'] as Map),
      session,
    );
    row.payload['progress'] = change.progress;
    _validateProgress(change.progress, mode);
    if (!(change.progress['history'] as List).any(
      (entry) => (entry as Map)['id'] == sessionId,
    )) {
      throw const UnifiedDataException('Completion must contain history entry');
    }
    await _owner._write(txn, _scope, row, row.payload);
    _owner.onTransactionStage?.call('completionProgress');
    final effectiveConfig = session.effectiveConfig;
    final startConfig = withInheritedAudioSettings(session.config);
    final audioSettings = {
      for (final key in resultAudioSettingKeys)
        if (effectiveConfig.containsKey(key) &&
            effectiveConfig[key] != (startConfig[key] ?? false))
          key: effectiveConfig[key],
    };
    await _owner._putOutcome(
      txn,
      key,
      OutcomeStatus.completed,
      result: {
        ...change.result,
        if (audioSettings.isNotEmpty) 'audioSettings': audioSettings,
      },
      config: startConfig,
    );
    _owner.onTransactionStage?.call('completionOutcome');
    await _owner._write(txn, 'session', sessionRow, {'active': null});
    _owner.onTransactionStage?.call('completionSession');
    return (await _owner._outcome(txn, key))!;
  });

  Future<bool> deleteHistory(
    String sessionId, {
    required bool deleteLinkedRewards,
  }) => _owner._database.transaction((txn) async {
    final key = SessionKey(mode, sessionId);
    final previous = await _owner._outcome(txn, key);
    if (previous?.status == OutcomeStatus.deleted) return false;
    final row = await _owner._read(txn, _scope);
    final progress = Map<String, Object?>.from(row.payload['progress'] as Map);
    final history = List<JsonMap>.from(
      (progress['history'] as List).map(
        (e) => Map<String, Object?>.from(e as Map),
      ),
    );
    final index = history.indexWhere((e) => e['id'] == sessionId);
    if (index < 0) {
      if (previous?.status == OutcomeStatus.completed) {
        throw const UnifiedDataException('Outcome without history');
      }
      return false;
    }
    if (deleteLinkedRewards) {
      final counts = <String, int>{};
      for (final id in history[index]['rewardIds'] as List) {
        counts[id as String] = (counts[id] ?? 0) + 1;
      }
      final inventory = <JsonMap>[];
      for (final raw in progress['inventory'] as List) {
        final item = Map<String, Object?>.from(raw as Map);
        final removed = counts[item['rewardId']] ?? 0;
        if (removed == 0) {
          inventory.add(item);
        } else if ((item['count'] as int) > removed) {
          item['count'] = (item['count'] as int) - removed;
          inventory.add(item);
        }
      }
      progress['inventory'] = inventory;
      final active = <JsonMap>[];
      final earned = <JsonMap>[];
      final returned = <JsonMap>[];
      final slotKey = mode == AppMode.daily
          ? 'activitySessionId'
          : 'mealSessionId';
      for (final list in ['activeGoals', 'earnedGoals']) {
        for (final raw in progress[list] as List) {
          final goal = Map<String, Object?>.from(raw as Map);
          final slots = goal['filledSlots'] as List;
          final kept = slots
              .where((slot) => (slot as Map)[slotKey] != sessionId)
              .toList();
          goal['filledSlots'] = kept;
          if (list == 'earnedGoals' &&
              kept.length != slots.length &&
              kept.length < (goal['requiredStickerCount'] as int)) {
            goal['status'] = 'active';
            goal['earnedAt'] = null;
            goal['readyAt'] = null;
            returned.add(goal);
          } else if (list == 'activeGoals') {
            active.add(goal);
          } else {
            earned.add(goal);
          }
        }
      }
      progress['activeGoals'] = [...active, ...returned];
      progress['earnedGoals'] = earned;
      // Used goals retain their earned/used meaning, including their slots.
    }
    history.removeAt(index);
    progress['history'] = history;
    row.payload['progress'] = progress;
    await _owner._write(txn, _scope, row, row.payload);
    _owner.onTransactionStage?.call('deleteProgress');
    await _owner._putOutcome(txn, key, OutcomeStatus.deleted);
    _owner.onTransactionStage?.call('deleteOutcome');
    return true;
  });
}

class SharedStateStore {
  SharedStateStore._(this._owner);
  final LocalStateDatabase _owner;
  Future<StateSnapshot> load() =>
      _owner._database.transaction((txn) => _owner._read(txn, 'shared'));

  Future<void> _save(String field, Object? value, {int? expectedRevision}) =>
      _owner._database.transaction((txn) async {
        final row = await _owner._read(txn, 'shared');
        if (expectedRevision != null && row.revision != expectedRevision) {
          throw const StorageConflict('Stale shared revision');
        }
        row.payload[field] = value;
        await _owner._write(txn, 'shared', row, row.payload);
        _owner.onTransactionStage?.call('shared');
      });
  Future<void> saveProfile(JsonMap profile, {int? expectedRevision}) =>
      _save('profile', copyJson(profile), expectedRevision: expectedRevision);
  Future<void> patchProfile(JsonMap changes) =>
      _owner._database.transaction((txn) async {
        final row = await _owner._read(txn, 'shared');
        row.payload['profile'] = _mergeProfile(row.payload['profile'], changes);
        await _owner._write(txn, 'shared', row, row.payload);
        _owner.onTransactionStage?.call('shared');
      });
  Future<void> saveEntitlement(JsonMap entitlement) =>
      _save('entitlement', copyJson(entitlement));
  Future<void> saveOnboarding(bool value) => _save('onboarding', value);

  Future<JsonMap> loadDailyConfig() =>
      _owner._database.transaction((txn) async {
        final daily = await _owner._read(txn, 'daily');
        final shared = await _owner._read(txn, 'shared');
        return {
          ...Map<String, Object?>.from(daily.payload['settings'] as Map),
          ...Map<String, Object?>.from(shared.payload['profile'] as Map),
        };
      });

  Future<void> saveDailyConfig(JsonMap config, {JsonMap? profileChanges}) =>
      _saveModeConfig(AppMode.daily, config, profileChanges);
  Future<void> saveMealtimeConfig(JsonMap config, {JsonMap? profileChanges}) =>
      _saveModeConfig(AppMode.mealtime, config, profileChanges);

  Future<void> saveModeAudioSetting(
    AppMode mode,
    String key,
    bool value, {
    required SessionKey? sessionKey,
  }) => _saveModeConfig(
    mode,
    {},
    null,
    audioEdit: (key: key, value: value, sessionKey: sessionKey),
  );

  Future<void> _saveModeConfig(
    AppMode mode,
    JsonMap config,
    JsonMap? profileChanges, {
    ({String key, bool value, SessionKey? sessionKey})? audioEdit,
  }) => _owner._database.transaction((txn) async {
    final row = await _owner._read(txn, mode.name);
    if (audioEdit != null) {
      final (:key, :value, :sessionKey) = audioEdit;
      if (!modeAudioSettingKeys.contains(key)) {
        throw ArgumentError.value(key, 'key');
      }
      (row.payload['settings'] as JsonMap)[key] = value;
      await _owner._write(txn, mode.name, row, row.payload);
      _owner.onTransactionStage?.call(
        mode == AppMode.daily ? 'configDaily' : 'configMealtime',
      );
      if (sessionKey == null || sessionKey.mode != mode) return;
      final sessionRow = await _owner._read(txn, 'session');
      final active = _owner._active(sessionRow);
      if (active == null ||
          active.key != sessionKey ||
          !active.acceptsAudioSettings) {
        return;
      }
      final json = active.toJson();
      final motivation = json['motivationState'] as JsonMap;
      final runtime = (motivation['runtimeSettings'] as JsonMap?) ?? {};
      final effective = active.effectiveConfig;
      motivation['runtimeSettings'] = {
        ...runtime,
        if (key == 'soundEnabled')
          for (final independent in independentAudioSettingKeys)
            if (!active.config.containsKey(independent) &&
                !runtime.containsKey(independent))
              independent: effective[independent],
        key: value,
      };
      await _owner._write(txn, 'session', sessionRow, {'active': json});
      _owner.onTransactionStage?.call('configSessionAudio');
      return;
    }
    final shared = await _owner._read(txn, 'shared');
    row.payload['settings'] = {
      for (final e in config.entries)
        if (!profileFields.contains(e.key)) e.key: e.value,
    };
    shared.payload['profile'] = profileChanges == null
        ? {
            for (final e in config.entries)
              if (profileFields.contains(e.key)) e.key: e.value,
          }
        : _mergeProfile(shared.payload['profile'], profileChanges);
    await _owner._write(txn, mode.name, row, row.payload);
    _owner.onTransactionStage?.call(
      mode == AppMode.daily ? 'configDaily' : 'configMealtime',
    );
    await _owner._write(txn, 'shared', shared, shared.payload);
    _owner.onTransactionStage?.call('configShared');
  });
}

JsonMap _mergeProfile(Object? current, JsonMap changes) {
  if (changes.keys.any((key) => !profileFields.contains(key))) {
    throw const StorageConflict('Only shared profile fields can be patched');
  }
  final next = copyJson(Map<String, Object?>.from(current as Map));
  for (final entry in changes.entries) {
    if (entry.key == 'customAvatarsByVehicle') {
      final avatars = Map<String, Object?>.from(next[entry.key] as Map);
      for (final change in (entry.value as Map).entries) {
        if (change.value == null) {
          avatars.remove(change.key);
        } else {
          avatars[change.key as String] = change.value;
        }
      }
      next[entry.key] = avatars;
    } else {
      next[entry.key] = entry.value;
    }
  }
  return next;
}

Map<String, JsonMap> _defaults() {
  final config = ActiveActivityTimerSession.encodeConfig(
    ActivityTimerConfig.defaults(),
  );
  final settings = <String, Object?>{
    for (final e in config.entries)
      if (!profileFields.contains(e.key)) e.key: e.value,
  };
  final mealSettings = {
    ...settings,
    'durationMs': const Duration(minutes: 25).inMilliseconds,
    'courseIngredientMode': 'manual',
    'courseIngredientIds': <String>[],
    'selectedCourseIngredientIds': <String>[],
  };
  for (final key in [
    'activityId',
    'markerMode',
    'markerIds',
    'selectedMarkerIds',
  ]) {
    mealSettings.remove(key);
  }
  return {
    'daily': {
      'settings': settings,
      'presets': {
        'saved': [
          ActivityTimerPreset(
            activityId: 'brushing',
            duration: const Duration(minutes: 3),
            markerMode: ActivityMarkerMode.activityDefault,
            updatedAt: DateTime.utc(2026),
            isFavorite: true,
          ).toJson(),
          ActivityTimerPreset(
            activityId: 'play',
            duration: const Duration(minutes: 30),
            markerMode: ActivityMarkerMode.activityDefault,
            updatedAt: DateTime.utc(2026),
            isFavorite: true,
          ).toJson(),
        ],
        'recent': null,
      },
      'progress': {for (final key in progressLists) key: <Object?>[]},
    },
    'mealtime': {
      'settings': mealSettings,
      'onboardingSeen': false,
      'progress': {for (final key in progressLists) key: <Object?>[]},
    },
    'shared': {
      'profile': {
        for (final e in config.entries)
          if (profileFields.contains(e.key)) e.key: e.value,
      },
      'onboarding': false,
      'entitlement': {
        'vehiclePackUnlocked': false,
        'updatedAt': null,
        'source': 'none',
      },
    },
    'session': {'active': null},
  };
}

void _validateState(String scope, JsonMap payload) {
  try {
    if (scope == 'session') {
      if (!payload.containsKey('active')) throw const FormatException();
      if (payload['active'] != null) {
        _validateSession(
          SessionEnvelope.fromJson(
            Map<String, Object?>.from(payload['active'] as Map),
          ),
        );
      }
    } else if (scope == 'shared') {
      _validateProfile(payload['profile']);
      if (payload['onboarding'] is! bool) throw const FormatException();
      final entitlement = payload['entitlement'] as Map;
      if (entitlement['vehiclePackUnlocked'] is! bool ||
          ![
            'none',
            'localCache',
            'storePurchase',
            'storeRestore',
          ].contains(entitlement['source'])) {
        throw const FormatException();
      }
      if (entitlement['updatedAt'] != null) {
        DateTime.parse(entitlement['updatedAt'] as String);
      }
    } else {
      _validateSettings(
        AppMode.values.byName(scope),
        Map<String, Object?>.from(payload['settings'] as Map),
      );
      if ((payload['settings'] as Map).keys.any(profileFields.contains)) {
        throw const FormatException();
      }
      _validateProgress(
        Map<String, Object?>.from(payload['progress'] as Map),
        AppMode.values.byName(scope),
      );
      if (scope == 'daily') {
        final presets = payload['presets'] as Map;
        final saved = presets['saved'] as List;
        if (saved.length > 5) throw const FormatException();
        var favorites = 0;
        for (final raw in saved) {
          final preset = _validatePreset(Map<String, Object?>.from(raw as Map));
          if (preset.isFavorite) favorites++;
        }
        if (favorites > 3) throw const FormatException();
        if (presets['recent'] != null) {
          _validatePreset(Map<String, Object?>.from(presets['recent'] as Map));
        }
      } else if (payload['onboardingSeen'] is! bool) {
        throw const FormatException();
      }
    }
  } on UnifiedDataException {
    rethrow;
  } catch (_) {
    throw UnifiedDataException('Invalid $scope v1 state');
  }
}

void _validateShape(Object? value, Object? sample) {
  if (sample is Map) {
    if (value is! Map) throw const FormatException();
    for (final key in sample.keys) {
      if (!value.containsKey(key)) throw const FormatException();
      _validateShape(value[key], sample[key]);
    }
  } else if (sample is List) {
    if (value is! List) throw const FormatException();
  } else if (sample is bool) {
    if (value is! bool) throw const FormatException();
  } else if (sample is int) {
    if (value is! int) throw const FormatException();
  } else if (sample is num) {
    if (value is! num || !value.isFinite) throw const FormatException();
  } else if (sample is String) {
    if (value is! String) throw const FormatException();
  } else if (value != null && value is! String) {
    throw const FormatException();
  }
}

void _validateProgress(JsonMap progress, AppMode mode) {
  try {
    for (final key in progressLists) {
      if (progress[key] is! List) throw const FormatException();
    }
    final ids = <String>{};
    for (final entry in progress['history'] as List) {
      final id = (entry as Map)['id'] as String;
      if (id.trim().isEmpty || !ids.add(id)) throw const FormatException();
      final rewards = entry['rewardIds'] as List;
      if (rewards.any((e) => e is! String || e.isEmpty)) {
        throw const FormatException();
      }
      if (mode == AppMode.daily) {
        if (entry['activityId'] is! String ||
            entry['completedBeforeEnd'] is! bool ||
            entry['targetMs'] is! int ||
            (entry['targetMs'] as int) <= 0 ||
            entry['actualMs'] is! int ||
            (entry['actualMs'] as int) < 0 ||
            !ActivityCompletionStatus.values.any(
              (e) => e.name == entry['completionStatus'],
            ) ||
            entry['selectedMarkerIds'] is! List ||
            (entry['selectedMarkerIds'] as List).any((e) => e is! String)) {
          throw const FormatException('Invalid Daily history');
        }
      }
      DateTime.parse(entry['startedAt'] as String);
      DateTime.parse(entry['endedAt'] as String);
    }
    final inventoryIds = <String>{};
    for (final raw in progress['inventory'] as List) {
      final item = raw as Map;
      final id = item['rewardId'] as String;
      if (id.isEmpty ||
          !inventoryIds.add(id) ||
          item['count'] is! int ||
          (item['count'] as int) < 0) {
        throw const FormatException();
      }
      DateTime.parse(item['acquiredAt'] as String);
    }
    final goalIds = <String>{};
    for (final pair in {
      'activeGoals': 'active',
      'earnedGoals': 'earned',
      'usedGoals': 'used',
    }.entries) {
      for (final raw in progress[pair.key] as List) {
        final goal = raw as Map;
        final id = goal['id'] as String;
        final count = goal['requiredStickerCount'] as int;
        if (id.trim().isEmpty ||
            !goalIds.add(id) ||
            count < 1 ||
            count > 20 ||
            goal['status'] != pair.value ||
            (goal['rewardText'] as String).trim().isEmpty) {
          throw const FormatException();
        }
        DateTime.parse(goal['createdAt'] as String);
        final slots = goal['filledSlots'] as List;
        if (slots.length > count) throw const FormatException();
        for (final slot in slots) {
          final s = slot as Map;
          if ((s['rewardId'] as String).isEmpty ||
              (s[mode == AppMode.daily ? 'activitySessionId' : 'mealSessionId']
                      as String)
                  .isEmpty) {
            throw const FormatException();
          }
          DateTime.parse(s['filledAt'] as String);
        }
      }
    }
  } catch (_) {
    throw const UnifiedDataException('Invalid mode progress');
  }
}

void _validateProfile(Object? value) {
  _validateShape(value, _defaults()['shared']!['profile']);
  final profile = value as Map;
  if ((profile['vehicleId'] as String).isEmpty ||
      !['defaultImage', 'custom'].contains(profile['avatarMode'])) {
    throw const FormatException('Invalid profile');
  }
  for (final raw in (profile['customAvatarsByVehicle'] as Map).values) {
    _validateShape(raw, {
      'imagePath': '',
      'scale': 1.0,
      'offsetX': 0.0,
      'offsetY': 0.0,
      'rotationDegrees': 0.0,
    });
    if (((raw as Map)['imagePath'] as String).trim().isEmpty) {
      throw const FormatException('Invalid avatar');
    }
  }
}

void _validateSession(SessionEnvelope session) {
  _validateConfig(session.key.mode, session.config);
  final runtime = session.motivationState['runtimeSettings'] as Map?;
  for (final key in [
    'bgmYielded',
    'soundEnabled',
    ...independentAudioSettingKeys,
    'rideMuted',
  ]) {
    if (runtime?.containsKey(key) == true && runtime![key] is! bool) {
      throw const FormatException('Invalid runtime audio setting');
    }
  }
  final pending = session.pendingResult;
  if ((session.phase == SessionPhase.committing) !=
      (pending?['confirmed'] == true)) {
    throw const FormatException('Invalid committing phase');
  }
  if (pending != null && pending['confirmed'] is! bool) {
    throw const FormatException('Invalid pending confirmation');
  }
  if (pending != null && session.key.mode == AppMode.daily) {
    final data = Map<String, Object?>.from(pending['daily'] as Map);
    final result = data['result'] as Map;
    if (!ActivityCompletionStatus.values.any(
          (e) => e.name == result['completionStatus'],
        ) ||
        result['completedBeforeEnd'] is! bool ||
        result['actualDurationMs'] is! int ||
        (result['actualDurationMs'] as int) < 0 ||
        result['selectedMarkerIds'] is! List ||
        (result['selectedMarkerIds'] as List).any((e) => e is! String) ||
        (result['receiveSticker'] != null &&
            result['receiveSticker'] is! bool)) {
      throw const FormatException('Invalid Daily result');
    }
    final decoded = PendingActivityResult.fromJson(data);
    if (decoded.session.sessionId != session.key.sessionId ||
        decoded.session.startedAt != session.startedAt ||
        !sameJson(
          ActiveActivityTimerSession.encodeConfig(decoded.session.config),
          withInheritedAudioSettings(session.config),
        )) {
      throw const FormatException('Pending config mismatch');
    }
    if (pending['confirmed'] == true &&
        decoded.result.activityCompleted &&
        decoded.result.receiveSticker == null) {
      throw const FormatException('Missing sticker choice');
    }
  }
}

void _validateConfig(AppMode mode, JsonMap config) {
  _validateSettings(mode, config);
  if (config.containsKey('rideMuted') && config['rideMuted'] is! bool) {
    throw const FormatException('Invalid ride mute setting');
  }
  _validateProfile({for (final key in profileFields) key: config[key]});
}

void _validateSettings(AppMode mode, JsonMap config) {
  _validateShape(
    withInheritedAudioSettings(config),
    _defaults()[mode.name]!['settings'],
  );
  for (final key in [
    'markerIds',
    'selectedMarkerIds',
    'courseIngredientIds',
    'selectedCourseIngredientIds',
  ]) {
    if (config.containsKey(key) &&
        (config[key] as List).any((e) => e is! String)) {
      throw const FormatException('Invalid config IDs');
    }
  }
  if (mode == AppMode.daily &&
      !ActivityMarkerMode.values.any((e) => e.name == config['markerMode'])) {
    throw const FormatException('Invalid marker mode');
  }
  if ((config['motivationVideoIntervalMs'] as int) <= 0) {
    throw const FormatException('Invalid motivation interval');
  }
  if ((config['durationMs'] as int) <= 0) {
    throw const FormatException('Invalid duration');
  }
}

ActivityTimerPreset _validatePreset(JsonMap raw) {
  for (final key in ['markerIds', 'selectedMarkerIds']) {
    if (raw[key] is! List ||
        (raw[key] as List).any((e) => e is! String || e.trim().isEmpty)) {
      throw const FormatException('Invalid preset markers');
    }
  }
  if (raw.containsKey('isFavorite') && raw['isFavorite'] is! bool) {
    throw const FormatException('Invalid favorite');
  }
  if (raw.containsKey('customName') &&
      (raw['customName'] is! String ||
          (raw['customName'] as String).length >
              ActivityTimerPreset.maxCustomNameLength)) {
    throw const FormatException('Invalid preset name');
  }
  return ActivityTimerPreset.fromJson(raw);
}
