import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/models/meal_completion_status.dart';
import 'package:timey_rider/features/mealtime/models/meal_session_result.dart';
import 'package:timey_rider/features/mealtime/services/active_meal_timer_session_store.dart';
import 'package:timey_rider/features/mealtime/services/local_meal_progress_service.dart';
import 'package:timey_rider/features/mealtime/services/local_settings_service.dart';
import 'unified_storage_fixtures.dart';
import 'package:timey_rider/shared/storage/sqlite_activity_progress_service.dart';

/// The same domain transactions run against FFI and native sqflite; no mocked SQL.
void mealtimeDatabaseScenarios(DatabaseFactory factory) {
  late Directory directory;
  late LocalStateDatabase db;
  late LocalMealProgressService progress;
  late ActiveMealTimerSessionStore active;
  final started = DateTime.utc(2026, 11, 14, 12);
  final config = MealTimerConfig.defaults().copyWith(
    selectedCourseIngredientIds: const ['egg', 'carrot'],
    courseIngredientIds: const ['egg', 'carrot'],
  );
  Future<void> bind() async {
    db = await LocalStateDatabase.open(
      path: '${directory.path}/meal.db',
      factory: factory,
    );
    progress = LocalMealProgressService(db);
    active = progress.activeSessions;
  }

  Future<MealSessionResult> pending(
    String id, {
    MealCompletionStatus status = MealCompletionStatus.completedBeforeArrival,
  }) async {
    final before = status == MealCompletionStatus.completedBeforeArrival;
    final elapsed = before
        ? const Duration(minutes: 2)
        : const Duration(minutes: 26);
    final result = MealSessionResult(
      sessionId: id,
      startedAt: started,
      endedAt: started.add(elapsed),
      targetDuration: config.duration,
      actualDuration: elapsed,
      completedBeforeArrival: before,
      mealCompleted: status != MealCompletionStatus.notCompleted,
      completionStatus: status,
      selectedIngredientIds: config.selectedCourseIngredientIds,
    );
    await active.load();
    await active.save(
      ActiveMealTimerSession(
        sessionId: id,
        startedAt: started,
        config: config,
        state: before
            ? ActiveMealTimerSessionState.running
            : ActiveMealTimerSessionState.arrived,
        pendingCompletion: result,
      ),
    );
    return result;
  }

  Future<void> complete(String id) async {
    final result = await pending(id);
    await progress.recordMealResult(result, vehicleId: config.vehicleId);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('timey-p3-db-');
    await bind();
  });
  tearDown(() async {
    db.onTransactionStage = null;
    await db.close();
    await directory.delete(recursive: true);
  });
  for (final status in MealCompletionStatus.values) {
    test(
      'Meal policy ${status.name}, original elapsed and automatic sticker',
      () async {
        final daily = await db.daily.load();
        final shared = await db.shared.load();
        final result = await pending('policy', status: status);
        final recorded = await progress.recordMealResult(
          result,
          vehicleId: config.vehicleId,
        );
        expect(recorded.entry.completionStatus, status);
        expect(recorded.entry.actualDuration, result.actualDuration);
        expect(recorded.entry.selectedIngredientIds, ['egg', 'carrot']);
        expect(
          recorded.awardedRewards.length,
          status == MealCompletionStatus.notCompleted ? 0 : 1,
        );
        expect((await progress.loadSnapshot()).history.length, 1);
        expect((await db.loadSession()).active, isNull);
        expect((await db.daily.load()).revision, daily.revision);
        expect((await db.daily.load()).payload, daily.payload);
        expect((await db.shared.load()).payload, shared.payload);
      },
    );
  }
  test(
    '100 concurrent duplicate callbacks return one canonical result and reward',
    () async {
      await progress.createRewardGoal(
        requiredStickerCount: 1,
        rewardText: '공원',
        goalId: 'goal',
      );
      final result = await pending('same');
      final all = await Future.wait(
        List.generate(
          100,
          (_) => progress.recordMealResult(result, vehicleId: config.vehicleId),
        ),
      );
      expect(
        all.map((e) => jsonEncode(encodeRecordedMeal(e))).toSet().length,
        1,
      );
      final value = await progress.loadSnapshot();
      expect(value.history.length, 1);
      expect(value.inventory.single.count, 1);
      expect(
        value.earnedRewardGoals.single.filledSlots.single.mealSessionId,
        'same',
      );
    },
  );
  for (final stage in [
    'completionProgress',
    'completionOutcome',
    'completionSession',
  ]) {
    test(
      'failure at $stage rolls back every write; retry once after reopening',
      () async {
        await progress.createRewardGoal(
          requiredStickerCount: 1,
          rewardText: '책',
        );
        final result = await pending('rollback');
        final old = (await db.mealtime.load()).payload;
        db.onTransactionStage = (value) {
          if (value == stage) throw StateError('injected $stage');
        };
        await expectLater(
          progress.recordMealResult(result, vehicleId: config.vehicleId),
          throwsStateError,
        );
        expect((await db.mealtime.load()).payload, old);
        expect(await db.mealtime.outcome('rollback'), isNull);
        expect(
          (await db.loadSession()).active!.pendingResult!['mealtime'],
          result.toJson(),
        );
        db.onTransactionStage = null;
        await db.close();
        await bind();
        final restored = (await active.load())!;
        await progress.recordMealResult(
          restored.pendingCompletion!,
          vehicleId: config.vehicleId,
        );
        await progress.recordMealResult(result, vehicleId: config.vehicleId);
        expect((await progress.loadSnapshot()).inventory.single.count, 1);
      },
    );
  }
  test(
    'two goals, atomic redemption, linked deletion preserves used goals and isolates Daily',
    () async {
      await progress.createRewardGoal(
        requiredStickerCount: 1,
        rewardText: '책',
        goalId: 'a',
      );
      await progress.createRewardGoal(
        requiredStickerCount: 1,
        rewardText: '놀이',
        goalId: 'b',
      );
      await complete('meal');
      db.onTransactionStage = (stage) {
        if (stage == 'goals') throw StateError('goal rollback');
      };
      await expectLater(
        progress.useEarnedRewardGoal(goalId: 'a'),
        throwsStateError,
      );
      expect((await progress.loadSnapshot()).earnedRewardGoals.length, 2);
      db.onTransactionStage = null;
      await Future.wait(
        List.generate(20, (_) => progress.useEarnedRewardGoal(goalId: 'a')),
      );
      expect((await progress.loadSnapshot()).usedRewardGoals.length, 1);
      final daily = await db.daily.load();
      db.onTransactionStage = (stage) {
        if (stage == 'deleteOutcome') throw StateError('delete rollback');
      };
      await expectLater(
        progress.deleteMealHistoryEntry('meal', deleteLinkedRewards: true),
        throwsStateError,
      );
      expect((await progress.loadSnapshot()).history.length, 1);
      db.onTransactionStage = null;
      await Future.wait(
        List.generate(
          20,
          (_) => progress.deleteMealHistoryEntry(
            'meal',
            deleteLinkedRewards: true,
          ),
        ),
      );
      final value = await progress.loadSnapshot();
      expect(value.history, isEmpty);
      expect(value.inventory, isEmpty);
      expect(
        value.usedRewardGoals.single.filledSlots.single.mealSessionId,
        'meal',
      );
      expect(value.activeRewardGoals.single.id, 'b');
      expect(value.activeRewardGoals.single.filledSlots, isEmpty);
      expect((await db.daily.load()).payload, daily.payload);
      expect(
        (await db.mealtime.outcome('meal'))!.status,
        OutcomeStatus.deleted,
      );
      final tombstone = (await db.mealtime.outcome('meal'))!;
      expect(tombstone.result, isNull);
      expect(tombstone.config, isNull);
    },
  );
  test(
    'history-only deletion retains sticker, later callback cannot recreate history',
    () async {
      final result = await pending('deleted');
      await progress.recordMealResult(result, vehicleId: config.vehicleId);
      await progress.deleteMealHistoryEntry('deleted');
      await expectLater(
        progress.recordMealResult(result, vehicleId: config.vehicleId),
        throwsA(isA<DeletedMealSessionException>()),
      );
      expect((await progress.loadSnapshot()).inventory.single.count, 1);
      expect((await progress.loadSnapshot()).history, isEmpty);
    },
  );
  test(
    'completion/deletion race ends deleted without resurrection or double subtraction',
    () async {
      final result = await pending('race');
      await progress.recordMealResult(result, vehicleId: config.vehicleId);
      await Future.wait(
        List.generate(30, (i) async {
          if (i.isEven) {
            await progress.deleteMealHistoryEntry(
              'race',
              deleteLinkedRewards: true,
            );
          } else {
            try {
              await progress.recordMealResult(
                result,
                vehicleId: config.vehicleId,
              );
            } on DeletedMealSessionException {
              // Deletion won the race, as required.
            } on StorageConflict {
              // Tombstones reject a callback that already began reading.
            }
          }
        }),
      );
      expect((await progress.loadSnapshot()).history, isEmpty);
      expect((await progress.loadSnapshot()).inventory, isEmpty);
      await db.close();
      await bind();
      expect(
        (await db.mealtime.outcome('race'))!.status,
        OutcomeStatus.deleted,
      );
    },
  );
  test(
    'running/paused/arrived and 48h-old sessions reopen with same ownership and runtime settings',
    () async {
      for (final state in ActiveMealTimerSessionState.values) {
        final id = state.name;
        final session = ActiveMealTimerSession(
          sessionId: id,
          startedAt: started.subtract(const Duration(days: 2)),
          config: config,
          state: state,
          pausedAt: state == ActiveMealTimerSessionState.paused
              ? started
              : null,
          totalPausedDuration: const Duration(minutes: 3),
          shownMotivationMilestones: const {1, 2},
        );
        await active.load();
        await active.save(session);
        await active.save(
          session.copyWith(config: config.copyWith(soundEnabled: false)),
        );
        await db.close();
        await bind();
        final restored = (await active.load())!;
        expect(restored.state, state);
        expect(restored.sessionId, id);
        expect(restored.startedAt, session.startedAt);
        expect(restored.config.soundEnabled, isFalse);
        expect(restored.shownMotivationMilestones, {1, 2});
        await active.clear();
        expect((await db.mealtime.outcome(id))!.status, OutcomeStatus.canceled);
      }
      expect((await progress.loadSnapshot()).history, isEmpty);
    },
  );
  test(
    'foreign mode and newer same-mode session cannot be overwritten or cleared',
    () async {
      await active.load();
      final meal = ActiveMealTimerSession(
        sessionId: 'meal',
        startedAt: started,
        config: config,
        state: ActiveMealTimerSessionState.running,
      );
      await active.save(meal);
      final stale = ActiveMealTimerSessionStore(db);
      await stale.load();
      await active.clear();
      await prepareDaily(db, dailyResult('daily'));
      await stale.clear();
      await expectLater(stale.save(meal), throwsA(isA<StorageConflict>()));
      expect(
        (await db.loadSession()).active!.key,
        const SessionKey(AppMode.daily, 'daily'),
      );
    },
  );
  test(
    'same raw ID in Daily and Meal has independent outcomes and reward links',
    () async {
      await complete('id');
      await prepareDaily(db, dailyResult('id'));
      await SqliteActivityProgressService(
        db,
      ).recordActivityResult(dailyResult('id'), vehicleId: 'motorcycle');
      await progress.deleteMealHistoryEntry('id', deleteLinkedRewards: true);
      expect((await db.daily.outcome('id'))!.status, OutcomeStatus.completed);
      expect((await db.mealtime.outcome('id'))!.status, OutcomeStatus.deleted);
    },
  );
  test(
    'settings and onboarding survive reopening with no shared/Daily writes',
    () async {
      final settings = LocalSettingsService(db.mealtime);
      final daily = await db.daily.load();
      final shared = await db.shared.load();
      await settings.saveConfig(
        config.copyWith(
          duration: const Duration(minutes: 35),
          childName: '임시 이름',
        ),
      );
      await settings.saveHasSeenFirstRunOnboarding(true);
      await db.close();
      await bind();
      final reopened = LocalSettingsService(db.mealtime);
      expect((await reopened.loadConfig()).duration.inMinutes, 35);
      expect(await reopened.loadHasSeenFirstRunOnboarding(), isTrue);
      expect((await db.shared.load()).payload, shared.payload);
      expect((await db.daily.load()).payload, daily.payload);
    },
  );
  test(
    'mismatched result is rejected; active intent stays available for correct retry',
    () async {
      final result = await pending('intent');
      await expectLater(
        progress.recordMealResult(
          result.copyWith(sessionId: 'other'),
          vehicleId: config.vehicleId,
        ),
        throwsA(isA<StorageConflict>()),
      );
      await expectLater(
        progress.recordMealResult(result, vehicleId: 'bus'),
        throwsA(isA<StorageConflict>()),
      );
      expect((await progress.loadSnapshot()).history, isEmpty);
      await progress.recordMealResult(result, vehicleId: config.vehicleId);
      await db.close();
      await bind();
      final outcome = (await db.mealtime.unacknowledgedOutcomes()).single;
      expect(decodeRecordedMeal(outcome.result!).entry.id, 'intent');
      await db.mealtime.acknowledge('intent', DateTime.now());
      expect(await db.mealtime.unacknowledgedOutcomes(), isEmpty);
    },
  );

  test(
    'malformed new Meal payload is reported and never replaced with defaults',
    () async {
      await complete('corrupt');
      await db.close();
      final raw = await factory.openDatabase(
        '${directory.path}/meal.db',
        options: OpenDatabaseOptions(singleInstance: false),
      );
      final row = (await raw.query(
        'app_state',
        where: 'scope = ?',
        whereArgs: ['mealtime'],
      )).single;
      final payload = jsonDecode(row['payload_json'] as String) as Map;
      ((payload['progress'] as Map)['history'] as List).first['actualMs'] = -1;
      final corrupted = jsonEncode(payload);
      await raw.update(
        'app_state',
        {'payload_json': corrupted},
        where: 'scope = ?',
        whereArgs: ['mealtime'],
      );
      await raw.close();
      await bind();
      await expectLater(
        progress.loadSnapshot(),
        throwsA(isA<UnifiedDataException>()),
      );
      expect(
        ((await db.mealtime.load()).payload['progress'] as Map)['history'],
        isNotEmpty,
      );
    },
  );
}
