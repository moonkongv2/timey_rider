import '../../app_mode.dart';
import '../../models/activity_history_entry.dart';
import '../../models/activity_progress_snapshot.dart';
import '../../models/activity_session_result.dart';
import '../../models/pending_activity_result.dart';
import '../../models/reward_goal.dart';
import '../../models/reward_item.dart';
import '../../services/local_activity_progress_service.dart';
import 'local_state_database.dart';
import 'storage_models.dart';

/// Existing Daily API over the new store. Never consults SharedPreferences.
class SqliteActivityProgressService extends LocalActivityProgressService {
  SqliteActivityProgressService(this._database);
  final LocalStateDatabase _database;
  ModeStateStore get _store => _database.daily;

  @override
  Future<ActivityProgressSnapshot> loadSnapshot() async => decodeDailyProgress(
    Map<String, Object?>.from((await _store.load()).payload['progress'] as Map),
  );
  @override
  Future<List<RewardGoal>> loadActiveRewardGoals() async =>
      (await loadSnapshot()).activeRewardGoals;
  @override
  Future<RewardGoal?> loadActiveRewardGoal() async =>
      (await loadSnapshot()).activeRewardGoal;

  @override
  Future<RewardGoal> createRewardGoal({
    required int requiredStickerCount,
    required String rewardText,
    String? goalId,
  }) {
    final id =
        goalId ??
        newUnifiedId(); // Created before transaction; caller may retain it for retry.
    return _store.editRewardGoals((goals) {
      if (rewardText.trim().isEmpty || id.trim().isEmpty) {
        throw ArgumentError('Missing reward text/ID');
      }
      for (final list in ['activeGoals', 'earnedGoals', 'usedGoals']) {
        for (final raw in goals[list] as List) {
          if ((raw as Map)['id'] == id) {
            final existing = RewardGoal.fromJson(
              Map<String, Object?>.from(raw),
            );
            if (existing.rewardText != rewardText.trim() ||
                existing.requiredStickerCount !=
                    requiredStickerCount.clamp(1, 20)) {
              throw const StorageConflict(
                'Goal ID reused for different command',
              );
            }
            return existing;
          }
        }
      }
      final active = _goals(goals, 'activeGoals');
      if (active.length >= LocalActivityProgressService.maxActiveRewardGoals) {
        throw StateError('Up to two active reward goals are supported.');
      }
      final goal = RewardGoal(
        id: id,
        rewardText: rewardText.trim(),
        requiredStickerCount: requiredStickerCount.clamp(1, 20),
        filledSlots: const [],
        createdAt: DateTime.now(),
        status: RewardGoalStatus.active,
      );
      goals['activeGoals'] = [...active.map((e) => e.toJson()), goal.toJson()];
      return goal;
    });
  }

  @override
  Future<RewardGoal?> updateActiveRewardGoal({
    String? goalId,
    required int requiredStickerCount,
    required String rewardText,
  }) => _store.editRewardGoals((goals) {
    if (rewardText.trim().isEmpty) throw ArgumentError('Missing reward text');
    final active = _goals(goals, 'activeGoals');
    final index = goalId == null
        ? (active.isEmpty ? -1 : 0)
        : active.indexWhere((g) => g.id == goalId);
    if (index < 0) return null;
    final goal = active[index];
    final count = requiredStickerCount.clamp(1, 20);
    final earned = goal.filledCount >= count;
    final updated = goal.copyWith(
      rewardText: rewardText.trim(),
      requiredStickerCount: count,
      // Retain the original policy's decoder-size normalization when lowering a goal.
      filledSlots: goal.filledSlots.take(count).toList(),
      status: earned ? RewardGoalStatus.earned : RewardGoalStatus.active,
      earnedAt: earned ? goal.earnedAt ?? DateTime.now() : null,
      readyAt: earned ? goal.readyAt ?? DateTime.now() : null,
    );
    if (earned) {
      active.removeAt(index);
      goals['earnedGoals'] = [
        updated.toJson(),
        ...goals['earnedGoals'] as List,
      ];
    } else {
      active[index] = updated;
    }
    goals['activeGoals'] = active.map((g) => g.toJson()).toList();
    return updated;
  });

  @override
  Future<RewardGoal?> cancelActiveRewardGoal({String? goalId}) =>
      _store.editRewardGoals((goals) {
        final active = _goals(goals, 'activeGoals');
        final index = goalId == null
            ? (active.isEmpty ? -1 : 0)
            : active.indexWhere((g) => g.id == goalId);
        if (index < 0) return null;
        final canceled = active.removeAt(index);
        goals['activeGoals'] = active.map((g) => g.toJson()).toList();
        return canceled;
      });

  @override
  Future<void> clearActiveRewardGoal() => _store.editRewardGoals((goals) {
    goals['activeGoals'] = <Object?>[];
  });

  @override
  Future<RewardGoal?> useEarnedRewardGoal({String? goalId}) =>
      _store.editRewardGoals((goals) {
        final earned = _goals(goals, 'earnedGoals');
        final used = _goals(goals, 'usedGoals');
        final index = goalId == null
            ? (earned.isEmpty ? -1 : 0)
            : earned.indexWhere((g) => g.id == goalId);
        if (index < 0) {
          for (final goal in used) {
            if (goal.id == goalId) return goal;
          }
          return null;
        }
        final now = DateTime.now();
        final goal = earned
            .removeAt(index)
            .copyWith(
              status: RewardGoalStatus.used,
              usedAt: now,
              redeemedAt: now,
            );
        goals['earnedGoals'] = earned.map((g) => g.toJson()).toList();
        goals['usedGoals'] = [goal.toJson(), ...used.map((g) => g.toJson())];
        return goal;
      });

  @override
  Future<bool> deleteActivityHistoryEntry(
    String entryId, {
    bool deleteLinkedRewards = false,
  }) => _store.deleteHistory(entryId, deleteLinkedRewards: deleteLinkedRewards);
  @override
  Future<bool> isActivitySessionDeleted(String sessionId) async =>
      (await _store.outcome(sessionId))?.status == OutcomeStatus.deleted;
  @override
  Future<bool> hasLinkedRewards(String entryId) async {
    final snapshot = await loadSnapshot();
    final entries = snapshot.history.where((e) => e.id == entryId);
    if (entries.isEmpty) return false;
    return entries.first.rewardIds.isNotEmpty ||
        [
          ...snapshot.activeRewardGoals,
          ...snapshot.earnedRewardGoals,
          ...snapshot.usedRewardGoals,
        ].any(
          (goal) =>
              goal.filledSlots.any((slot) => slot.activitySessionId == entryId),
        );
  }

  @override
  Future<RecordedActivitySession> recordActivityResult(
    ActivitySessionResult result, {
    required String vehicleId,
  }) async {
    final id = result.sessionId;
    if (id == null || id.trim().isEmpty) {
      throw ArgumentError('Unified results require stable ID');
    }
    final snapshot = await _database.loadSession();
    final outcome = await _store.commitCompletion(
      sessionId: id,
      expectedSessionRevision: snapshot.revision,
      calculate: (progress, session) {
        final stored = session.pendingResult!['daily'] as Map;
        final pending = PendingActivityResult.fromJson(
          Map<String, Object?>.from(stored),
        );
        final intended = PendingActivityResult(
          session: pending.session,
          result: result,
        ).toJson()['result'];
        if (session.key.mode != AppMode.daily ||
            result.activityId != pending.result.activityId ||
            result.startedAt != pending.result.startedAt ||
            result.targetDuration != pending.result.targetDuration ||
            vehicleId != session.config['vehicleId'] ||
            !sameJson(intended, stored['result'])) {
          throw const StorageConflict(
            'Completion differs from committed intent',
          );
        }
        final update = applyResultToSnapshot(
          decodeDailyProgress(progress),
          result,
          vehicleId: vehicleId,
        );
        return CompletionChange(
          progress: encodeDailyProgress(update.snapshot),
          result: {
            'intent': intended,
            'entry': update.recorded.entry.toJson(),
            'awardedRewardIds': update.recorded.awardedRewards
                .map((e) => e.id)
                .toList(),
            'updatedRewardGoals': update.recorded.updatedRewardGoals
                .map((e) => e.toJson())
                .toList(),
            'earnedRewardGoals': update.recorded.earnedRewardGoals
                .map((e) => e.toJson())
                .toList(),
            'inventory': update.recorded.inventory
                .map((e) => e.toJson())
                .toList(),
          },
        );
      },
    );
    return decodeRecordedDaily(outcome.result!);
  }
}

RecordedActivitySession decodeRecordedDaily(JsonMap data) {
  return RecordedActivitySession(
    entry: ActivityHistoryEntry.fromJson(
      Map<String, Object?>.from(data['entry'] as Map),
    ),
    awardedRewards: (data['awardedRewardIds'] as List)
        .map((id) => RewardCatalog.findById(id as String)!)
        .toList(),
    updatedRewardGoals: _decode(
      data['updatedRewardGoals'],
      RewardGoal.fromJson,
    ),
    earnedRewardGoals: _decode(data['earnedRewardGoals'], RewardGoal.fromJson),
    inventory: _decode(data['inventory'], RewardInventoryItem.fromJson),
  );
}

List<T> _decode<T>(Object? list, T Function(JsonMap) decode) => (list as List)
    .map((e) => decode(Map<String, Object?>.from(e as Map)))
    .toList();
List<RewardGoal> _goals(JsonMap progress, String key) =>
    _decode(progress[key], RewardGoal.fromJson);
ActivityProgressSnapshot decodeDailyProgress(JsonMap p) =>
    ActivityProgressSnapshot(
      history: _decode(p['history'], ActivityHistoryEntry.fromJson),
      inventory: _decode(p['inventory'], RewardInventoryItem.fromJson),
      activeRewardGoals: _goals(p, 'activeGoals'),
      earnedRewardGoals: _goals(p, 'earnedGoals'),
      usedRewardGoals: _goals(p, 'usedGoals'),
    );
JsonMap encodeDailyProgress(ActivityProgressSnapshot p) => {
  'history': p.history.map((e) => e.toJson()).toList(),
  'inventory': p.inventory.map((e) => e.toJson()).toList(),
  'activeGoals': p.activeRewardGoals.map((e) => e.toJson()).toList(),
  'earnedGoals': p.earnedRewardGoals.map((e) => e.toJson()).toList(),
  'usedGoals': p.usedRewardGoals.map((e) => e.toJson()).toList(),
};
