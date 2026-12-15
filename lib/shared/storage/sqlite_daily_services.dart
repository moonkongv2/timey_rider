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

  JsonMap _displayConfig(SessionEnvelope session) {
    final config = session.effectiveConfig;
    return avatarImages?.resolveProfilePaths(config) ?? config;
  }

  ActiveActivityTimerSession _decode(SessionEnvelope session) =>
      ActiveActivityTimerSession.fromJson({
        'sessionId': session.key.sessionId,
        'startedAt': session.startedAt.toIso8601String(),
        'config': _displayConfig(session),
        'state': session.phase == SessionPhase.paused
            ? 'paused'
            : session.phase == SessionPhase.running
            ? 'running'
            : 'arrived',
        'pausedAt': session.pausedAt?.toIso8601String(),
        'totalPausedDurationMs': session.totalPausedDurationMs,
        ...session.motivationState,
      });

  JsonMap _encodeConfig(ActivityTimerConfig config) {
    final encoded = ActiveActivityTimerSession.encodeConfig(config);
    return avatarImages?.encodeProfilePaths(encoded) ?? encoded;
  }

  JsonMap _runtimeSettings(
    SessionEnvelope active,
    JsonMap config,
    ActivityTimerConfig rideConfig,
  ) {
    final runtime = <String, Object?>{
      'rideMuted': rideConfig.rideMuted,
      'bgmYielded': rideConfig.bgmYielded,
    };
    for (final entry in config.entries) {
      if (sessionRuntimeSettingKeys.contains(entry.key)) {
        runtime[entry.key] = entry.value;
      } else if (!sameJson(active.config[entry.key], entry.value)) {
        throw const StorageConflict('Daily session configuration is immutable');
      }
    }
    return usesCoordinatedAudio
        ? preserveSessionAudio(active, runtime)
        : runtime;
  }

  bool get usesCoordinatedAudio => false;

  SessionEnvelope _encode(
    ActiveActivityTimerSession session, {
    bool alarmAcknowledged = false,
  }) {
    final json = session.toJson();
    return SessionEnvelope(
      key: SessionKey(AppMode.daily, session.sessionId),
      phase: SessionPhase.values.byName(session.state.name),
      config: _encodeConfig(session.config),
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
      alarmAcknowledged: alarmAcknowledged,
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
      value = SessionEnvelope.fromJson({
        ...value.toJson(),
        'config': original.config,
        'motivationState': {
          ...value.motivationState,
          'runtimeSettings': _runtimeSettings(
            original,
            value.config,
            session.config,
          ),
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

  SessionEnvelope _withPending(
    SessionEnvelope active,
    PendingActivityResult pending, {
    JsonMap? runtimeSettings,
  }) {
    final confirmed =
        pending.result.receiveSticker != null ||
        !pending.result.activityCompleted;
    final phase = confirmed
        ? SessionPhase.committing
        : SessionPhase.awaitingStickerChoice;
    final encoded = pending.toJson();
    // Both stored configs describe the immutable start snapshot.
    (encoded['session'] as JsonMap)['config'] = active.config;
    return SessionEnvelope.fromJson({
      ...active.toJson(),
      'phase': phase.name,
      'motivationState': {
        ...active.motivationState,
        if (runtimeSettings != null) 'runtimeSettings': runtimeSettings,
      },
      'pendingResult': {'confirmed': confirmed, 'daily': encoded},
    });
  }

  @override
  Future<void> savePendingResult(PendingActivityResult result) async {
    final current = await database.loadSession();
    final active = current.active;
    if (active == null ||
        active.key != SessionKey(AppMode.daily, result.session.sessionId) ||
        active.startedAt != result.session.startedAt) {
      throw const StorageConflict('Pending identity mismatch');
    }
    final runtime = _runtimeSettings(
      active,
      _encodeConfig(result.session.config),
      result.session.config,
    );
    await database.updateSession(
      _withPending(
        active,
        result,
        runtimeSettings: active.pendingResult == null ? runtime : null,
      ),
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
    final value = copyJson(active!.pendingResult!['daily'] as JsonMap);
    (value['session'] as JsonMap)['config'] = _displayConfig(active);
    return PendingActivityResult.fromJson(value);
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
      _withPending(active, revised),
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
