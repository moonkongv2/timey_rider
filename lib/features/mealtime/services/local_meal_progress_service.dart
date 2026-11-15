import '../../../shared/profile/unified_avatar_image_service.dart';
import '../../../app_mode.dart';
import '../../../shared/storage/local_state_database.dart';
import '../../../shared/storage/storage_models.dart';
import '../models/meal_history_entry.dart';
import '../models/meal_progress_snapshot.dart';
import '../models/meal_session_result.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';
import 'active_meal_timer_session_store.dart';
import '../domain/meal_progress_policy.dart';
import '../domain/meal_completion_validation.dart';

/// Mealtime persistence over the fixed P2 facade. No preference backend.
class DeletedMealSessionException implements Exception {
  const DeletedMealSessionException();
}

class MealProgressDataException implements Exception {
  const MealProgressDataException();
}

class LocalMealProgressService {
  LocalMealProgressService([LocalStateDatabase? database, this.avatarImages])
    : _database = database;
  final LocalStateDatabase? _database;
  final UnifiedAvatarImageService? avatarImages;
  LocalStateDatabase get _owner =>
      _database ?? (throw StateError('Inject the unified database'));
  ModeStateStore get _store => _owner.mealtime;
  late final _activeSessions = ActiveMealTimerSessionStore(
    _owner,
    avatarImages,
  );
  ActiveMealTimerSessionStore get activeSessions => _activeSessions;
  static const maxActiveRewardGoals = 2;

  Future<MealProgressSnapshot> loadSnapshot() async => decodeMealProgress(
    Map<String, Object?>.from((await _store.load()).payload['progress'] as Map),
  );
  Future<List<RewardGoal>> loadActiveRewardGoals() async =>
      (await loadSnapshot()).activeRewardGoals;
  Future<RewardGoal?> loadActiveRewardGoal() async =>
      (await loadSnapshot()).activeRewardGoal;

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
      if (active.length >= maxActiveRewardGoals) {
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

  Future<void> clearActiveRewardGoal() => _store.editRewardGoals((goals) {
    goals['activeGoals'] = <Object?>[];
  });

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

  Future<bool> deleteMealHistoryEntry(
    String entryId, {
    bool deleteLinkedRewards = false,
  }) => _store.deleteHistory(entryId, deleteLinkedRewards: deleteLinkedRewards);
  Future<bool> isMealSessionDeleted(String sessionId) async =>
      (await _store.outcome(sessionId))?.status == OutcomeStatus.deleted;
  Future<bool> hasLinkedMealRewards(String entryId) async {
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
              goal.filledSlots.any((slot) => slot.mealSessionId == entryId),
        );
  }

  Future<void> acknowledgeResult(String sessionId) =>
      _store.acknowledge(sessionId, DateTime.now());

  Future<RewardGoal?> redeemActiveRewardGoal() => useEarnedRewardGoal();
  Future<RecordedMealSession> recordMealResult(
    MealSessionResult result, {
    required String vehicleId,
  }) async {
    final id = result.sessionId;
    if (id == null || id.trim().isEmpty) {
      throw ArgumentError('Meal result requires a stable ID');
    }
    if ((await _store.outcome(id))?.status == OutcomeStatus.deleted) {
      throw const DeletedMealSessionException();
    }
    final session = await _owner.loadSession();
    final outcome = await _store.commitCompletion(
      sessionId: id,
      expectedSessionRevision: session.revision,
      calculate: (progress, active) {
        if (active.key.mode != AppMode.mealtime ||
            vehicleId != active.config['vehicleId'] ||
            !sameJson(active.pendingResult?['mealtime'], result.toJson())) {
          throw const StorageConflict(
            'Meal completion differs from confirmed intent',
          );
        }
        validateMealCompletion(
          result,
          sessionId: id,
          startedAt: active.startedAt,
          config: active.config,
        );
        final update = const MealProgressPolicy().apply(
          decodeMealProgress(progress),
          result,
          vehicleId: vehicleId,
        );
        return CompletionChange(
          progress: encodeMealProgress(update.snapshot),
          result: encodeRecordedMeal(update.recorded),
        );
      },
    );
    return decodeRecordedMeal(outcome.result!);
  }
}

List<T> _decode<T>(Object? list, T Function(JsonMap) decode) => (list as List)
    .map((e) => decode(Map<String, Object?>.from(e as Map)))
    .toList();
List<RewardGoal> _goals(JsonMap progress, String key) =>
    _decode(progress[key], RewardGoal.fromJson);
MealProgressSnapshot decodeMealProgress(JsonMap p) {
  for (final raw in p['history'] as List) {
    validateMealHistory(Map<String, Object?>.from(raw as Map));
  }
  return MealProgressSnapshot(
    history: _decode(p['history'], MealHistoryEntry.fromJson),
    inventory: _decode(p['inventory'], RewardInventoryItem.fromJson),
    activeRewardGoals: _goals(p, 'activeGoals'),
    earnedRewardGoals: _goals(p, 'earnedGoals'),
    usedRewardGoals: _goals(p, 'usedGoals'),
  );
}

JsonMap encodeMealProgress(MealProgressSnapshot p) => {
  'history': p.history.map((e) => e.toJson()).toList(),
  'inventory': p.inventory.map((e) => e.toJson()).toList(),
  'activeGoals': p.activeRewardGoals.map((e) => e.toJson()).toList(),
  'earnedGoals': p.earnedRewardGoals.map((e) => e.toJson()).toList(),
  'usedGoals': p.usedRewardGoals.map((e) => e.toJson()).toList(),
};
JsonMap encodeRecordedMeal(RecordedMealSession r) => {
  'entry': r.entry.toJson(),
  'awardedRewardIds': r.awardedRewards.map((e) => e.id).toList(),
  'updatedRewardGoals': r.updatedRewardGoals.map((e) => e.toJson()).toList(),
  'earnedRewardGoals': r.earnedRewardGoals.map((e) => e.toJson()).toList(),
  'inventory': r.inventory.map((e) => e.toJson()).toList(),
};
RecordedMealSession decodeRecordedMeal(JsonMap p) {
  validateMealHistory(Map<String, Object?>.from(p['entry'] as Map));
  return RecordedMealSession(
    entry: MealHistoryEntry.fromJson(
      Map<String, Object?>.from(p['entry'] as Map),
    ),
    awardedRewards: (p['awardedRewardIds'] as List)
        .map((id) => RewardCatalog.findById(id as String)!)
        .toList(),
    updatedRewardGoals: _decode(p['updatedRewardGoals'], RewardGoal.fromJson),
    earnedRewardGoals: _decode(p['earnedRewardGoals'], RewardGoal.fromJson),
    inventory: _decode(p['inventory'], RewardInventoryItem.fromJson),
  );
}
