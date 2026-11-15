import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/services/orientation_service.dart';
import 'package:timey_rider/services/screen_awake_service.dart';
import 'package:timey_rider/shared/session/presentation_lease.dart';

class _Orientation implements OrientationService {
  String current = 'portrait';
  Completer<void>? blocked;
  @override
  Future<void> lockPortrait() async {
    await blocked?.future;
    current = 'portrait';
  }

  @override
  Future<void> allowTimerOrientations() async {
    current = 'timer';
  }
}

class _Awake implements ScreenAwakeService {
  bool enabled = false;
  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }
}

void main() {
  test(
    'old async cleanup finishes before the newest presentation and cannot disable it',
    () async {
      final orientation = _Orientation();
      final awake = _Awake();
      final owner = PresentationLeaseOwner(
        orientation: orientation,
        awake: awake,
      );
      final old = owner.acquire();
      await owner.pendingCommands;
      await old.allowTimerOrientations();
      await old.setEnabled(true);
      orientation.blocked = Completer<void>();
      final cleanup = old.release();
      await pumpEventQueue();
      final current = owner.acquire();
      final allow = current.allowTimerOrientations();
      final enable = current.setEnabled(true);
      orientation.blocked!.complete();
      await cleanup;
      await allow;
      await enable;
      await old.lockPortrait();
      await old.setEnabled(false);
      expect(orientation.current, 'timer');
      expect(awake.enabled, isTrue);
      await current.release();
      expect(orientation.current, 'portrait');
      expect(awake.enabled, isFalse);
    },
  );
  test(
    'result lease releases timer wakelock and obsolete cleanup is ignored',
    () async {
      final orientation = _Orientation();
      final awake = _Awake();
      final owner = PresentationLeaseOwner(
        orientation: orientation,
        awake: awake,
      );
      final timer = owner.acquire();
      await timer.setEnabled(true);
      final result = owner.acquire();
      await result.allowTimerOrientations();
      await timer.release();
      await owner.pendingCommands;
      expect(awake.enabled, isFalse);
      expect(orientation.current, 'timer');
      await result.release();
      expect(orientation.current, 'portrait');
    },
  );
}
