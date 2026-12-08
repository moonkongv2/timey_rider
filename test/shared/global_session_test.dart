import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/services/active_meal_timer_session_store.dart';
import 'package:timey_rider/features/mealtime/services/local_settings_service.dart'
    as meal;
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import '../support/global_session_scenarios.dart';
import '../support/unified_storage_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  globalSessionScenarios(databaseFactoryFfi);

  test(
    'v1 audio keys inherit, and both modes save explicit choices after restore',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'timey-audio-v1-',
      );
      final path = '${directory.path}/session.db';
      final factory = databaseFactoryFfi;
      var database = await LocalStateDatabase.open(
        path: path,
        factory: factory,
      );
      addTearDown(() async {
        await database.close();
        await directory.delete(recursive: true);
      });
      final saved = dailyResult('legacy-completed');
      final pending = dailyResult('legacy-pending');
      await prepareDaily(database, saved);
      await SqliteDailyServices(database).progress.recordActivityResult(
        saved,
        vehicleId: ActivityTimerConfig.defaults().vehicleId,
      );
      await prepareDaily(database, pending);
      await database.close();

      JsonMap legacyAudio(Map raw, {bool soundEnabled = false}) => {
        for (final entry in raw.entries)
          if (!independentAudioSettingKeys.contains(entry.key))
            entry.key as String: entry.value,
        'soundEnabled': soundEnabled,
      };

      final raw = await factory.openDatabase(path);
      for (final scope in ['daily', 'mealtime', 'session']) {
        final row = (await raw.query(
          'app_state',
          where: 'scope = ?',
          whereArgs: [scope],
        )).single;
        final payload = jsonDecode(row['payload_json'] as String) as Map;
        if (scope == 'session') {
          final active = payload['active'] as Map;
          active['config'] = legacyAudio(active['config'] as Map);
          (active['motivationState'] as Map).remove('runtimeSettings');
          final snapshot = active['pendingResult']['daily']['session'] as Map;
          snapshot['config'] = legacyAudio(snapshot['config'] as Map);
        } else {
          payload['settings'] = legacyAudio(payload['settings'] as Map);
        }
        await raw.update(
          'app_state',
          {'payload_json': jsonEncode(payload)},
          where: 'scope = ?',
          whereArgs: [scope],
        );
      }
      final outcome = (await raw.query('session_outcomes')).single;
      await raw.update('session_outcomes', {
        'config_json': jsonEncode(
          legacyAudio(jsonDecode(outcome['config_json'] as String) as Map),
        ),
      });
      await raw.close();

      database = await LocalStateDatabase.open(path: path, factory: factory);
      final daily = SqliteDailyServices(database);
      final mealtime = meal.LocalSettingsService(database.mealtime);
      final legacyDaily = await daily.settings.loadConfig();
      final legacyMeal = await mealtime.loadConfig();
      expect(
        [
          legacyDaily.soundEnabled,
          legacyDaily.bgmEnabled,
          legacyDaily.endAlarmEnabled,
        ],
        [false, false, false],
      );
      expect(
        [
          legacyMeal.soundEnabled,
          legacyMeal.bgmEnabled,
          legacyMeal.endAlarmEnabled,
        ],
        [false, false, false],
      );
      final restoredPending = (await daily.activeSessions.loadPendingResult())!;
      expect(restoredPending.session.config.endAlarmEnabled, isFalse);
      expect(restoredPending.session.config.rideMuted, isFalse);
      expect(
        (await database.daily.outcome(saved.sessionId!))?.status,
        OutcomeStatus.completed,
      );
      final pendingKey = SessionKey(AppMode.daily, pending.sessionId!);
      await database.setRideMuted(pendingKey, true);
      final mutedPending = (await daily.activeSessions.loadPendingResult())!;
      expect(mutedPending.session.config.rideMuted, isTrue);
      await daily.progress.recordActivityResult(
        pending,
        vehicleId: legacyDaily.vehicleId,
      );
      final mutedOutcome = (await database.daily.outcome(
        pendingKey.sessionId,
      ))!;
      expect(mutedOutcome.presentationConfig['rideMuted'], isTrue);
      await database.setRideMuted(pendingKey, false);
      final resumedOutcome = (await database.daily.outcome(
        pendingKey.sessionId,
      ))!;
      expect(resumedOutcome.config, mutedOutcome.config);
      expect(resumedOutcome.presentationConfig['rideMuted'], isFalse);

      final nextDaily = legacyDaily.copyWith(endAlarmEnabled: true);
      final nextMeal = legacyMeal.copyWith(bgmEnabled: true);
      await daily.settings.saveConfig(nextDaily);
      await mealtime.saveConfig(nextMeal);
      expect((await daily.settings.loadConfig()).endAlarmEnabled, isTrue);
      expect((await mealtime.loadConfig()).bgmEnabled, isTrue);

      for (final mode in AppMode.values) {
        final config = mode == AppMode.daily
            ? ActiveActivityTimerSession.encodeConfig(nextDaily)
            : await mealConfig(database);
        final previous = await database.loadSession();
        final key = SessionKey(mode, 'audio-${mode.name}');
        await database.startSession(
          SessionEnvelope(
            key: key,
            phase: SessionPhase.arrived,
            config: config,
            startedAt: unifiedTestStart,
          ),
          expectedRevision: previous.revision,
        );
        if (mode == AppMode.daily) {
          final session = (await daily.activeSessions.load())!;
          await daily.activeSessions.save(
            session.copyWith(
              config: session.config.copyWith(
                rideMuted: true,
                bgmYielded: true,
              ),
            ),
          );
          final resumed = (await daily.activeSessions.load())!.config;
          expect(
            [
              resumed.bgmEnabled,
              resumed.endAlarmEnabled,
              resumed.rideMuted,
              resumed.bgmYielded,
            ],
            [false, true, true, true],
          );
        } else {
          final store = ActiveMealTimerSessionStore(database);
          final session = (await store.load())!;
          await store.save(
            session.copyWith(
              config: session.config.copyWith(
                rideMuted: true,
                bgmYielded: true,
              ),
            ),
          );
          final resumed = (await store.load())!.config;
          expect(
            [
              resumed.bgmEnabled,
              resumed.endAlarmEnabled,
              resumed.rideMuted,
              resumed.bgmYielded,
            ],
            [true, false, true, true],
          );
        }
        final restored = await database.loadSession();
        expect(
          (restored.active!.motivationState['runtimeSettings']
              as Map)['rideMuted'],
          isTrue,
        );
        await database.cancelSession(key, expectedRevision: restored.revision);
      }
    },
  );

  test(
    'CD-06 failed recovery reload preserves the error and detects arrival',
    () async {
      final directory = await Directory.systemTemp.createTemp('timey-reload-');
      final factory = _FaultingFactory();
      final database = await LocalStateDatabase.open(
        path: '${directory.path}/session.db',
        factory: factory,
      );
      var now = DateTime.utc(2026, 11, 15);
      final owner = ActiveSessionCoordinator(
        database,
        now: () => now,
        audio: const NoopTimerAudioService(),
      );
      addTearDown(() async {
        await owner.close();
        await database.close();
        await directory.delete(recursive: true);
      });
      final handle = await owner.prepare(
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(
          ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 3),
          ),
        ),
      );
      final generation = handle.attach();
      await owner.begin(handle, generation);
      handle.detach(generation);

      final firstError = StateError('original command failed');
      factory.nextFailure = StateError('recovery read failed');
      final reported = await owner
          .command<void>(() async {
            throw firstError;
          })
          .then<Object?>((_) => null, onError: (Object error) => error);
      expect(factory.nextFailure, isNull);
      expect(owner.needsUnscopedRecovery, isTrue);

      now = now.add(const Duration(minutes: 4));
      owner.refreshFromClock();
      await owner.pendingCommands;
      expect(reported, same(firstError));
      expect(owner.needsUnscopedRecovery, isFalse);
      expect(
        (await database.loadSession()).active?.phase,
        SessionPhase.arrived,
      );
    },
  );
}

class _FaultingFactory implements DatabaseFactory {
  Object? nextFailure;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async => _FaultingDatabase(
    await databaseFactoryFfi.openDatabase(path, options: options),
    this,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Only openDatabase is used');
}

class _FaultingDatabase implements Database {
  _FaultingDatabase(this.delegate, this.factory);

  final Database delegate;
  final _FaultingFactory factory;

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    final failure = factory.nextFailure;
    factory.nextFailure = null;
    if (failure != null) throw failure;
    return delegate.transaction(action, exclusive: exclusive);
  }

  @override
  Future<void> close() => delegate.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Only transaction and close are used');
}
