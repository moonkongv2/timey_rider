import '../../navigation/mode_navigation_controller.dart';
import '../session/active_session_coordinator.dart';
import '../session/coordinated_services.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../app_mode.dart';
import '../../services/iap_purchase_client.dart';
import '../../services/vehicle_pack_purchase_controller.dart';
import '../storage/local_state_database.dart';
import '../storage/sqlite_daily_services.dart';
import '../storage/storage_models.dart';
import 'unified_avatar_image_service.dart';

/// One application-wide owner. Modes borrow projections; rewards remain in fixed facades.
class SharedAppController extends ChangeNotifier {
  SharedAppController({
    required this.openDatabase,
    required this.documentsDirectory,
    this.purchaseClientFactory,
    this.ownsDatabase = false,
    this.restoreEventTimeout = const Duration(seconds: 3),
    this.avatarWriter,
    this.createSessionCoordinator,
  });
  final Future<LocalStateDatabase> Function() openDatabase;
  final Future<Directory> Function() documentsDirectory;
  final IapPurchaseClient Function()? purchaseClientFactory;
  final bool ownsDatabase;
  final Duration restoreEventTimeout;
  final Future<void> Function(File, Uint8List)? avatarWriter;
  final ActiveSessionCoordinator Function(
    LocalStateDatabase,
    UnifiedAvatarImageService,
  )?
  createSessionCoordinator;
  LocalStateDatabase? _database;
  UnifiedAvatarImageService? _avatars;
  VehiclePackPurchaseController? _purchases;
  ActiveSessionCoordinator? _sessions;
  ModeNavigationController? navigation;
  ActiveSessionCoordinator get sessions => _sessions!;
  late final dailyProgress = CoordinatedDailyProgress(sessions);
  late final mealProgress = CoordinatedMealProgress(sessions);
  JsonMap _profile = {};
  final Map<AppMode, JsonMap> _modeSettings = {};
  bool _ready = false;
  bool _foreground = true;
  void setForeground(bool value) {
    _foreground = value;
    _sessions?.setForeground(value);
  }

  bool _disposed = false;
  Future<void>? _initialization;
  Future<void>? _closing;
  Future<void>? _commands;
  Object? error;
  bool missingAvatar = false;
  bool hasSeenOnboarding = false;
  bool hasSeenMealtimeOnboarding = false;
  bool get isReady => _ready;
  Future<void>? get pendingSettings => _commands;
  LocalStateDatabase get database => _database!;
  UnifiedAvatarImageService get avatars => _avatars!;
  VehiclePackPurchaseController get purchases => _purchases!;
  JsonMap get profile => copyJson(_profile);
  JsonMap get presentationProfile => avatars.resolveProfilePaths(_profile);
  JsonMap modeConfig(AppMode mode) => {
    ...copyJson(_modeSettings[mode]!),
    ...presentationProfile,
  };

  Future<void> initialize() => _initialization ??= _initialize().catchError((
    Object failure,
    StackTrace stack,
  ) {
    error = failure;
    _initialization = null;
    _notify();
    Error.throwWithStackTrace(failure, stack);
  });
  Future<void> _initialize() async {
    _database ??= await openDatabase();
    if (_disposed) return;
    _avatars ??= UnifiedAvatarImageService(
      await documentsDirectory(),
      writeImage: avatarWriter,
    );
    await _reloadProfile();
    _modeSettings[AppMode.daily] = Map<String, Object?>.from(
      (await database.daily.load()).payload['settings'] as Map,
    );
    final mealtime = await database.mealtime.load();
    _modeSettings[AppMode.mealtime] = Map<String, Object?>.from(
      mealtime.payload['settings'] as Map,
    );
    hasSeenMealtimeOnboarding = mealtime.payload['onboardingSeen'] as bool;
    if (_disposed) return;
    if (_purchases == null) {
      _purchases = VehiclePackPurchaseController(
        purchaseClient: purchaseClientFactory?.call() ?? InAppPurchaseClient(),
        entitlementStore: SqlitePurchaseEntitlementStore(database.shared),
        restoreEventTimeout: restoreEventTimeout,
      );
      _purchases!.addListener(_notify);
    }
    await purchases.loadCachedEntitlement();
    if (_disposed) return;
    _sessions ??=
        createSessionCoordinator?.call(database, avatars) ??
        ActiveSessionCoordinator(database, avatars: avatars);
    sessions.setForeground(_foreground);
    await sessions.initialize();
    if (_disposed) return;
    error = null;
    _ready = true;
    _notify();
    unawaited(purchases.recoverPurchases());
  }

  Future<void> _reloadProfile() async {
    final state = await database.shared.load();
    _profile = copyJson(
      Map<String, Object?>.from(state.payload['profile'] as Map),
    );
    hasSeenOnboarding = state.payload['onboarding'] as bool;
    missingAvatar = false;
    for (final reference in avatars.references(_profile)) {
      if (!await avatars.exists(reference)) missingAvatar = true;
    }
  }

  Future<void> finishOnboarding() => _serialize(() async {
    await database.shared.saveOnboarding(true);
    hasSeenOnboarding = true;
    _notify();
  });
  Future<void> finishMealtimeOnboarding() => _serialize(() async {
    await database.mealtime.saveOnboardingSeen(true);
    hasSeenMealtimeOnboarding = true;
    _notify();
  });
  Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = (_commands ?? Future<void>.value()).then((_) async {
      if (_disposed) throw StateError('Shared owner disposed');
      return operation();
    });
    late final Future<void> tail;
    void finish() {
      if (identical(_commands, tail)) _commands = null;
    }

    tail = next.then<void>(
      (_) => finish(),
      onError: (Object _, StackTrace __) {
        finish();
      },
    );
    _commands = tail;
    return next;
  }

  JsonMap _delta(JsonMap next, JsonMap baseline) {
    final changes = <String, Object?>{};
    for (final key in profileFields) {
      if (!next.containsKey(key)) continue;
      if (key == 'customAvatarsByVehicle') {
        final before = baseline[key] as Map? ?? {};
        final after = next[key] as Map? ?? {};
        final changed = <String, Object?>{};
        for (final vehicle in {...before.keys, ...after.keys}) {
          if (!sameJson(before[vehicle], after[vehicle])) {
            changed[vehicle as String] = after[vehicle];
          }
        }
        if (changed.isNotEmpty) changes[key] = changed;
      } else if (!sameJson(next[key], baseline[key])) {
        changes[key] = next[key];
      }
    }
    return changes;
  }

  Future<void> saveProfile(JsonMap next, {required JsonMap baseline}) async {
    await initialize();
    final encoded = avatars.encodeProfilePaths(next);
    final before = avatars.encodeProfilePaths(baseline);
    await _serialize(() async {
      try {
        final delta = _delta(encoded, before);
        await avatars.verifyNewReferences(delta, _profile);
        await database.shared.patchProfile(delta);
        await _reloadProfile();
        error = null;
        _notify();
      } catch (failure) {
        error = failure;
        _notify();
        rethrow;
      }
    });
  }

  Future<void> saveModeConfig(
    AppMode mode,
    JsonMap next, {
    required JsonMap baseline,
  }) async {
    await initialize();
    final encoded = avatars.encodeProfilePaths(next);
    final before = avatars.encodeProfilePaths(baseline);
    await _serialize(() async {
      try {
        final delta = _delta(encoded, before);
        await avatars.verifyNewReferences(delta, _profile);
        final merged = {
          ...encoded,
          ..._modeSettings[mode]!,
          for (final entry in encoded.entries)
            if (!profileFields.contains(entry.key) &&
                !sameJson(entry.value, before[entry.key]))
              entry.key: entry.value,
        };
        if (mode == AppMode.daily) {
          await database.shared.saveDailyConfig(merged, profileChanges: delta);
        } else {
          await database.shared.saveMealtimeConfig(
            merged,
            profileChanges: delta,
          );
        }
        _modeSettings[mode] = {
          for (final entry in merged.entries)
            if (!profileFields.contains(entry.key)) entry.key: entry.value,
        };
        await _reloadProfile();
        error = null;
        _notify();
      } catch (failure) {
        error = failure;
        _notify();
        rethrow;
      }
    });
  }

  Future<void> saveModeAudioSetting(
    AppMode mode,
    String key,
    bool value, {
    required SessionKey? sessionKey,
  }) {
    if (_disposed) return Future.error(StateError('Shared owner disposed'));
    // Ready screens enqueue before a subsequent navigation can read the tail.
    if (!_ready) {
      return initialize().then(
        (_) => saveModeAudioSetting(mode, key, value, sessionKey: sessionKey),
      );
    }
    return _serialize(() async {
      var committed = false;
      try {
        await sessions.command(() async {
          await database.shared.saveModeAudioSetting(
            mode,
            key,
            value,
            sessionKey: sessionKey,
          );
          _modeSettings[mode]![key] = value;
          error = null;
          committed = true;
        }, refreshClock: true);
      } catch (failure) {
        // The coordinator already handles a failed session reload. A committed
        // edit remains authoritative even when that reload fails.
        if (!committed) {
          error = failure;
          rethrow;
        }
      } finally {
        _notify();
      }
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> close() {
    if (!_disposed) dispose();
    return _closing!;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _purchases?.removeListener(_notify);
    _purchases?.dispose();
    super.dispose();
    _closing = () async {
      try {
        await _initialization;
      } catch (_) {
        /* Initialization error already exposed. */
      }
      await _commands;
      await _purchases?.pendingUpdates;
      await _sessions?.close();
      if (ownsDatabase) await _database?.close();
    }();
  }
}
