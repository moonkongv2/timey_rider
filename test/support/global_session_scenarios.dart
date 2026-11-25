import 'package:timey_rider/models/activity_timer_preset.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/controllers/activity_timer_controller.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/features/mealtime/controllers/meal_timer_controller.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';

class SessionAlarmSpy extends NoopTimerAudioService {
  int starts = 0, stops = 0;
  @override
  Future<void> startTimerEndAlarm() async {
    starts++;
  }

  @override
  Future<void> stopTimerEndAlarm() async {
    stops++;
  }
}

/// Same tests over FFI and actual iOS/Android SQLite; no store purchases simulated here.
void globalSessionScenarios(DatabaseFactory factory) {
  late Directory dir;
  late LocalStateDatabase db;
  late ActiveSessionCoordinator owner;
  late DateTime clock;
  late SessionAlarmSpy alarm;
  final controllers = <ActiveSessionCoordinator>[];
  final dailyConfig = ActivityTimerConfig.defaults().copyWith(
    duration: const Duration(minutes: 3),
    soundEnabled: false,
  );
  final mealConfig = MealTimerConfig.defaults().copyWith(
    duration: const Duration(minutes: 5),
    soundEnabled: false,
  );
  Future<void> bind() async {
    db = await LocalStateDatabase.open(
      path: '${dir.path}/sessions.db',
      factory: factory,
    );
    alarm = SessionAlarmSpy();
    owner = ActiveSessionCoordinator(db, now: () => clock, audio: alarm);
    controllers.add(owner);
    await owner.initialize();
  }

  Future<UnifiedSessionHandle> prepare(
    AppMode mode, {
    bool begin = true,
    bool sound = false,
  }) async {
    final h = await owner.prepare(
      mode,
      mode == AppMode.daily
          ? ActiveActivityTimerSession.encodeConfig(
              dailyConfig.copyWith(soundEnabled: sound),
            )
          : ActiveMealTimerSession.encodeConfig(
              mealConfig.copyWith(soundEnabled: sound),
            ),
    );
    if (begin) {
      final gen = h.attach();
      await owner.begin(h, gen);
      h.detach(gen);
    }
    return h;
  }

  Future<void> drain() async {
    await pumpEventQueue();
    await owner.pendingCommands;
    await pumpEventQueue();
  }

  Future<void> finishMeal(
    UnifiedSessionHandle h, {
    bool completed = true,
  }) async {
    final generation = h.attach();
    final store = CoordinatedMealStore(
      owner,
      handle: h,
      generation: generation,
    );
    final snapshot = h.mealSnapshot();
    final result = h.meal!
        .complete(mealCompleted: completed)
        .copyWith(sessionId: h.key.sessionId);
    await store.save(snapshot.copyWith(pendingCompletion: result));
    await CoordinatedMealProgress(
      owner,
    ).recordMealResult(result, vehicleId: mealConfig.vehicleId);
    await store.clear();
  }

  Future<PendingActivityResult> proposeDaily(UnifiedSessionHandle h) async {
    final generation = h.attach();
    final result = h.daily!.complete().copyWith(sessionId: h.key.sessionId);
    final pending = PendingActivityResult(
      session: h.dailySnapshot(),
      result: result,
    );
    await CoordinatedDailyStore(
      owner,
      handle: h,
      generation: generation,
    ).savePendingResult(pending);
    return pending;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('timey-p5-session-');
    clock = DateTime.utc(2026, 11, 15, 8);
    await bind();
  });
  tearDown(() async {
    db.onTransactionStage = null;
    for (final c in controllers) {
      await c.close();
    }
    controllers.clear();
    await db.close();
    await dir.delete(recursive: true);
  });

  test('20 concurrent starts admit one timer and no canceled losers', () async {
    final results = await Future.wait(
      List.generate(20, (i) async {
        try {
          return await prepare(i.isEven ? AppMode.daily : AppMode.mealtime);
        } on StorageConflict {
          return null;
        }
      }),
    );
    expect(results.whereType<UnifiedSessionHandle>(), hasLength(1));
    expect(
      owner.handle,
      same(results.whereType<UnifiedSessionHandle>().single),
    );
    expect(owner.outcomes, isEmpty);
  });
  test(
    'intro reservation is durable, begins once at the actual start time',
    () async {
      final h = await prepare(AppMode.daily, begin: false);
      final key = h.key;
      clock = clock.add(const Duration(minutes: 2));
      await owner.close();
      await db.close();
      await bind();
      expect(owner.handle!.key, key);
      expect(owner.handle!.preparing, isTrue);
      final recovered = owner.handle!;
      final generation = recovered.attach();
      await owner.begin(recovered, generation);
      expect(recovered.daily!.startedAt, clock);
      expect(recovered.daily!.elapsed, Duration.zero);
      await expectLater(
        owner.begin(recovered, generation),
        throwsA(isA<StorageConflict>()),
      );
    },
  );
  test(
    'intro start failure rolls back and retry starts the same identity',
    () async {
      final h = await prepare(AppMode.mealtime, begin: false);
      final gen = h.attach();
      db.onTransactionStage = (s) {
        if (s == 'beginPrepared') throw StateError('injected');
      };
      await expectLater(owner.begin(h, gen), throwsStateError);
      expect(h.preparing, isTrue);
      expect(h.meal!.state, MealTimerState.idle);
      db.onTransactionStage = null;
      await owner.begin(h, gen);
      expect(h.meal!.state, MealTimerState.running);
    },
  );
  for (final mode in AppMode.values) {
    test(
      '$mode hidden clock/pause survives 48 hours and database reopening',
      () async {
        final h = await prepare(mode);
        final generation = h.attach();
        clock = clock.add(const Duration(minutes: 1));
        if (mode == AppMode.daily) {
          h.daily!.pause();
          await CoordinatedDailyStore(
            owner,
            handle: h,
            generation: generation,
          ).save(
            h.dailySnapshot().copyWith(
              state: ActiveActivityTimerSessionState.paused,
              pausedAt: h.daily!.pausedAt,
              totalPausedDuration: h.daily!.totalPausedDuration,
            ),
          );
        } else {
          h.meal!.pause();
          await CoordinatedMealStore(
            owner,
            handle: h,
            generation: generation,
          ).save(
            h.mealSnapshot().copyWith(
              state: ActiveMealTimerSessionState.paused,
              pausedAt: h.meal!.pausedAt,
              totalPausedDuration: h.meal!.totalPausedDuration,
            ),
          );
        }
        h.detach(generation);
        clock = clock.add(const Duration(hours: 48));
        await owner.close();
        await db.close();
        await bind();
        final restored = owner.handle!;
        expect(restored.key, h.key);
        expect(restored.daily?.isPaused ?? restored.meal!.isPaused, isTrue);
        expect(
          restored.daily?.elapsed ?? restored.meal!.elapsed,
          const Duration(minutes: 1),
        );
        expect(owner.outcomes, isEmpty);
      },
    );
  }
  test(
    'hidden arrival raises one alarm, no reward or forced outcome; ack persists',
    () async {
      final h = await prepare(AppMode.mealtime, sound: true);
      clock = clock.add(const Duration(minutes: 8));
      owner.refreshFromClock();
      await drain();
      expect(owner.active!.phase, SessionPhase.arrived);
      expect(h.meal!.elapsed, const Duration(minutes: 8));
      expect(alarm.starts, 1);
      expect(owner.outcomes, isEmpty);
      expect(
        (await CoordinatedMealProgress(owner).loadSnapshot()).inventory,
        isEmpty,
      );
      await owner.acknowledgeAlarm();
      owner.setForeground(false);
      owner.setForeground(true);
      await drain();
      expect(alarm.starts, 1);
      await owner.close();
      await db.close();
      await bind();
      expect(owner.active!.alarmAcknowledged, isTrue);
      expect(alarm.starts, 0);
    },
  );
  test(
    'opening a running timer does not silence its future alarm; stale ack cannot silence another mode',
    () async {
      final h = await prepare(AppMode.daily, sound: true);
      await owner.acknowledgeAlarm(expectedKey: h.key);
      expect(owner.active!.alarmAcknowledged, isFalse);
      final next = await owner.prepare(
        AppMode.mealtime,
        ActiveMealTimerSession.encodeConfig(
          mealConfig.copyWith(soundEnabled: true),
        ),
        replacing: h.key,
        expectedRevision: owner.revision,
      );
      final gen = next.attach();
      await owner.begin(next, gen);
      next.detach(gen);
      clock = clock.add(const Duration(minutes: 6));
      owner.refreshFromClock();
      await drain();
      await owner.acknowledgeAlarm(expectedKey: h.key);
      expect(owner.active!.alarmAcknowledged, isFalse);
      await owner.acknowledgeAlarm(expectedKey: next.key);
      expect(owner.active!.alarmAcknowledged, isTrue);
    },
  );
  test(
    'clock backwards clamps and large forward jump preserves distinct mode policies',
    () async {
      final h = await prepare(AppMode.daily);
      clock = clock.subtract(const Duration(hours: 1));
      owner.refreshFromClock();
      expect(h.daily!.elapsed, Duration.zero);
      clock = clock.add(const Duration(days: 2));
      owner.refreshFromClock();
      await drain();
      expect(h.daily!.state, ActivityTimerState.arrived);
      expect(owner.outcomes, isEmpty);
      expect(owner.active!.phase, SessionPhase.arrived);
    },
  );
  test(
    'old view writes and old-mode clears cannot mutate a new session',
    () async {
      final h = await prepare(AppMode.daily);
      final gen = h.attach();
      final store = CoordinatedDailyStore(owner, handle: h, generation: gen);
      final snapshot = h.dailySnapshot();
      final newGen = h.attach();
      await expectLater(store.save(snapshot), throwsA(isA<StorageConflict>()));
      final replaced = await owner.prepare(
        AppMode.mealtime,
        ActiveMealTimerSession.encodeConfig(mealConfig),
        replacing: h.key,
        expectedRevision: owner.revision,
      );
      await expectLater(store.clear(), throwsA(isA<StorageConflict>()));
      expect(owner.handle, same(replaced));
      expect(owner.active!.key.mode, AppMode.mealtime);
      h.detach(newGen);
    },
  );
  for (final stage in ['cancelOutcome', 'replacement']) {
    test(
      'cancel+start atomic rollback at $stage and stale approval rejected',
      () async {
        final h = await prepare(AppMode.daily);
        final rev = owner.revision;
        db.onTransactionStage = (s) {
          if (s == stage) throw StateError('injected');
        };
        await expectLater(
          owner.prepare(
            AppMode.mealtime,
            ActiveMealTimerSession.encodeConfig(mealConfig),
            replacing: h.key,
            expectedRevision: rev,
          ),
          throwsStateError,
        );
        expect(owner.active!.key, h.key);
        expect(await db.daily.outcome(h.key.sessionId), isNull);
        db.onTransactionStage = null;
        await owner.prepare(
          AppMode.mealtime,
          ActiveMealTimerSession.encodeConfig(mealConfig),
          replacing: h.key,
          expectedRevision: rev,
        );
        await expectLater(
          owner.prepare(
            AppMode.daily,
            ActiveActivityTimerSession.encodeConfig(dailyConfig),
            replacing: h.key,
            expectedRevision: rev,
          ),
          throwsA(isA<StorageConflict>()),
        );
      },
    );
  }
  test(
    'Daily sticker choice stays pending across restart, blocks cancel and new start',
    () async {
      final h = await prepare(AppMode.daily);
      clock = clock.add(const Duration(minutes: 1));
      final pending = await proposeDaily(h);
      expect(owner.active!.phase, SessionPhase.awaitingStickerChoice);
      await expectLater(
        owner.cancel(h.key, expectedRevision: owner.revision),
        throwsA(isA<StorageConflict>()),
      );
      await expectLater(
        owner.cancel(h.key), // The home card resolves the latest revision.
        throwsA(isA<StorageConflict>()),
      );
      await owner.close();
      await db.close();
      await bind();
      expect(owner.active!.pendingResult?['confirmed'], isFalse);
      final store = CoordinatedDailyStore(owner);
      await store.updatePendingResultIfSessionMatches(
        h.key.sessionId,
        pending.result.copyWith(receiveSticker: true),
      );
      // Process death after confirmed intent, before progress commit.
      await owner.close();
      await db.close();
      await bind();
      expect(owner.active, isNull);
      final snapshot = await CoordinatedDailyProgress(owner).loadSnapshot();
      expect(snapshot.history, hasLength(1));
      expect(snapshot.inventory, hasLength(1));
      expect(
        (await CoordinatedMealProgress(owner).loadSnapshot()).history,
        isEmpty,
      );
    },
  );
  for (final stage in [
    'completionProgress',
    'completionOutcome',
    'completionSession',
  ]) {
    test(
      'Meal completion rollback at $stage, restart retries once, duplicate/delete race isolated',
      () async {
        final h = await prepare(AppMode.mealtime);
        clock = clock.add(const Duration(minutes: 2));
        final dailyBefore = (await db.daily.load()).payload;
        db.onTransactionStage = (s) {
          if (s == stage) throw StateError('injected');
        };
        await expectLater(finishMeal(h), throwsStateError);
        expect(owner.active!.pendingResult?['confirmed'], isTrue);
        expect(
          (await CoordinatedMealProgress(owner).loadSnapshot()).history,
          isEmpty,
        );
        db.onTransactionStage = null;
        await owner.close();
        await db.close();
        await bind();
        final progress = CoordinatedMealProgress(owner);
        final snapshot = await progress.loadSnapshot();
        expect(snapshot.history, hasLength(1));
        expect(snapshot.inventory, hasLength(1));
        final outcome = (await db.mealtime.outcome(h.key.sessionId))!;
        final result = owner.outcomes.single.result!;
        // Existing outcome always wins retry; deleting concurrently leaves a tombstone.
        await Future.wait([
          owner.retryRecovery(),
          progress.deleteMealHistoryEntry(
            h.key.sessionId,
            deleteLinkedRewards: true,
          ),
        ]);
        expect(outcome.status, OutcomeStatus.completed);
        expect(result, isNotEmpty);
        expect((await progress.loadSnapshot()).history, isEmpty);
        expect((await progress.loadSnapshot()).inventory, isEmpty);
        expect(
          (await db.mealtime.outcome(h.key.sessionId))!.status,
          OutcomeStatus.deleted,
        );
        expect(sameJson((await db.daily.load()).payload, dailyBefore), isTrue);
      },
    );
  }

  for (final stage in [
    'completionProgress',
    'completionOutcome',
    'completionSession',
  ]) {
    test(
      'Daily completion rollback at $stage, repeated choice and deletion race',
      () async {
        final h = await prepare(AppMode.daily);
        clock = clock.add(const Duration(minutes: 1));
        final pending = await proposeDaily(h);
        final result = pending.result.copyWith(receiveSticker: true);
        final store = CoordinatedDailyStore(owner);
        await store.updatePendingResultIfSessionMatches(
          h.key.sessionId,
          result,
        );
        db.onTransactionStage = (s) {
          if (s == stage) throw StateError('injected');
        };
        final progress = CoordinatedDailyProgress(owner);
        await expectLater(
          progress.recordActivityResult(
            result,
            vehicleId: dailyConfig.vehicleId,
          ),
          throwsStateError,
        );
        expect((await progress.loadSnapshot()).history, isEmpty);
        expect(owner.active!.pendingResult?['confirmed'], isTrue);
        db.onTransactionStage = null;
        await Future.wait(
          List.generate(
            10,
            (_) => progress.recordActivityResult(
              result,
              vehicleId: dailyConfig.vehicleId,
            ),
          ),
        );
        expect((await progress.loadSnapshot()).history, hasLength(1));
        expect((await progress.loadSnapshot()).inventory, hasLength(1));
        await Future.wait([
          progress.deleteActivityHistoryEntry(
            h.key.sessionId,
            deleteLinkedRewards: true,
          ),
          owner.retryRecovery(),
        ]);
        expect((await progress.loadSnapshot()).history, isEmpty);
        expect((await progress.loadSnapshot()).inventory, isEmpty);
        await expectLater(
          progress.recordActivityResult(
            result,
            vehicleId: dailyConfig.vehicleId,
          ),
          throwsA(isA<Exception>()),
        );
        expect(
          (await CoordinatedMealProgress(owner).loadSnapshot()).history,
          isEmpty,
        );
      },
    );
  }
  for (final mode in AppMode.values) {
    test(
      '$mode persisted resume, stale revision and clock reversal during pause',
      () async {
        final h = await prepare(mode);
        final generation = h.attach();
        clock = clock.add(const Duration(minutes: 1));
        final dailyStore = CoordinatedDailyStore(
          owner,
          handle: h,
          generation: generation,
        );
        final mealStore = CoordinatedMealStore(
          owner,
          handle: h,
          generation: generation,
        );
        if (mode == AppMode.daily) {
          h.daily!.pause();
          await dailyStore.save(
            h.dailySnapshot().copyWith(
              state: ActiveActivityTimerSessionState.paused,
              pausedAt: clock,
            ),
          );
        } else {
          h.meal!.pause();
          await mealStore.save(
            h.mealSnapshot().copyWith(
              state: ActiveMealTimerSessionState.paused,
              pausedAt: clock,
            ),
          );
        }
        final oldRevision = owner.revision;
        clock = clock.subtract(const Duration(hours: 1));
        if (mode == AppMode.daily) {
          h.daily!.resume();
          final snapshot = h.dailySnapshot().copyWith(
            state: ActiveActivityTimerSessionState.running,
            pausedAt: null,
            totalPausedDuration: h.daily!.totalPausedDuration,
          );
          await dailyStore.save(snapshot);
          await expectLater(
            dailyStore.save(snapshot, expectedRevision: oldRevision),
            throwsA(isA<StorageConflict>()),
          );
        } else {
          h.meal!.resume();
          await mealStore.save(
            h.mealSnapshot().copyWith(
              state: ActiveMealTimerSessionState.running,
              pausedAt: null,
              totalPausedDuration: h.meal!.totalPausedDuration,
            ),
          );
        }
        owner.refreshFromClock();
        expect(owner.active!.totalPausedDurationMs, 0);
        expect(owner.active!.phase, SessionPhase.running);
        expect(h.daily?.elapsed ?? h.meal!.elapsed, Duration.zero);
      },
    );
  }
  test(
    'Meal incomplete keeps original no-sticker policy and acknowledged outcome frees slot',
    () async {
      final h = await prepare(AppMode.mealtime);
      clock = clock.add(const Duration(minutes: 7));
      await finishMeal(h, completed: false);
      final snapshot = await CoordinatedMealProgress(owner).loadSnapshot();
      expect(snapshot.history, hasLength(1));
      expect(snapshot.inventory, isEmpty);
      expect(owner.active, isNull);
      expect(owner.outcomes, hasLength(1));
      await prepare(
        AppMode.daily,
      ); // Unacknowledged completed outcomes do not occupy active.
      await owner.acknowledge(owner.outcomes.single);
      expect(owner.outcomes, isEmpty);
    },
  );
  test(
    'Daily meal direct start and saved/recent presets are rejected',
    () async {
      await expectLater(
        owner.prepare(
          AppMode.daily,
          ActiveActivityTimerSession.encodeConfig(
            dailyConfig.copyWith(activityId: 'meal'),
          ),
        ),
        throwsArgumentError,
      );
      expect(owner.active, isNull);
      final preset = ActivityTimerPreset(
        activityId: 'meal',
        duration: const Duration(minutes: 5),
        markerMode: ActivityMarkerMode.off,
        updatedAt: clock,
      );
      final services = SqliteDailyServices(db);
      await expectLater(
        services.savedPresets.save(preset),
        throwsArgumentError,
      );
      await expectLater(services.recentTimer.save(preset), throwsArgumentError);
    },
  );
}
