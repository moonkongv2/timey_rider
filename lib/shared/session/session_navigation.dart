import '../../l10n/app_texts.dart';
import '../storage/sqlite_activity_progress_service.dart';
import '../../services/vehicle_pack_purchase_controller.dart';
import '../../navigation/app_route_observer.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../app_mode.dart';
import '../../catalogs/vehicle_catalog.dart';
import '../../catalogs/vehicle_unlock_catalog.dart';
import '../../models/active_activity_timer_session.dart';
import '../../models/activity_history_entry.dart';
import '../../models/activity_session_result.dart';
import '../../screens/timer_screen.dart' as daily;
import '../../screens/result_screen.dart' as daily_result;
import '../../features/mealtime/models/active_meal_timer_session.dart';
import '../../features/mealtime/models/meal_session_result.dart';
import '../../features/mealtime/screens/timer_screen.dart' as meal;
import '../../features/mealtime/screens/result_screen.dart' as meal_result;
import '../../features/mealtime/services/local_meal_progress_service.dart';
import '../profile/shared_app_scope.dart';
import '../profile/shared_app_controller.dart';
import '../storage/storage_models.dart';
import 'active_session_coordinator.dart';
import 'coordinated_services.dart';
import 'presentation_lease.dart';
import 'session_texts.dart';
import '../widgets/session_banner_actions.dart';

enum TimerSessionSaveResult { saved, noSnapshot, busy, failed }

void showSessionSaveFailure(BuildContext context, {VoidCallback? onRetry}) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(SessionTexts(context).saveError),
        action: onRetry == null
            ? null
            : SnackBarAction(
                label: AppTexts.of(context).common.retry,
                onPressed: onRetry,
              ),
      ),
    );

Future<void> returnToSessionHome(
  BuildContext context,
  AppMode mode, {
  bool Function()? isCurrent,
}) async {
  await SharedAppScope.of(
    context,
  ).navigation!.returnToHome(mode, isCurrent: isCurrent);
}

Future<bool> startUnifiedTimer(
  BuildContext context,
  AppMode mode,
  JsonMap config, {
  bool reuseCourseWithLatestProfile = false,
  Future<void> Function()? onReserved,
}) async {
  final app = SharedAppScope.of(context);
  if (app.purchases.state.status ==
      VehiclePackPurchaseStatus.purchaseInProgress) {
    return false;
  }
  final owner = app.sessions;
  final before = owner.active;
  final revision = owner.revision;
  SessionKey? replacing;
  if (before != null) {
    final texts = SessionTexts(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(texts.active),
        content: Text(texts.modeTitle(before.key.mode)),
        actions: [
          TextButton(
            key: const ValueKey('sessionStay'),
            onPressed: () => Navigator.pop(dialog, 'stay'),
            child: Text(texts.stay),
          ),
          TextButton(
            key: const ValueKey('sessionReview'),
            onPressed: () => Navigator.pop(dialog, 'review'),
            child: Text(texts.resumeAction(before)),
          ),
          if (before.pendingResult == null)
            FilledButton(
              key: const ValueKey('sessionReplace'),
              onPressed: () => Navigator.pop(dialog, 'replace'),
              child: Text(texts.replace),
            ),
        ],
      ),
    );
    if (!context.mounted) return false;
    if (choice == 'review') {
      await reviewUnifiedSession(context, before.key, onlyIfActive: true);
      return false;
    }
    if (choice != 'replace') return false;
    replacing = before.key;
  }
  if (app.purchases.state.status ==
      VehiclePackPurchaseStatus.purchaseInProgress) {
    return false;
  }
  final newConfig = reuseCourseWithLatestProfile
      ? {...config, ...app.presentationProfile}
      : config;
  if (reuseCourseWithLatestProfile &&
      !VehicleUnlockCatalog.isVehicleUnlocked(
        newConfig['vehicleId'] as String? ?? VehicleCatalog.motorcycle.id,
        app.purchases.state.entitlement,
      )) {
    newConfig['vehicleId'] = VehicleCatalog.motorcycle.id;
  }
  final UnifiedSessionHandle handle;
  try {
    handle = await owner.prepare(
      mode,
      newConfig,
      replacing: replacing,
      expectedRevision: revision,
    );
  } catch (_) {
    if (context.mounted) showSessionSaveFailure(context);
    return false;
  }
  try {
    await onReserved?.call();
  } catch (_) {
    if (context.mounted) showSessionSaveFailure(context);
  }
  try {
    if (context.mounted) await _openTimer(app, handle.key);
  } catch (_) {
    if (context.mounted) showSessionSaveFailure(context);
  }
  return true;
}

Future<void> _openTimer(
  SharedAppController app,
  SessionKey key, {
  bool Function()? isCurrent,
}) async {
  app.sessions.refreshFromClock();
  final handle = app.sessions.handle;
  if (handle == null || handle.key != key) return;
  late JsonMap previousConfig;
  void saveConfig(JsonMap next) {
    final baseline = previousConfig;
    // Compare consecutive edits even when their writes are still queued.
    previousConfig = next;
    unawaited(app.saveModeConfig(key.mode, next, baseline: baseline));
  }

  late final Widget screen;
  {
    if (key.mode == AppMode.daily) {
      final session = handle.dailySnapshot();
      previousConfig = ActiveActivityTimerSession.encodeConfig(session.config);
      screen = daily.TimerScreen(
        config: session.config,
        restoredSession: handle.preparing ? null : session,
        sessionHandle: handle,
        activeSessionStore: CoordinatedDailyStore(app.sessions),
        activityProgressService: app.dailyProgress,
        onConfigChanged: (config) =>
            saveConfig(ActiveActivityTimerSession.encodeConfig(config)),
      );
    } else {
      final session = handle.mealSnapshot();
      previousConfig = ActiveMealTimerSession.encodeConfig(session.config);
      screen = meal.TimerScreen(
        config: session.config,
        restoredSession: handle.preparing ? null : session,
        sessionHandle: handle,
        mealProgressService: app.mealProgress,
        onConfigChanged: (config) =>
            saveConfig(ActiveMealTimerSession.encodeConfig(config)),
      );
    }
  }
  await app.navigation!.showTimer(
    key.mode,
    () => screen,
    isCurrent: () =>
        app.sessions.active?.key == key && (isCurrent?.call() ?? true),
  );
}

Future<void> reviewUnifiedSession(
  BuildContext context,
  SessionKey key, {
  bool onlyIfActive = false,
}) async {
  if (!context.mounted) return;
  final app = SharedAppScope.of(context);
  if (app.purchases.state.status ==
      VehiclePackPurchaseStatus.purchaseInProgress) {
    return;
  }
  final owner = app.sessions;
  // Old finish-drive callbacks must not pull a user away from another route.
  final route = ModalRoute.of(context);
  bool isCurrent() =>
      context.mounted &&
      (route == null || route.isCurrent) &&
      (!onlyIfActive || owner.active?.key == key);
  if (!isCurrent()) return;
  try {
    if (owner.active?.key == key && owner.active!.pendingResult == null) {
      if (owner.active?.phase == SessionPhase.arrived) {
        await owner.acknowledgeAlarm(expectedKey: key);
      }
      if (isCurrent()) await _openTimer(app, key, isCurrent: isCurrent);
      return;
    }
    if (owner.active?.key == key &&
        owner.active!.pendingResult?['confirmed'] == true) {
      await owner.retryRecovery();
    }
    final store = key.mode == AppMode.daily
        ? app.database.daily
        : app.database.mealtime;
    final outcome = await store.outcome(key.sessionId);
    if (outcome != null && outcome.status != OutcomeStatus.completed) return;
    if (key.mode == AppMode.daily) {
      final activeStore = CoordinatedDailyStore(owner);
      final pending = await activeStore.loadPendingResult();
      ActivitySessionResult result;
      JsonMap config;
      if (outcome != null) {
        final e = ActivityHistoryEntry.fromJson(
          Map<String, Object?>.from(outcome.result!['entry'] as Map),
        );
        result = ActivitySessionResult(
          sessionId: e.id,
          activityId: e.activityId,
          startedAt: e.startedAt,
          endedAt: e.endedAt,
          targetDuration: e.targetDuration,
          actualDuration: e.actualDuration,
          completedBeforeEnd: e.completedBeforeEnd,
          completionStatus: e.completionStatus,
          selectedMarkerIds: e.selectedMarkerIds,
          receiveSticker: e.rewardIds.isNotEmpty,
        );
        config = app.avatars.resolveProfilePaths(outcome.config!);
      } else {
        if (pending?.session.sessionId != key.sessionId) return;
        result = pending!.result;
        config = ActiveActivityTimerSession.encodeConfig(
          pending.session.config,
        );
      }
      if (!isCurrent()) return;
      await app.navigation!.showResult(
        key.mode,
        (_) => UnifiedResultBoundary(
          app: app,
          sessionKey: key,
          builder: (lease) => daily_result.ResultScreen(
            result: result,
            recordedSession: outcome == null
                ? null
                : decodeRecordedDaily(outcome.result!),
            config: ActiveActivityTimerSession.decodeConfig(config),
            activityProgressService: app.dailyProgress,
            activeSessionStore: activeStore,
            orientationService: lease,
            onConfigChanged: (next) => unawaited(
              app.saveModeConfig(
                AppMode.daily,
                ActiveActivityTimerSession.encodeConfig(next),
                baseline: config,
              ),
            ),
          ),
        ),
        isCurrent: isCurrent,
      );
    } else {
      if (outcome == null) return;
      final recorded = decodeRecordedMeal(outcome.result!);
      final e = recorded.entry;
      if (!isCurrent()) return;
      await app.navigation!.showResult(
        key.mode,
        (_) => UnifiedResultBoundary(
          app: app,
          sessionKey: key,
          builder: (lease) => meal_result.ResultScreen(
            result: MealSessionResult(
              sessionId: e.id,
              startedAt: e.startedAt,
              endedAt: e.endedAt,
              targetDuration: e.targetDuration,
              actualDuration: e.actualDuration,
              completedBeforeArrival: e.completedBeforeArrival,
              mealCompleted: e.mealCompleted,
              completionStatus: e.completionStatus,
              selectedIngredientIds: e.selectedIngredientIds,
            ),
            recordedSession: recorded,
            config: ActiveMealTimerSession.decodeConfig(
              app.avatars.resolveProfilePaths(outcome.config!),
            ),
            mealProgressService: app.mealProgress,
            orientationService: lease,
            onConfigChanged: (next) => unawaited(
              app.saveModeConfig(
                AppMode.mealtime,
                ActiveMealTimerSession.encodeConfig(next),
                baseline: app.avatars.resolveProfilePaths(outcome.config!),
              ),
            ),
          ),
        ),
        isCurrent: isCurrent,
      );
    }
  } catch (_) {
    if (context.mounted) showSessionSaveFailure(context);
  }
}

/// Above the Navigator so selector and both real homes see recoverable sessions.
class GlobalSessionBanner extends StatelessWidget {
  const GlobalSessionBanner({
    super.key,
    required this.app,
    required this.contextForNavigation,
    required this.child,
  });
  final SharedAppController app;
  final BuildContext? Function() contextForNavigation;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: child),
      if (!app.isReady && app.error != null)
        Material(
          child: SessionBannerActions(
            actions: [
              TextButton(
                key: const ValueKey('sessionRecoveryRetry'),
                onPressed: () =>
                    unawaited(app.initialize().catchError((Object _) {})),
                child: Text(SessionTexts(context).saveError),
              ),
            ],
          ),
        ),
      if (app.isReady)
        AnimatedBuilder(
          animation: Listenable.merge([
            app.sessions,
            appRouteObserver.currentRoute,
          ]),
          builder: (context, _) {
            final owner = app.sessions;
            if (owner.error != null && owner.error is! StorageConflict) {
              return Material(
                child: SessionBannerActions(
                  actions: [
                    TextButton(
                      key: const ValueKey('sessionCommandRetry'),
                      onPressed: () => unawaited(
                        owner.retryRecovery().catchError((Object _) {}),
                      ),
                      child: Text(SessionTexts(context).saveError),
                    ),
                  ],
                ),
              );
            }
            final active = owner.active;
            final navigationBusy =
                app.purchases.state.status ==
                VehiclePackPurchaseStatus.purchaseInProgress;
            final key = active?.key ?? owner.outcomes.firstOrNull?.key;
            final routeName =
                appRouteObserver.currentRoute.value?.settings.name ?? '';
            final visible =
                routeName.endsWith('/timer') || routeName.endsWith('/result');
            if (key == null || visible) return const SizedBox.shrink();
            final texts = SessionTexts(context);
            return Material(
              key: const ValueKey('globalSessionBanner'),
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: SessionBannerActions(
                actions: [
                  TextButton(
                    key: const ValueKey('sessionBannerReview'),
                    onPressed: navigationBusy
                        ? null
                        : () {
                            final c = contextForNavigation();
                            if (c != null) {
                              unawaited(reviewUnifiedSession(c, key));
                            }
                          },
                    child: Text(
                      '${texts.modeTitle(key.mode)} · ${active?.phase == SessionPhase.arrived ? texts.arrived : texts.review}',
                    ),
                  ),
                  if (active != null && owner.outcomes.isNotEmpty)
                    TextButton(
                      key: const ValueKey('sessionBannerResults'),
                      onPressed: navigationBusy
                          ? null
                          : () {
                              final c = contextForNavigation();
                              if (c != null) {
                                unawaited(
                                  reviewUnifiedSession(
                                    c,
                                    owner.outcomes.first.key,
                                  ),
                                );
                              }
                            },
                      child: Text(texts.results(owner.outcomes.length)),
                    ),
                  if (active?.phase == SessionPhase.arrived &&
                      active?.alarmAcknowledged == false)
                    TextButton.icon(
                      key: const ValueKey('sessionBannerMute'),
                      label: Text(texts.mute),
                      icon: const Icon(Icons.volume_off),
                      onPressed: () => unawaited(
                        owner
                            .acknowledgeAlarm(expectedKey: key)
                            .catchError((Object _) {}),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
    ],
  );
}

/// A back gesture closes a committed result explicitly. An unconfirmed Daily
/// choice remains pending and recoverable. Failed acknowledgement keeps its banner.
class UnifiedResultBoundary extends StatefulWidget {
  const UnifiedResultBoundary({
    super.key,
    required this.app,
    required this.sessionKey,
    required this.builder,
  });
  final SharedAppController app;
  final SessionKey sessionKey;
  final Widget Function(PresentationLease) builder;

  @override
  State<UnifiedResultBoundary> createState() => _UnifiedResultBoundaryState();
}

class _UnifiedResultBoundaryState extends State<UnifiedResultBoundary> {
  late final PresentationLease _lease;

  @override
  void initState() {
    super.initState();
    _lease = widget.app.sessions.presentation.acquire();
  }

  @override
  void dispose() {
    unawaited(_lease.release().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        unawaited(
          acknowledgeUnifiedResult(
            widget.app,
            widget.sessionKey,
          ).catchError((Object _) {}),
        );
      }
    },
    child: widget.builder(_lease),
  );
}

Future<void> acknowledgeUnifiedResult(
  SharedAppController app,
  SessionKey key,
) => app.sessions.command(() async {
  final store = key.mode == AppMode.daily
      ? app.database.daily
      : app.database.mealtime;
  final outcome = await store.outcome(key.sessionId);
  if (outcome?.status == OutcomeStatus.completed) {
    await store.acknowledge(key.sessionId, DateTime.now());
  }
});
