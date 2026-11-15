import 'package:timey_rider/features/mealtime/domain/meal_progress_policy.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_progress_snapshot.dart';
import 'package:timey_rider/features/mealtime/models/meal_session_result.dart';
import 'package:timey_rider/features/mealtime/services/active_meal_timer_session_store.dart';
import 'package:timey_rider/features/mealtime/services/local_meal_progress_service.dart';

// Widget tests retain Yamyam's behavioral assertions using deterministic services.
// Actual native SQLite atomicity is tested separately, never inferred from these fakes.
MemoryMealSessions testActiveSessions = MemoryMealSessions();
void resetMealTestServices() {
  testActiveSessions = MemoryMealSessions();
}

class MemoryMealSessions extends ActiveMealTimerSessionStore {
  ActiveMealTimerSession? value;
  @override
  Future<ActiveMealTimerSession?> load() async => value;
  @override
  Future<void> save(ActiveMealTimerSession session) async {
    value = session;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class TestMealProgressService extends LocalMealProgressService {
  MealProgressSnapshot snapshot = const MealProgressSnapshot(
    history: [],
    inventory: [],
    activeRewardGoals: [],
    earnedRewardGoals: [],
    usedRewardGoals: [],
  );
  final recorded = <String, RecordedMealSession>{};
  @override
  Future<void> acknowledgeResult(String sessionId) async {}
  @override
  ActiveMealTimerSessionStore get activeSessions => testActiveSessions;
  @override
  Future<MealProgressSnapshot> loadSnapshot() async => snapshot;
  @override
  Future<RecordedMealSession> recordMealResult(
    MealSessionResult result, {
    required String vehicleId,
  }) async {
    final id = result.sessionId!;
    if (recorded[id] != null) return recorded[id]!;
    final update = const MealProgressPolicy().apply(
      snapshot,
      result,
      vehicleId: vehicleId,
    );
    snapshot = update.snapshot;
    return recorded[id] = update.recorded;
  }
}
