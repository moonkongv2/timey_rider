import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_completion_status.dart';
import 'package:timey_rider/models/activity_session_result.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';

final unifiedTestStart = DateTime.utc(2026, 11, 14, 8);
ActivitySessionResult dailyResult(
  String id, {
  bool? receiveSticker = true,
  ActivityCompletionStatus status = ActivityCompletionStatus.completedBeforeEnd,
  String activityId = 'brushing',
}) => ActivitySessionResult(
  activityId: activityId,
  sessionId: id,
  startedAt: unifiedTestStart,
  endedAt: unifiedTestStart.add(const Duration(minutes: 2)),
  targetDuration: const Duration(minutes: 3),
  actualDuration: const Duration(minutes: 2),
  completedBeforeEnd: true,
  completionStatus: status,
  receiveSticker: receiveSticker,
);

Future<void> prepareDaily(
  LocalStateDatabase database,
  ActivitySessionResult result,
) async {
  final services = SqliteDailyServices(database);
  final session = ActiveActivityTimerSession(
    sessionId: result.sessionId!,
    startedAt: result.startedAt,
    config: ActivityTimerConfig.defaults().copyWith(
      activityId: result.activityId,
      duration: result.targetDuration,
    ),
    state: ActiveActivityTimerSessionState.running,
  );
  await services.activeSessions.save(session);
  await services.activeSessions.savePendingResult(
    PendingActivityResult(session: session, result: result),
  );
}

Future<void> prepareMeal(LocalStateDatabase database, String id) async {
  final before = await database.loadSession();
  final settings = (await database.mealtime.load()).payload['settings'] as Map;
  final profile = (await database.shared.load()).payload['profile'] as Map;
  await database.startSession(
    SessionEnvelope(
      key: SessionKey(AppMode.mealtime, id),
      phase: SessionPhase.committing,
      config: {
        ...Map<String, Object?>.from(settings),
        ...Map<String, Object?>.from(profile),
      },
      startedAt: unifiedTestStart,
      pendingResult: {
        'confirmed': true,
        'completionStatus': 'completedBeforeArrival',
      },
    ),
    expectedRevision: before.revision,
  );
}

/// Storage fixture for the future Meal adapter, not an implementation of it.
CompletionChange mealCompletionFixture(
  JsonMap progress,
  SessionEnvelope session,
) {
  final id = session.key.sessionId;
  final reward = 'sticker_vehicle_${session.config['vehicleId']}';
  final history = <Object?>[
    {
      'id': id,
      'startedAt': unifiedTestStart.toIso8601String(),
      'endedAt': unifiedTestStart
          .add(const Duration(minutes: 2))
          .toIso8601String(),
      'rewardIds': [reward],
      'completionStatus': 'completedBeforeArrival',
    },
    ...progress['history'] as List,
  ];
  final inventory = (progress['inventory'] as List)
      .map((e) => Map<String, Object?>.from(e as Map))
      .toList();
  final index = inventory.indexWhere((e) => e['rewardId'] == reward);
  if (index < 0) {
    inventory.add({
      'rewardId': reward,
      'count': 1,
      'acquiredAt': unifiedTestStart.toIso8601String(),
    });
  } else {
    inventory[index]['count'] = (inventory[index]['count'] as int) + 1;
  }
  return CompletionChange(
    progress: {...progress, 'history': history, 'inventory': inventory},
    result: {
      'id': id,
      'rewardIds': [reward],
    },
  );
}

Future<JsonMap> mealConfig(LocalStateDatabase database) async => {
  ...Map<String, Object?>.from(
    (await database.mealtime.load()).payload['settings'] as Map,
  ),
  ...Map<String, Object?>.from(
    (await database.shared.load()).payload['profile'] as Map,
  ),
};
