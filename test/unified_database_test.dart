import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_completion_status.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/activity_timer_preset.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/models/purchase_entitlement.dart';
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';

import 'support/unified_storage_fixtures.dart';
import 'support/page_limited_database_factory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory directory;
  late String path;
  late LocalStateDatabase db;
  Future<LocalStateDatabase> open() =>
      LocalStateDatabase.open(path: path, factory: databaseFactoryFfi);
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'mealHistory': ['legacy'],
      'childName': 'old',
      'activityHistory': ['legacy'],
      'purchase.vehiclePackUnlocked': true,
    });
    directory = await Directory.systemTemp.createTemp('timey-p2-');
    path = '${directory.path}/timey_unified.db';
    db = await open();
  });
  tearDown(() async {
    await db.close();
    await directory.delete(recursive: true);
  });

  test(
    'two-table schema, clean defaults and original preferences ignored',
    () async {
      final raw = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      final tables = await raw.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
      );
      expect(tables.map((e) => e['name']), ['app_state', 'session_outcomes']);
      expect(
        (await raw.rawQuery(
          'SELECT COUNT(*) FROM app_state',
        )).single.values.single,
        4,
      );
      expect(
        (await raw.rawQuery('PRAGMA journal_mode')).single.values.single,
        'delete',
      );
      expect(
        (await raw.rawQuery('PRAGMA synchronous')).single.values.single,
        2,
      );
      await raw.close();
      final services = SqliteDailyServices(db);
      expect((await services.settings.loadConfig()).childName, '');
      expect((await services.entitlement.load()).vehiclePackUnlocked, isFalse);
      expect((await services.progress.loadSnapshot()).history, isEmpty);
      expect((await services.savedPresets.load()).map((e) => e.activityId), [
        'brushing',
        'play',
      ]);
      expect(
        (await SharedPreferences.getInstance()).getString('childName'),
        'old',
      );
    },
  );

  test(
    'U08 repeated open100 preserves empty presets and newly saved settings',
    () async {
      final s = SqliteDailyServices(db);
      await s.savedPresets.clear();
      await s.settings.saveConfig(
        ActivityTimerConfig.defaults().copyWith(
          childName: 'new',
          soundEnabled: false,
        ),
      );
      for (var i = 0; i < 100; i++) {
        await db.close();
        db = await open();
      }
      expect(await SqliteDailyServices(db).savedPresets.load(), isEmpty);
      expect(
        (await SqliteDailyServices(db).settings.loadConfig()).childName,
        'new',
      );
      expect(
        (await SqliteDailyServices(db).settings.loadConfig()).soundEnabled,
        isFalse,
      );
    },
  );

  test(
    'U03/U04 fixed mode facades isolate all state and allow same raw ID',
    () async {
      final mealBefore = await db.mealtime.load();
      await prepareDaily(db, dailyResult('same'));
      await SqliteDailyServices(db).progress.recordActivityResult(
        dailyResult('same'),
        vehicleId: 'motorcycle',
      );
      expect((await db.mealtime.load()).payload, mealBefore.payload);
      expect((await db.mealtime.load()).revision, mealBefore.revision);
      final dailyBefore = await db.daily.load();
      await prepareMeal(db, 'same');
      final revision = (await db.loadSession()).revision;
      await db.mealtime.commitCompletion(
        sessionId: 'same',
        expectedSessionRevision: revision,
        calculate: mealCompletionFixture,
      );
      expect((await db.daily.load()).payload, dailyBefore.payload);
      expect((await db.daily.load()).revision, dailyBefore.revision);
      expect((await db.daily.outcome('same'))!.status, OutcomeStatus.completed);
      expect(
        (await db.mealtime.outcome('same'))!.status,
        OutcomeStatus.completed,
      );
      await db.mealtime.deleteHistory('same', deleteLinkedRewards: true);
      expect(
        (await SqliteDailyServices(
          db,
        ).progress.loadSnapshot()).inventory.single.count,
        1,
      );
    },
  );

  test(
    'Mealtime settings and onboarding writes leave Daily/shared unchanged',
    () async {
      final daily = await db.daily.load();
      final shared = await db.shared.load();
      final settings = Map<String, Object?>.from(
        (await db.mealtime.load()).payload['settings'] as Map,
      )..['soundEnabled'] = false;
      await db.mealtime.saveSettings(settings);
      await db.mealtime.saveOnboardingSeen(true);
      expect((await db.daily.load()).payload, daily.payload);
      expect((await db.shared.load()).payload, shared.payload);
      await db.close();
      db = await open();
      expect(
        ((await db.mealtime.load()).payload['settings'] as Map)['soundEnabled'],
        isFalse,
      );
      expect((await db.mealtime.load()).payload['onboardingSeen'], isTrue);
    },
  );

  test(
    'U05 completion100 callbacks returns original outcome and awards once',
    () async {
      final result = dailyResult('duplicate');
      await prepareDaily(db, result);
      final service = SqliteDailyServices(db).progress;
      final values = await Future.wait(
        List.generate(
          100,
          (_) => service.recordActivityResult(result, vehicleId: 'motorcycle'),
        ),
      );
      expect(values.map((e) => jsonEncode(e.entry.toJson())).toSet().length, 1);
      expect(
        values.every(
          (e) => e.entry.id == 'duplicate' && e.inventory.single.count == 1,
        ),
        isTrue,
      );
      expect((await service.loadSnapshot()).history.length, 1);
      expect((await service.loadSnapshot()).inventory.single.count, 1);
      expect((await db.loadSession()).active, isNull);
      expect((await db.daily.unacknowledgedOutcomes()).length, 1);
      await db.close();
      db = await open();
      final again = await SqliteDailyServices(
        db,
      ).progress.recordActivityResult(result, vehicleId: 'motorcycle');
      expect(again.entry.id, 'duplicate');
      await db.daily.acknowledge('duplicate', unifiedTestStart);
      await db.daily.acknowledge(
        'duplicate',
        unifiedTestStart.add(const Duration(days: 1)),
      );
      expect(
        (await db.daily.outcome('duplicate'))!.acknowledgedAt,
        unifiedTestStart,
      );
      expect(await db.daily.unacknowledgedOutcomes(), isEmpty);
    },
  );

  for (final stage in [
    'completionProgress',
    'completionOutcome',
    'completionSession',
  ]) {
    test('U09 rollback after $stage and retry', () async {
      final result = dailyResult(stage);
      await prepareDaily(db, result);
      final before = await db.daily.load();
      db.onTransactionStage = (s) {
        if (s == stage) throw StateError('injected:$s');
      };
      await expectLater(
        SqliteDailyServices(
          db,
        ).progress.recordActivityResult(result, vehicleId: 'motorcycle'),
        throwsStateError,
      );
      expect((await db.daily.load()).payload, before.payload);
      expect((await db.daily.load()).revision, before.revision);
      expect(await db.daily.outcome(stage), isNull);
      expect((await db.loadSession()).active!.key.sessionId, stage);
      await db.close();
      db = await open();
      await SqliteDailyServices(
        db,
      ).progress.recordActivityResult(result, vehicleId: 'motorcycle');
      expect(
        (await SqliteDailyServices(
          db,
        ).progress.loadSnapshot()).inventory.single.count,
        1,
      );
    });
  }

  for (final linked in [true, false]) {
    test(
      'U06 delete linked=$linked is atomic, idempotent and blocks replay',
      () async {
        final result = dailyResult('delete');
        await prepareDaily(db, result);
        final service = SqliteDailyServices(db).progress;
        await service.recordActivityResult(result, vehicleId: 'motorcycle');
        final before = await db.daily.load();
        db.onTransactionStage = (s) {
          if (s == 'deleteOutcome') throw StateError('delete failure');
        };
        await expectLater(
          service.deleteActivityHistoryEntry(
            'delete',
            deleteLinkedRewards: linked,
          ),
          throwsStateError,
        );
        expect((await db.daily.load()).payload, before.payload);
        expect(
          (await db.daily.outcome('delete'))!.status,
          OutcomeStatus.completed,
        );
        db.onTransactionStage = null;
        expect(
          await service.deleteActivityHistoryEntry(
            'delete',
            deleteLinkedRewards: linked,
          ),
          isTrue,
        );
        expect(
          await service.deleteActivityHistoryEntry(
            'delete',
            deleteLinkedRewards: linked,
          ),
          isFalse,
        );
        final outcome = (await db.daily.outcome('delete'))!;
        expect(outcome.status, OutcomeStatus.deleted);
        expect(outcome.result, isNull);
        expect(outcome.config, isNull);
        expect((await service.loadSnapshot()).history, isEmpty);
        expect((await service.loadSnapshot()).inventory.isEmpty, linked);
        await expectLater(
          service.recordActivityResult(result, vehicleId: 'motorcycle'),
          throwsA(isA<StorageConflict>()),
        );
      },
    );
  }

  test(
    'U06 concurrent repeated deletion/completion never resurrects rewards',
    () async {
      final result = dailyResult('race');
      await prepareDaily(db, result);
      final service = SqliteDailyServices(db).progress;
      await service.recordActivityResult(result, vehicleId: 'motorcycle');
      await Future.wait(
        List.generate(30, (i) async {
          if (i.isEven) {
            await service.deleteActivityHistoryEntry(
              'race',
              deleteLinkedRewards: true,
            );
          } else {
            try {
              await service.recordActivityResult(
                result,
                vehicleId: 'motorcycle',
              );
            } on StorageConflict {
              /* deleted wins */
            }
          }
        }),
      );
      expect((await db.daily.outcome('race'))!.status, OutcomeStatus.deleted);
      expect((await service.loadSnapshot()).inventory, isEmpty);
    },
  );

  test(
    'U07 goals2, completion fills both, atomic earned→used and linked deletion',
    () async {
      final service = SqliteDailyServices(db).progress;
      await service.createRewardGoal(
        requiredStickerCount: 1,
        rewardText: 'one',
        goalId: 'a',
      );
      await service.createRewardGoal(
        requiredStickerCount: 1,
        rewardText: 'two',
        goalId: 'b',
      );
      await expectLater(
        service.createRewardGoal(requiredStickerCount: 2, rewardText: 'three'),
        throwsStateError,
      );
      await prepareDaily(db, dailyResult('goal'));
      await service.recordActivityResult(
        dailyResult('goal'),
        vehicleId: 'motorcycle',
      );
      expect((await service.loadSnapshot()).earnedRewardGoals.length, 2);
      db.onTransactionStage = (s) {
        if (s == 'goals') throw StateError('use goal failure');
      };
      await expectLater(
        service.useEarnedRewardGoal(goalId: 'a'),
        throwsStateError,
      );
      expect((await service.loadSnapshot()).earnedRewardGoals.length, 2);
      expect((await service.loadSnapshot()).usedRewardGoals, isEmpty);
      db.onTransactionStage = null;
      final first = await service.useEarnedRewardGoal(goalId: 'a');
      final repeated = await service.useEarnedRewardGoal(goalId: 'a');
      expect(repeated!.usedAt, first!.usedAt);
      await service.deleteActivityHistoryEntry(
        'goal',
        deleteLinkedRewards: true,
      );
      final p = await service.loadSnapshot();
      expect(p.usedRewardGoals.single.filledCount, 1);
      expect(p.activeRewardGoals.single.id, 'b');
      expect(p.activeRewardGoals.single.filledSlots, isEmpty);
      expect(p.earnedRewardGoals, isEmpty);
    },
  );

  test('stable goal create ID deduplicates retry', () async {
    final service = SqliteDailyServices(db).progress;
    await Future.wait(
      List.generate(
        20,
        (_) => service.createRewardGoal(
          goalId: 'stable',
          requiredStickerCount: 2,
          rewardText: 'gift',
        ),
      ),
    );
    expect((await service.loadActiveRewardGoals()).length, 1);
    await expectLater(
      service.createRewardGoal(
        goalId: 'stable',
        requiredStickerCount: 3,
        rewardText: 'other',
      ),
      throwsA(isA<StorageConflict>()),
    );
  });

  test(
    'U17 concurrent profile/entitlement/config updates preserve independent fields',
    () async {
      final services = SqliteDailyServices(db);
      final beforeMeal = await db.mealtime.load();
      final entitlement = PurchaseEntitlement(
        vehiclePackUnlocked: true,
        updatedAt: unifiedTestStart,
        source: PurchaseEntitlementSource.storeRestore,
      );
      await Future.wait([
        services.settings.saveConfig(
          ActivityTimerConfig.defaults().copyWith(
            childName: 'new',
            soundEnabled: false,
          ),
        ),
        services.entitlement.save(entitlement),
      ]);
      expect((await services.settings.loadConfig()).childName, 'new');
      expect((await services.settings.loadConfig()).soundEnabled, isFalse);
      expect(await services.entitlement.load(), entitlement);
      expect((await db.mealtime.load()).payload, beforeMeal.payload);
      await db.close();
      db = await open();
      expect(await SqliteDailyServices(db).entitlement.load(), entitlement);
    },
  );

  for (final stage in ['configDaily', 'configShared']) {
    test('settings/profile transaction rollback after $stage', () async {
      final beforeDaily = await db.daily.load();
      final beforeShared = await db.shared.load();
      db.onTransactionStage = (s) {
        if (s == stage) throw StateError('config failure');
      };
      await expectLater(
        SqliteDailyServices(db).settings.saveConfig(
          ActivityTimerConfig.defaults().copyWith(
            childName: 'lost',
            soundEnabled: false,
          ),
        ),
        throwsStateError,
      );
      expect((await db.daily.load()).payload, beforeDaily.payload);
      expect((await db.shared.load()).payload, beforeShared.payload);
    });
  }

  test('U18 preset max5/favorite3/concurrent saves and empty reopen', () async {
    final service = SqliteDailyServices(db).savedPresets;
    await service.clear();
    await Future.wait(
      List.generate(
        6,
        (i) => service.save(
          ActivityTimerPreset(
            activityId: 'custom',
            duration: Duration(minutes: i + 1),
            markerMode: ActivityMarkerMode.off,
            updatedAt: unifiedTestStart,
          ),
        ),
      ),
    );
    expect((await service.load()).length, 5);
    for (var i = 0; i < 3; i++) {
      expect((await service.toggleFavoriteAt(i)).didUpdate, isTrue);
    }
    expect((await service.toggleFavoriteAt(3)).isLimitReached, isTrue);
    final before = await service.load();
    db.onTransactionStage = (s) {
      if (s == 'presets') throw StateError('preset failure');
    };
    await expectLater(service.removeAt(0), throwsStateError);
    expect(
      (await service.load()).map((e) => e.toJson()),
      before.map((e) => e.toJson()),
    );
    db.onTransactionStage = null;
    await service.clear();
    await db.close();
    db = await open();
    expect(await SqliteDailyServices(db).savedPresets.load(), isEmpty);
  });

  test(
    'U10/U11 paused48h preserved and stale clear cannot remove replacement',
    () async {
      final adapter = SqliteDailyServices(db).activeSessions;
      final session = ActiveActivityTimerSession(
        sessionId: 'pause',
        startedAt: unifiedTestStart.subtract(const Duration(days: 2)),
        config: ActivityTimerConfig.defaults(),
        state: ActiveActivityTimerSessionState.paused,
        pausedAt: unifiedTestStart,
        totalPausedDuration: const Duration(minutes: 4),
      );
      await adapter.save(session);
      await adapter.load();
      final before = await db.loadSession();
      final next = SessionEnvelope(
        key: const SessionKey(AppMode.mealtime, 'next'),
        phase: SessionPhase.running,
        config: await mealConfig(db),
        startedAt: unifiedTestStart,
      );
      await db.replaceActiveSession(
        before.active!.key,
        next,
        expectedRevision: before.revision,
      );
      await adapter.clear(); // Repeated cancellation is an idempotent no-op.
      expect((await db.loadSession()).active!.key, next.key);
      await db.close();
      db = await open();
      expect((await db.loadSession()).active!.key, next.key);
    },
  );

  test('concurrent start20 admits exactly one active session', () async {
    final snapshot = await db.loadSession();
    final accepted = await Future.wait(
      List.generate(20, (i) async {
        try {
          await db.startSession(
            SessionEnvelope(
              key: SessionKey(AppMode.daily, 'start$i'),
              phase: SessionPhase.running,
              config: ActiveActivityTimerSession.encodeConfig(
                ActivityTimerConfig.defaults(),
              ),
              startedAt: unifiedTestStart,
            ),
            expectedRevision: snapshot.revision,
          );
          return true;
        } on StorageConflict {
          return false;
        }
      }),
    );
    expect(accepted.where((e) => e).length, 1);
  });

  test('U15 cancel+start rollback retains old active', () async {
    final session = SessionEnvelope(
      key: const SessionKey(AppMode.daily, 'old'),
      phase: SessionPhase.running,
      config: ActiveActivityTimerSession.encodeConfig(
        ActivityTimerConfig.defaults(),
      ),
      startedAt: unifiedTestStart,
    );
    await db.startSession(session, expectedRevision: 0);
    final before = await db.loadSession();
    db.onTransactionStage = (s) {
      if (s == 'replacement') throw StateError('replace failure');
    };
    await expectLater(
      db.replaceActiveSession(
        session.key,
        SessionEnvelope(
          key: const SessionKey(AppMode.mealtime, 'new'),
          phase: SessionPhase.running,
          config: await mealConfig(db),
          startedAt: session.startedAt,
        ),
        expectedRevision: before.revision,
      ),
      throwsStateError,
    );
    expect((await db.loadSession()).active!.key, session.key);
    expect(await db.daily.outcome('old'), isNull);
  });

  test(
    'U16 unconfirmed pending cannot award, choice survives reopen',
    () async {
      final result = dailyResult('choice', receiveSticker: null);
      await prepareDaily(db, result);
      await expectLater(
        SqliteDailyServices(
          db,
        ).progress.recordActivityResult(result, vehicleId: 'motorcycle'),
        throwsA(isA<StorageConflict>()),
      );
      await db.close();
      db = await open();
      final services = SqliteDailyServices(db);
      expect(
        (await services.activeSessions.loadPendingResult())!
            .result
            .receiveSticker,
        isNull,
      );
      final chosen = result.copyWith(receiveSticker: false);
      expect(
        await services.activeSessions.updatePendingResultIfSessionMatches(
          'choice',
          chosen,
        ),
        isTrue,
      );
      await services.progress.recordActivityResult(
        chosen,
        vehicleId: 'motorcycle',
      );
      expect((await services.progress.loadSnapshot()).inventory, isEmpty);
      expect(
        (await db.daily.unacknowledgedOutcomes()).single.key.sessionId,
        'choice',
      );
    },
  );

  test(
    'confirmed pending intent is immutable and old timers survive48h reopen',
    () async {
      final result = dailyResult('fixed');
      await prepareDaily(db, result);
      await db.close();
      db = await open();
      final service = SqliteDailyServices(db);
      await expectLater(
        service.activeSessions.updatePendingResultIfSessionMatches(
          'fixed',
          result.copyWith(receiveSticker: false),
        ),
        throwsA(isA<StorageConflict>()),
      );
      expect(
        (await service.activeSessions.loadPendingResult())!
            .result
            .receiveSticker,
        isTrue,
      );
      await service.progress.recordActivityResult(
        result,
        vehicleId: 'motorcycle',
      );
      final old = ActiveActivityTimerSession(
        sessionId: 'old-paused',
        startedAt: unifiedTestStart.subtract(const Duration(days: 2)),
        config: ActivityTimerConfig.defaults(),
        state: ActiveActivityTimerSessionState.paused,
        pausedAt: unifiedTestStart,
        totalPausedDuration: const Duration(minutes: 7),
      );
      await service.activeSessions
          .load(); // Observe the new revision before starting again.
      await service.activeSessions.save(old);
      await db.close();
      db = await open();
      final recovered = (await SqliteDailyServices(db).activeSessions.load())!;
      expect(recovered.startedAt, old.startedAt);
      expect(recovered.state, old.state);
      expect(recovered.totalPausedDuration, old.totalPausedDuration);
      expect(recovered.pausedAt, old.pausedAt);
    },
  );

  for (final receiveSticker in [true, false]) {
    test('CD-01 runtime overlay survives reopening and atomic recovery '
        'with sticker choice $receiveSticker', () async {
      var services = SqliteDailyServices(db);
      final result = dailyResult('runtime-choice', receiveSticker: null);
      final session = ActiveActivityTimerSession(
        sessionId: result.sessionId!,
        startedAt: result.startedAt,
        config: ActivityTimerConfig.defaults().copyWith(
          activityId: result.activityId,
          duration: result.targetDuration,
          soundEnabled: true,
          motivationVideoEnabled: false,
          motivationVideoUseCustomInterval: false,
        ),
        state: ActiveActivityTimerSessionState.running,
      );
      await services.activeSessions.save(session);
      final original = (await db.loadSession()).active!.config;
      final runtime = session.config.copyWith(
        soundEnabled: false,
        motivationVideoEnabled: true,
        motivationVideoUseCustomInterval: true,
        motivationVideoInterval: const Duration(minutes: 2),
      );
      await services.activeSessions.save(
        session.copyWith(
          config: runtime,
          shownMotivationMilestones: {1},
          motivationScheduleStartedAt: const Duration(seconds: 20),
        ),
      );
      final running = (await db.loadSession()).active!;
      final pending = PendingActivityResult(
        session: session.copyWith(
          config: runtime,
          state: ActiveActivityTimerSessionState.arrived,
        ),
        result: result,
      );

      await expectLater(
        services.activeSessions.savePendingResult(
          PendingActivityResult(
            session: pending.session.copyWith(
              config: runtime.copyWith(duration: const Duration(minutes: 8)),
            ),
            result: result,
          ),
        ),
        throwsA(isA<StorageConflict>()),
      );
      db.onTransactionStage = (stage) {
        if (stage == 'session') throw StateError('pending write rolled back');
      };
      await expectLater(
        services.activeSessions.savePendingResult(pending),
        throwsStateError,
      );
      expect((await db.loadSession()).active!.toJson(), running.toJson());
      db.onTransactionStage = null;
      await services.activeSessions.savePendingResult(pending);
      await db.close();
      db = await open();
      services = SqliteDailyServices(db);

      Future<void> expectStoredPending(bool? choice) async {
        final active = (await db.loadSession()).active!;
        final stored = active.pendingResult!['daily'] as Map;
        expect(active.config, original);
        expect((stored['session'] as Map)['config'], original);
        expect(active.motivationState, running.motivationState);
        expect(active.pendingResult!['confirmed'], choice != null);
        expect(
          active.phase,
          choice == null
              ? SessionPhase.awaitingStickerChoice
              : SessionPhase.committing,
        );
        final decoded = (await services.activeSessions.loadPendingResult())!;
        expect(decoded.result.receiveSticker, choice);
        expect(
          ActiveActivityTimerSession.encodeConfig(decoded.session.config),
          ActiveActivityTimerSession.encodeConfig(runtime),
        );
      }

      await expectStoredPending(null);
      final chosen = result.copyWith(receiveSticker: receiveSticker);
      expect(
        await services.activeSessions.updatePendingResultIfSessionMatches(
          session.sessionId,
          chosen,
        ),
        isTrue,
      );
      await expectStoredPending(receiveSticker);
      await expectLater(
        services.activeSessions.updatePendingResultIfSessionMatches(
          session.sessionId,
          chosen.copyWith(receiveSticker: !receiveSticker),
        ),
        throwsA(isA<StorageConflict>()),
      );
      db.onTransactionStage = (stage) {
        if (stage == 'completionOutcome') {
          throw StateError('completion rolled back');
        }
      };
      await expectLater(
        services.progress.recordActivityResult(
          chosen,
          vehicleId: session.config.vehicleId,
        ),
        throwsStateError,
      );
      expect(await db.daily.outcome(session.sessionId), isNull);
      final rolledBack = await services.progress.loadSnapshot();
      expect(rolledBack.history, isEmpty);
      expect(rolledBack.inventory, isEmpty);
      await expectStoredPending(receiveSticker);

      await db.close();
      db = await open();
      services = SqliteDailyServices(db);
      await expectStoredPending(receiveSticker);
      final owner = ActiveSessionCoordinator(
        db,
        audio: const NoopTimerAudioService(),
      );
      try {
        await owner.initialize();
        await owner.retryRecovery();
      } finally {
        await owner.close();
      }
      final committed = (await db.daily.outcome(session.sessionId))!;
      expect(committed.status, OutcomeStatus.completed);
      expect(committed.config, original);
      expect((await db.loadSession()).active, isNull);
      // Replaying the original command returns the outcome without a write.
      await services.progress.recordActivityResult(
        chosen,
        vehicleId: session.config.vehicleId,
      );
      final progress = await services.progress.loadSnapshot();
      expect(progress.history.single.id, session.sessionId);
      if (receiveSticker) {
        expect(progress.inventory.single.count, 1);
      } else {
        expect(progress.inventory, isEmpty);
      }
    });
  }

  test(
    'entitlement write failure rolls back cache and leaves profile intact',
    () async {
      final before = await db.shared.load();
      db.onTransactionStage = (stage) {
        if (stage == 'shared') throw StateError('cache failure');
      };
      await expectLater(
        SqliteDailyServices(db).entitlement.save(
          const PurchaseEntitlement(vehiclePackUnlocked: true),
        ),
        throwsStateError,
      );
      expect((await db.shared.load()).payload, before.payload);
      expect(
        (await SqliteDailyServices(db).entitlement.load()).vehiclePackUnlocked,
        isFalse,
      );
    },
  );

  for (final status in [
    ActivityCompletionStatus.completedBeforeEnd,
    ActivityCompletionStatus.timeEnded,
    ActivityCompletionStatus.needsMoreTime,
  ]) {
    for (final choice in [true, false]) {
      test(
        'existing Daily reward policy fixture ${status.name}/$choice',
        () async {
          final result = dailyResult(
            'policy',
            status: status,
            receiveSticker: choice,
            activityId: status == ActivityCompletionStatus.timeEnded
                ? 'play'
                : 'brushing',
          );
          final legacy = LocalActivityProgressService();
          // Isolated current-domain fixture only; no legacy data imported into DB.
          SharedPreferences.setMockInitialValues({});
          final expected = await legacy.recordActivityResult(
            result,
            vehicleId: 'motorcycle',
          );
          await prepareDaily(db, result);
          final actual = await SqliteDailyServices(
            db,
          ).progress.recordActivityResult(result, vehicleId: 'motorcycle');
          expect(actual.entry.toJson(), expected.entry.toJson());
          expect(
            actual.inventory.map((e) => e.toJson()),
            expected.inventory.map((e) => e.toJson()),
          );
        },
      );
    }
  }

  test(
    'real SQLITE_FULL rolls back mode/outcome/session and permits retry',
    () async {
      await prepareMeal(db, 'full');
      final before = await db.mealtime.load();
      await db.close();
      db = await LocalStateDatabase.open(
        path: path,
        factory: PageLimitedDatabaseFactory(databaseFactoryFfi),
      );
      await expectLater(
        db.mealtime.commitCompletion(
          sessionId: 'full',
          expectedSessionRevision: (await db.loadSession()).revision,
          calculate: (progress, session) {
            final change = mealCompletionFixture(progress, session);
            return CompletionChange(
              progress: change.progress,
              result: {
                ...change.result,
                'quotaProbe': List.filled(1024 * 1024, 'x').join(),
              },
            );
          },
        ),
        throwsA(
          isA<DatabaseException>().having(
            (e) => e.toString().toLowerCase(),
            'SQLite full',
            contains('full'),
          ),
        ),
      );
      expect((await db.mealtime.load()).payload, before.payload);
      expect(await db.mealtime.outcome('full'), isNull);
      expect((await db.loadSession()).active!.key.sessionId, 'full');
      await db.close();
      db = await open();
      await db.mealtime.commitCompletion(
        sessionId: 'full',
        expectedSessionRevision: (await db.loadSession()).revision,
        calculate: mealCompletionFixture,
      );
      expect(
        (await db.mealtime.outcome('full'))!.status,
        OutcomeStatus.completed,
      );
    },
  );

  test(
    'shared optimistic revision rejects stale profile without losing entitlement',
    () async {
      final before = await db.shared.load();
      final changed = Map<String, Object?>.from(
        before.payload['profile'] as Map,
      )..['childName'] = 'stale';
      await SqliteDailyServices(
        db,
      ).entitlement.save(const PurchaseEntitlement(vehiclePackUnlocked: true));
      await expectLater(
        db.shared.saveProfile(changed, expectedRevision: before.revision),
        throwsA(isA<StorageConflict>()),
      );
      expect(
        (await SqliteDailyServices(db).settings.loadConfig()).childName,
        '',
      );
      expect(
        (await SqliteDailyServices(db).entitlement.load()).vehiclePackUnlocked,
        isTrue,
      );
    },
  );

  for (final mutation in [
    'malformed',
    'missing',
    'future',
    'typed',
    'enum',
    'avatar',
    'preset',
  ]) {
    test('U09 $mutation DB fails closed without reset', () async {
      await db.close();
      final raw = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      if (mutation == 'malformed') {
        await raw.update(
          'app_state',
          {'payload_json': '{"progress":'},
          where: 'scope = ?',
          whereArgs: ['daily'],
        );
      }
      if (mutation == 'missing') {
        await raw.delete('app_state', where: 'scope = ?', whereArgs: ['daily']);
      }
      if (['typed', 'enum', 'avatar', 'preset'].contains(mutation)) {
        final scope = mutation == 'avatar' ? 'shared' : 'daily';
        final row = (await raw.query(
          'app_state',
          where: 'scope = ?',
          whereArgs: [scope],
        )).single;
        final payload = jsonDecode(row['payload_json'] as String) as Map;
        if (mutation == 'typed') {
          (payload['settings'] as Map)['soundEnabled'] = 'bad';
        }
        if (mutation == 'enum') {
          (payload['settings'] as Map)['markerMode'] = 'bad';
        }
        if (mutation == 'avatar') {
          (payload['profile'] as Map)['customAvatarsByVehicle'] = {
            'bus': {'imagePath': 12},
          };
        }
        if (mutation == 'preset') {
          (payload['presets'] as Map)['saved'] = [
            {'bad': true},
          ];
        }
        await raw.update(
          'app_state',
          {'payload_json': jsonEncode(payload)},
          where: 'scope = ?',
          whereArgs: [scope],
        );
      }
      if (mutation == 'future') {
        await raw.setVersion(2);
      }
      final before = await raw.query('app_state');
      await raw.close();
      await expectLater(open(), throwsA(isA<UnifiedDataException>()));
      final check = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      expect(await check.query('app_state'), before);
      await check.close();
    });
  }
}
