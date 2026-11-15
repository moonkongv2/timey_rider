import '../../features/mealtime/services/orientation_service.dart' as meal;
import '../../services/orientation_service.dart';
import '../../services/screen_awake_service.dart';

/// Serialize native side effects. A late cleanup from an old route cannot
/// override the settings of the newest visible route.
class PresentationLeaseOwner {
  PresentationLeaseOwner({
    this.orientation = const SystemOrientationService(),
    this.awake = const WakelockScreenAwakeService(),
  });
  final OrientationService orientation;
  final ScreenAwakeService awake;
  int _generation = 0;
  Future<void> _commands = Future.value();
  PresentationLease acquire() {
    final lease = PresentationLease._(this, ++_generation);
    // Baseline also releases a prior timer's wakelock before a result/home.
    apply(lease.generation, () => awake.setEnabled(false)).catchError((Object _) {});
    return lease;
  }

  Future<void> apply(int generation, Future<void> Function() operation) {
    final next = _commands.then((_) async {
      if (generation == _generation) await operation();
    });
    _commands = next.catchError((Object _) {});
    return next;
  }

  Future<void> release(int generation) async {
    if (generation != _generation) return;
    final next = ++_generation;
    await apply(next, () async {
      await orientation.lockPortrait();
      await awake.setEnabled(false);
    });
  }

  Future<void> get pendingCommands => _commands;
}

class PresentationLease
    implements OrientationService, meal.OrientationService, ScreenAwakeService {
  PresentationLease._(this.owner, this.generation);
  final PresentationLeaseOwner owner;
  final int generation;
  @override
  Future<void> lockPortrait() =>
      owner.apply(generation, owner.orientation.lockPortrait);
  @override
  Future<void> allowTimerOrientations() =>
      owner.apply(generation, owner.orientation.allowTimerOrientations);
  @override
  Future<void> allowMealFlowOrientations() => allowTimerOrientations();
  @override
  Future<void> setEnabled(bool value) =>
      owner.apply(generation, () => owner.awake.setEnabled(value));
  bool get isCurrent => generation == owner._generation;
  Future<void> release() => owner.release(generation);
}
