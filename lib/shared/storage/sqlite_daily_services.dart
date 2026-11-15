import 'dart:convert';

import '../../app_mode.dart';
import '../../models/active_activity_timer_session.dart';
import '../../models/activity_session_result.dart';
import '../../models/activity_timer_config.dart';
import '../../models/activity_timer_preset.dart';
import '../../models/pending_activity_result.dart';
import '../../models/purchase_entitlement.dart';
import '../../services/active_activity_timer_session_store.dart';
import '../../services/local_purchase_entitlement_store.dart';
import '../../services/local_recent_timer_service.dart';
import '../../services/local_saved_timer_preset_service.dart';
import '../../services/local_settings_service.dart';
import 'local_state_database.dart';
import 'sqlite_activity_progress_service.dart';
import 'storage_models.dart';
import '../profile/unified_avatar_image_service.dart';

/// Injectable Daily services for real screens. Does not depend on preview code
/// and does not activate itself in the existing application bootstrap.
class SqliteDailyServices {
  SqliteDailyServices(this.database, {this.avatarImages});
  final LocalStateDatabase database;
  final UnifiedAvatarImageService? avatarImages;
  late final settings = SqliteSettingsService(database.shared);
  late final progress = SqliteActivityProgressService(database);
  late final activeSessions = SqliteActiveActivityTimerSessionStore(
    database,
    avatarImages: avatarImages,
  );
  late final savedPresets = SqliteSavedTimerPresetService(database.daily);
  late final recentTimer = SqliteRecentTimerService(database.daily);
  late final entitlement = SqlitePurchaseEntitlementStore(database.shared);
}

class SqliteSettingsService extends LocalSettingsService {
  SqliteSettingsService(this.store);
  final SharedStateStore store;
  @override
  Future<ActivityTimerConfig> loadConfig() async =>
      ActiveActivityTimerSession.decodeConfig(await store.loadDailyConfig());
  @override
  Future<void> saveConfig(ActivityTimerConfig config) =>
      store.saveDailyConfig(ActiveActivityTimerSession.encodeConfig(config));
  @override
  Future<bool> loadHasSeenOnboarding({String? childName}) async =>
      (await store.load()).payload['onboarding'] as bool;
  @override
  Future<void> saveHasSeenOnboarding(bool value) => store.saveOnboarding(value);
}

class SqlitePurchaseEntitlementStore extends LocalPurchaseEntitlementStore {
  const SqlitePurchaseEntitlementStore(this.store);
  final SharedStateStore store;
  @override
  Future<PurchaseEntitlement> load() async {
    final raw = (await store.load()).payload['entitlement'] as Map;
    return PurchaseEntitlement(
      vehiclePackUnlocked: raw['vehiclePackUnlocked'] as bool,
      updatedAt: raw['updatedAt'] == null
          ? null
          : DateTime.parse(raw['updatedAt'] as String),
      source: PurchaseEntitlementSource.values.byName(raw['source'] as String),
    );
  }

  @override
  Future<void> save(PurchaseEntitlement entitlement) => store.saveEntitlement({
    'vehiclePackUnlocked': entitlement.vehiclePackUnlocked,
    'updatedAt': entitlement.updatedAt?.toIso8601String(),
    'source': entitlement.source.name,
  });
}

class SqliteRecentTimerService extends LocalRecentTimerService {
  const SqliteRecentTimerService(this.store);
  final ModeStateStore store;
  @override
  Future<void> save(ActivityTimerPreset preset) => store.editPresets((p) {
    if (preset.activityId == 'meal') {
      throw ArgumentError('Meal belongs to Mealtime');
    }
    p['recent'] = preset.toJson();
  });
  @override
  Future<ActivityTimerPreset?> load() async {
    final raw = ((await store.load()).payload['presets'] as Map)['recent'];
    return raw == null
        ? null
        : ActivityTimerPreset.fromJson(Map<String, Object?>.from(raw as Map));
  }

  @override
  Future<void> clear() => store.editPresets((p) {
    p['recent'] = null;
  });
}

class SqliteSavedTimerPresetService extends LocalSavedTimerPresetService {
  const SqliteSavedTimerPresetService(this.store);
  final ModeStateStore store;
  List<ActivityTimerPreset> _decode(Object? raw) => (raw as List)
      .map(
        (e) =>
            ActivityTimerPreset.fromJson(Map<String, Object?>.from(e as Map)),
      )
      .toList();
  @override
  Future<List<ActivityTimerPreset>> load() async =>
      _decode(((await store.load()).payload['presets'] as Map)['saved']);
  bool _matches(ActivityTimerPreset a, ActivityTimerPreset b) =>
      a.activityId == b.activityId &&
      a.duration == b.duration &&
      a.markerMode == b.markerMode &&
      a.customName == b.customName &&
      (a.markerMode != ActivityMarkerMode.manual ||
          jsonEncode(a.selectedMarkerIds) == jsonEncode(b.selectedMarkerIds));
  @override
  Future<List<ActivityTimerPreset>> save(ActivityTimerPreset preset) =>
      store.editPresets((p) {
        if (preset.activityId == 'meal') {
          throw ArgumentError('Meal belongs to Mealtime');
        }
        final existing = _decode(p['saved']);
        final matching = existing.where((e) => _matches(e, preset));
        final next = !preset.isFavorite && matching.any((e) => e.isFavorite)
            ? preset.copyWith(isFavorite: true)
            : preset;
        final updated = [
          next,
          ...existing.where((e) => !_matches(e, next)),
        ].take(LocalSavedTimerPresetService.maxSavedPresets).toList();
        p['saved'] = updated.map((e) => e.toJson()).toList();
        return updated;
      });
  @override
  Future<SavedTimerPresetFavoriteResult> toggleFavoriteAt(int index) =>
      store.editPresets((p) {
        final list = _decode(p['saved']);
        if (index < 0 || index >= list.length) {
          return SavedTimerPresetFavoriteResult(presets: list);
        }
        final favorite = !list[index].isFavorite;
        if (favorite &&
            list.where((e) => e.isFavorite).length >=
                LocalSavedTimerPresetService.maxFavoritePresets) {
          return SavedTimerPresetFavoriteResult(
            presets: list,
            isLimitReached: true,
          );
        }
        list[index] = list[index].copyWith(isFavorite: favorite);
        p['saved'] = list.map((e) => e.toJson()).toList();
        return SavedTimerPresetFavoriteResult(presets: list, didUpdate: true);
      });
  @override
  Future<List<ActivityTimerPreset>> removeAt(int index) =>
      store.editPresets((p) {
        final list = _decode(p['saved']);
        if (index >= 0 && index < list.length) list.removeAt(index);
        p['saved'] = list.map((e) => e.toJson()).toList();
        return list;
      });
  @override
  Future<void> clear() => store.editPresets((p) {
    p['saved'] = <Object?>[];
  });
}

class SqliteActiveActivityTimerSessionStore
    extends ActiveActivityTimerSessionStore {
  SqliteActiveActivityTimerSessionStore(this.database, {this.avatarImages});
  final LocalStateDatabase database;
  final UnifiedAvatarImageService? avatarImages;
  SessionSnapshot? _observed;

  Future<SessionSnapshot> _load() async {
    final value = await database.loadSession();
    _observed = value;
    return value;
  }

  ActiveActivityTimerSession _decode(SessionEnvelope session) =>
      ActiveActivityTimerSession.fromJson({
        'sessionId': session.key.sessionId,
        'startedAt': session.startedAt.toIso8601String(),
        'config':
            avatarImages?.resolveProfilePaths({
              ...session.config,
              ...?session.motivationState['runtimeSettings']
                  as Map<String, Object?>?,
            }) ??
            {
              ...session.config,
              ...?session.motivationState['runtimeSettings']
                  as Map<String, Object?>?,
            },
        'state': session.phase == SessionPhase.paused
            ? 'paused'
            : session.phase == SessionPhase.running
            ? 'running'
            : 'arrived',
        'pausedAt': session.pausedAt?.toIso8601String(),
        'totalPausedDurationMs': session.totalPausedDurationMs,
        ...session.motivationState,
      });

  SessionEnvelope _encode(
    ActiveActivityTimerSession session, {
    SessionPhase? phase,
    JsonMap? pendingResult,
    bool alarmAcknowledged = false,
  }) {
    final json = session.toJson();
    return SessionEnvelope(
      key: SessionKey(AppMode.daily, session.sessionId),
      phase: phase ?? SessionPhase.values.byName(session.state.name),
      config:
          avatarImages?.encodeProfilePaths(
            ActiveActivityTimerSession.encodeConfig(session.config),
          ) ??
          ActiveActivityTimerSession.encodeConfig(session.config),
      startedAt: session.startedAt,
      pausedAt: session.pausedAt,
      totalPausedDurationMs: session.totalPausedDuration.inMilliseconds,
      motivationState: {
        for (final key in [
          'shownMotivationMilestones',
          'lastMotivationVideoShownAtMs',
          'motivationScheduleStartedAtMs',
        ])
          key: json[key],
      },
      alarmAcknowledged: alarmAcknowledged,
      pendingResult: pendingResult,
    );
  }

  @override
  Future<void> save(
    ActiveActivityTimerSession session, {
    int? expectedRevision,
  }) async {
    final observed = _observed;
    final current = await database.loadSession();
    final revision = expectedRevision ?? observed?.revision ?? current.revision;
    var value = _encode(
      session,
      alarmAcknowledged: current.active?.alarmAcknowledged ?? false,
    );
    if (current.active?.key == value.key) {
      final original = current.active!;
      final runtime = <String, Object?>{};
      for (final entry in value.config.entries) {
        if (const {
          'soundEnabled',
          'showRemainingTime',
          'motivationVideoEnabled',
          'motivationVideoUseCustomInterval',
          'motivationVideoIntervalMs',
          'keepScreenAwake',
        }.contains(entry.key)) {
          runtime[entry.key] = entry.value;
        } else if (!sameJson(original.config[entry.key], entry.value)) {
          throw const StorageConflict(
            'Daily session configuration is immutable',
          );
        }
      }
      value = SessionEnvelope.fromJson({
        ...value.toJson(),
        'config': original.config,
        'motivationState': {
          ...value.motivationState,
          'runtimeSettings': runtime,
        },
      });
    }
    if (current.active == null) {
      await database.startSession(value, expectedRevision: revision);
    } else {
      if (current.active!.pendingResult != null) {
        throw const StorageConflict('Pending completion cannot be overwritten');
      }
      await database.updateSession(value, expectedRevision: revision);
    }
    await _load();
  }

  @override
  Future<ActiveActivityTimerSession?> load() async {
    final session = (await _load()).active;
    return session == null ||
            session.key.mode != AppMode.daily ||
            session.pendingResult != null
        ? null
        : _decode(session);
  }

  @override
  Future<void> clear({SessionKey? expectedKey, int? expectedRevision}) async {
    final observed = _observed;
    final current = await database.loadSession();
    if (current.active == null) return;
    final key = expectedKey ?? observed?.active?.key;
    final revision = expectedRevision ?? observed?.revision;
    if (key == null || key.mode != AppMode.daily || revision == null) {
      throw const StorageConflict('Clear requires observed Daily identity');
    }
    await database.cancelSession(key, expectedRevision: revision);
    await _load();
  }

  JsonMap _encodePending(PendingActivityResult value) {
    final result = value.toJson();
    if (avatarImages != null) {
      final session = result['session'] as Map;
      session['config'] = avatarImages!.encodeProfilePaths(
        Map<String, Object?>.from(session['config'] as Map),
      );
    }
    return result;
  }

  PendingActivityResult _decodePending(JsonMap value) {
    final result = copyJson(value);
    if (avatarImages != null) {
      final session = result['session'] as Map;
      session['config'] = avatarImages!.resolveProfilePaths(
        Map<String, Object?>.from(session['config'] as Map),
      );
    }
    return PendingActivityResult.fromJson(result);
  }

  @override
  Future<void> savePendingResult(PendingActivityResult result) async {
    final current = await database.loadSession();
    if (current.active?.key !=
        SessionKey(AppMode.daily, result.session.sessionId)) {
      throw const StorageConflict('Pending identity mismatch');
    }
    await database.updateSession(
      SessionEnvelope.fromJson({
        ..._encode(
          result.session,
          phase:
              result.result.receiveSticker != null ||
                  !result.result.activityCompleted
              ? SessionPhase.committing
              : SessionPhase.awaitingStickerChoice,
          alarmAcknowledged: current.active!.alarmAcknowledged,
          pendingResult: {
            'confirmed':
                result.result.receiveSticker != null ||
                !result.result.activityCompleted,
            'daily': _encodePending(result),
          },
        ).toJson(),
        'config': current.active!.config,
      }),
      expectedRevision: _observed?.revision ?? current.revision,
    );
    await _load();
  }

  @override
  Future<PendingActivityResult?> loadPendingResult() async {
    final active = (await _load()).active;
    if (active?.key.mode != AppMode.daily || active?.pendingResult == null) {
      return null;
    }
    return _decodePending(
      Map<String, Object?>.from(active!.pendingResult!['daily'] as Map),
    );
  }

  @override
  Future<bool> updatePendingResultIfSessionMatches(
    String sessionId,
    ActivitySessionResult result,
  ) async {
    if (result.sessionId != sessionId) {
      throw ArgumentError('Result session does not match');
    }
    final current = await database.loadSession();
    final active = current.active;
    if (active?.key != SessionKey(AppMode.daily, sessionId) ||
        active?.pendingResult == null) {
      return false;
    }
    final pending = PendingActivityResult.fromJson(
      Map<String, Object?>.from(active!.pendingResult!['daily'] as Map),
    );
    final revised = PendingActivityResult(
      session: pending.session,
      result: result,
    );
    await database.updateSession(
      _encode(
        pending.session,
        phase: result.receiveSticker != null || !result.activityCompleted
            ? SessionPhase.committing
            : SessionPhase.awaitingStickerChoice,
        pendingResult: {
          'confirmed':
              result.receiveSticker != null || !result.activityCompleted,
          'daily': _encodePending(revised),
        },
        alarmAcknowledged: active.alarmAcknowledged,
      ),
      expectedRevision: current.revision,
    );
    await _load();
    return true;
  }

  @override
  Future<void> clearPendingResult(String sessionId) async {
    final current = await database.loadSession();
    if (current.active?.key == SessionKey(AppMode.daily, sessionId) &&
        current.active!.pendingResult != null) {
      throw const StorageConflict(
        'Complete atomically before clearing pending',
      );
    }
    // Completion already cleared active in the same transaction. Result ack is
    // an explicit later home/close command, not a side effect of this cleanup.
  }
}
