import '../models/meal_history_entry.dart';
import '../models/meal_progress_snapshot.dart';
import '../models/meal_session_result.dart';
import '../models/reward_goal.dart';
import '../models/reward_item.dart';

/// Pure Yamyam completion policy, evaluated against the latest DB snapshot inside a transaction.
class MealProgressPolicy {
  const MealProgressPolicy();
  ({MealProgressSnapshot snapshot, RecordedMealSession recorded}) apply(
    MealProgressSnapshot snapshot,
    MealSessionResult result, {
    required String vehicleId,
  }) {
    final rewards = _selectRewards(result, vehicleId: vehicleId);
    final entry = MealHistoryEntry(
      id: result.sessionId!,
      startedAt: result.startedAt,
      endedAt: result.endedAt,
      targetDuration: result.targetDuration,
      actualDuration: result.actualDuration,
      completedBeforeArrival: result.completedBeforeArrival,
      mealCompleted: result.mealCompleted,
      completionStatus: result.completionStatus,
      rewardIds: rewards.map((e) => e.id).toList(),
      selectedIngredientIds: result.selectedIngredientIds,
    );
    final inventory = snapshot.inventory.toList();
    _addRewardsToInventory(inventory, rewards, result.endedAt);
    final goals = _fillRewardGoalSlotsIfEligible(
      goals: snapshot.activeRewardGoals,
      awardedRewards: rewards,
      result: result,
      mealSessionId: entry.id,
    );
    return (
      snapshot: MealProgressSnapshot(
        history: [entry, ...snapshot.history],
        inventory: inventory,
        activeRewardGoals: goals.activeGoals,
        earnedRewardGoals: [
          ...goals.earnedGoals,
          ...snapshot.earnedRewardGoals,
        ],
        usedRewardGoals: snapshot.usedRewardGoals,
      ),
      recorded: RecordedMealSession(
        entry: entry,
        awardedRewards: rewards,
        updatedRewardGoals: goals.updatedGoals,
        earnedRewardGoals: goals.earnedGoals,
        inventory: inventory,
      ),
    );
  }

  List<RewardDefinition> _selectRewards(
    MealSessionResult result, {
    required String vehicleId,
  }) {
    if (!result.mealCompleted) {
      return const [];
    }

    final sticker = RewardCatalog.findVehicleStickerByVehicleId(vehicleId);
    return sticker == null ? const [] : [sticker];
  }

  void _addRewardsToInventory(
    List<RewardInventoryItem> inventory,
    List<RewardDefinition> rewards,
    DateTime acquiredAt,
  ) {
    for (final reward in rewards) {
      final index = inventory.indexWhere((item) => item.rewardId == reward.id);
      if (index == -1) {
        inventory.add(
          RewardInventoryItem(
            rewardId: reward.id,
            acquiredAt: acquiredAt,
            count: 1,
          ),
        );
        continue;
      }

      final item = inventory[index];
      inventory[index] = item.copyWith(count: item.count + 1);
    }
  }

  _RewardGoalUpdate _fillRewardGoalSlotsIfEligible({
    required List<RewardGoal> goals,
    required List<RewardDefinition> awardedRewards,
    required MealSessionResult result,
    required String mealSessionId,
  }) {
    if (goals.isEmpty || !result.mealCompleted) {
      return _RewardGoalUpdate(activeGoals: goals);
    }

    final slotReward = _rewardGoalSlotReward(awardedRewards);
    if (slotReward == null) {
      return _RewardGoalUpdate(activeGoals: goals);
    }

    final activeGoals = <RewardGoal>[];
    final updatedGoals = <RewardGoal>[];
    final earnedGoals = <RewardGoal>[];

    for (final goal in goals) {
      if (goal.status != RewardGoalStatus.active ||
          goal.filledCount >= goal.requiredStickerCount) {
        activeGoals.add(goal);
        continue;
      }

      final filledSlots = [
        ...goal.filledSlots,
        RewardGoalSlot(
          rewardId: slotReward.id,
          filledAt: result.endedAt,
          mealSessionId: mealSessionId,
        ),
      ];
      final becameEarned = filledSlots.length >= goal.requiredStickerCount;
      final updatedGoal = goal.copyWith(
        filledSlots: filledSlots,
        status: becameEarned
            ? RewardGoalStatus.earned
            : RewardGoalStatus.active,
        earnedAt: becameEarned ? result.endedAt : goal.earnedAt,
        readyAt: becameEarned ? result.endedAt : goal.readyAt,
      );

      if (becameEarned) {
        earnedGoals.add(updatedGoal);
      } else {
        activeGoals.add(updatedGoal);
        updatedGoals.add(updatedGoal);
      }
    }

    return _RewardGoalUpdate(
      activeGoals: activeGoals,
      updatedGoals: updatedGoals,
      earnedGoals: earnedGoals,
      changed: updatedGoals.isNotEmpty || earnedGoals.isNotEmpty,
    );
  }

  RewardDefinition? _rewardGoalSlotReward(List<RewardDefinition> rewards) {
    for (final reward in rewards) {
      if (reward.type == RewardType.sticker) {
        return reward;
      }
    }
    return null;
  }
}

class _RewardGoalUpdate {
  const _RewardGoalUpdate({
    required this.activeGoals,
    this.updatedGoals = const [],
    this.earnedGoals = const [],
    this.changed = false,
  });

  final List<RewardGoal> activeGoals;
  final List<RewardGoal> updatedGoals;
  final List<RewardGoal> earnedGoals;
  final bool changed;
}
