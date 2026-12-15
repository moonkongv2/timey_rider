import '../../models/active_activity_timer_session.dart';
import '../../models/activity_session_result.dart';
import '../../models/activity_progress_snapshot.dart';
import '../../models/pending_activity_result.dart';
import '../../features/mealtime/models/active_meal_timer_session.dart';
import '../../features/mealtime/models/meal_session_result.dart';
import '../../features/mealtime/models/meal_progress_snapshot.dart';
import '../../features/mealtime/services/active_meal_timer_session_store.dart';
import '../../features/mealtime/services/local_meal_progress_service.dart';
import '../storage/sqlite_daily_services.dart';
import '../storage/sqlite_activity_progress_service.dart';
import '../storage/storage_models.dart';
import 'active_session_coordinator.dart';

/// The same P2 facades, serialized with start/cancel/recovery by the root owner.
class CoordinatedDailyProgress extends SqliteActivityProgressService {
  CoordinatedDailyProgress(this.owner) : super(owner.database);
  final ActiveSessionCoordinator owner;
  @override
  Future<RecordedActivitySession> recordActivityResult(
    ActivitySessionResult result, {
    required String vehicleId,
  }) => owner.command(
    () => super.recordActivityResult(result, vehicleId: vehicleId),
  );
  @override
  Future<bool> deleteActivityHistoryEntry(
    String entryId, {
    bool deleteLinkedRewards = false,
  }) => owner.command(
    () => super.deleteActivityHistoryEntry(
      entryId,
      deleteLinkedRewards: deleteLinkedRewards,
    ),
  );
}

class CoordinatedMealProgress extends LocalMealProgressService {
  CoordinatedMealProgress(this.owner) : super(owner.database, owner.avatars);
  final ActiveSessionCoordinator owner;
  late final _activeSessions = CoordinatedMealStore(owner);
  @override
  ActiveMealTimerSessionStore get activeSessions => _activeSessions;
  @override
  Future<RecordedMealSession> recordMealResult(
    MealSessionResult result, {
    required String vehicleId,
  }) =>
      owner.command(() => super.recordMealResult(result, vehicleId: vehicleId));
  @override
  Future<bool> deleteMealHistoryEntry(
    String entryId, {
    bool deleteLinkedRewards = false,
  }) => owner.command(
    () => super.deleteMealHistoryEntry(
      entryId,
      deleteLinkedRewards: deleteLinkedRewards,
    ),
  );
  @override
  Future<void> acknowledgeResult(String sessionId) =>
      owner.command(() => super.acknowledgeResult(sessionId));
}

class CoordinatedDailyStore extends SqliteActiveActivityTimerSessionStore {
  CoordinatedDailyStore(this.owner, {this.handle, this.generation})
    : super(owner.database, avatarImages: owner.avatars);
  final ActiveSessionCoordinator owner;
  final UnifiedSessionHandle? handle;
  final int? generation;
  @override
  bool get usesCoordinatedAudio => true;
  Future<T> _write<T>(Future<T> Function() operation) => handle == null
      ? owner.command(operation)
      : owner.fromView(handle!, generation!, operation);
  @override
  Future<void> save(
    ActiveActivityTimerSession session, {
    int? expectedRevision,
  }) => _write(() async {
    await super.load();
    await super.save(session, expectedRevision: expectedRevision);
  });
  @override
  Future<void> clear({SessionKey? expectedKey, int? expectedRevision}) =>
      _write(
        () => super.clear(
          expectedKey: expectedKey,
          expectedRevision: expectedRevision,
        ),
      );
  @override
  Future<void> savePendingResult(PendingActivityResult result) =>
      _write(() async {
        await super.load();
        await super.savePendingResult(result);
      });
  @override
  Future<bool> updatePendingResultIfSessionMatches(
    String sessionId,
    ActivitySessionResult result,
  ) => owner.command(
    () => super.updatePendingResultIfSessionMatches(sessionId, result),
  );
  @override
  Future<void> clearPendingResult(String sessionId) =>
      owner.command(() => super.clearPendingResult(sessionId));
}

class CoordinatedMealStore extends ActiveMealTimerSessionStore {
  CoordinatedMealStore(this.owner, {this.handle, this.generation})
    : super(owner.database, owner.avatars);
  final ActiveSessionCoordinator owner;
  final UnifiedSessionHandle? handle;
  final int? generation;
  @override
  bool get usesCoordinatedAudio => true;
  Future<T> _write<T>(Future<T> Function() operation) => handle == null
      ? owner.command(operation)
      : owner.fromView(handle!, generation!, operation);
  @override
  Future<void> save(ActiveMealTimerSession session) => owner.command(() async {
    if (session.pendingCompletion != null &&
        (await owner.database.mealtime.outcome(session.sessionId))?.status ==
            OutcomeStatus.completed) {
      return;
    }
    if (handle != null) {
      return owner.fromCurrentView(
        handle!,
        generation!,
        () => super.save(session),
      );
    }
    return super.save(session);
  });
  @override
  Future<void> clear() => handle == null
      ? _write(() => super.clear())
      : owner.command(() async {
          if (await owner.database.mealtime.outcome(handle!.key.sessionId) !=
              null) {
            return;
          }
          // No unscoped clear after a route has been superseded.
          await owner.fromCurrentView(
            handle!,
            generation!,
            () => super.clear(),
          );
        });
}
