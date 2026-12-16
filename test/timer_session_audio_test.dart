import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/catalogs/activity_marker_catalog.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/timer_screen.dart';
import 'package:timey_rider/services/active_activity_timer_session_store.dart';
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/shared/audio/audio_interruption_monitor.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/widgets/road_view.dart';
import 'package:timey_rider/widgets/timer_control_bar.dart';

import 'support/fake_audio_interruption_monitor.dart';
import 'support/timer_test_harness.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('TimerScreen passes marker ids to road markers', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            markerIds: const ['top_teeth', 'bottom_teeth'],
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final roadView = tester.widget<RoadView>(find.byType(RoadView));
    expect(
      roadView.markers,
      hasLength(
        ActivityMarkerCatalog.courseSlotCountForDuration(
          ActivityTimerConfig.defaults().duration,
        ),
      ),
    );
    expect(roadView.markers.map((marker) => marker.id).toSet(), {
      'top_teeth',
      'bottom_teeth',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('TimerScreen hides road markers when marker mode is off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            markerMode: ActivityMarkerMode.off,
            markerIds: const [],
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final roadView = tester.widget<RoadView>(find.byType(RoadView));
    expect(roadView.markers, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TimerScreen passes configured duration to the road course', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 60),
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final roadView = tester.widget<RoadView>(find.byType(RoadView));
    expect(roadView.courseDuration, const Duration(minutes: 60));
    expect(tester.takeException(), isNull);
  });

  testWidgets('TimerScreen cancels preview safely when disposed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 60),
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('TimerScreen saves an active session when started', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    final startedAt = DateTime(2026, 6, 10, 8);
    final store = ActiveActivityTimerSessionStore();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 35),
            childName: '지율',
            vehicleId: 'bus',
          ),
          activityProgressService: LocalActivityProgressService(),
          now: () => startedAt,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final session = await store.load();
    expect(session, isNotNull);
    expect(session!.startedAt, startedAt);
    expect(session.duration, const Duration(minutes: 35));
    expect(session.config.childName, '지율');
    expect(session.config.vehicleId, 'bus');
    expect(session.state, ActiveActivityTimerSessionState.running);
    expect(session.totalPausedDuration, Duration.zero);
    expect(session.pausedAt, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  testWidgets('TimerScreen disables controls until the timer starts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );

    var controls = tester.widget<TimerControlBar>(find.byType(TimerControlBar));
    expect(controls.onPauseResume, isNull);
    expect(controls.onComplete, isNull);

    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    controls = tester.widget<TimerControlBar>(find.byType(TimerControlBar));
    expect(controls.onPauseResume, isNotNull);
    expect(controls.onComplete, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  testWidgets('TimerScreen starts timer BGM after preview finishes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(timerAudioService.calls, ['playCourseLoading']);

    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(timerAudioService.calls, [
      'playCourseLoading',
      'stopCourseLoading',
      'playReadyStartBeep',
      'stopReadyStartBeep',
      'startOrResumeBgm',
    ]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen does not start timer BGM when sound is disabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
            soundEnabled: false,
            bgmEnabled: false,
            endAlarmEnabled: false,
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(timerAudioService.calls, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen does not repeatedly start BGM while running', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 48; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(
      timerAudioService.calls.where((call) => call == 'startOrResumeBgm'),
      ['startOrResumeBgm'],
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'TimerScreen short startup skips course loading but plays ready beep',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final timerAudioService = FakeTimerAudioService();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          home: TimerScreen(
            config: ActivityTimerConfig.defaults().copyWith(
              duration: const Duration(minutes: 5),
            ),
            activityProgressService: LocalActivityProgressService(),
            timerAudioService: timerAudioService,
            onConfigChanged: (_) {},
          ),
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }

      expect(timerAudioService.calls, [
        'playReadyStartBeep',
        'stopReadyStartBeep',
        'startOrResumeBgm',
      ]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('TimerScreen sound toggle stops course loading during startup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(timerAudioService.calls, ['playCourseLoading']);

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect(timerAudioService.calls, ['playCourseLoading', 'stopCourseLoading']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'TimerScreen lifecycle pauses and resumes course loading preview',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final timerAudioService = FakeTimerAudioService();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          home: TimerScreen(
            config: ActivityTimerConfig.defaults().copyWith(
              duration: const Duration(minutes: 10),
            ),
            activityProgressService: LocalActivityProgressService(),
            timerAudioService: timerAudioService,
            onConfigChanged: (_) {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(timerAudioService.calls, ['playCourseLoading']);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(timerAudioService.calls, [
        'playCourseLoading',
        'stopCourseLoading',
        'playCourseLoading',
      ]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('TimerScreen lifecycle does not replay ready beep', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 23; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(
      timerAudioService.calls.where((call) => call == 'playReadyStartBeep'),
      ['playReadyStartBeep'],
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(
      timerAudioService.calls.where((call) => call == 'playReadyStartBeep'),
      ['playReadyStartBeep'],
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen pauses and resumes timer BGM with controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(timerAudioService.calls.last, 'startOrResumeBgm');
    timerAudioService.calls.clear();

    tester
        .widget<TimerControlBar>(find.byType(TimerControlBar))
        .onPauseResume!();
    await tester.pump();
    tester
        .widget<TimerControlBar>(find.byType(TimerControlBar))
        .onPauseResume!();
    await tester.pump();

    expect(timerAudioService.calls, ['pauseBgm', 'startOrResumeBgm']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen syncs timer BGM with app lifecycle', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(timerAudioService.calls.last, 'startOrResumeBgm');
    timerAudioService.calls.clear();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(timerAudioService.calls, ['pauseBgm', 'startOrResumeBgm']);

    tester
        .widget<TimerControlBar>(find.byType(TimerControlBar))
        .onPauseResume!();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(timerAudioService.calls, [
      'pauseBgm',
      'startOrResumeBgm',
      'pauseBgm',
    ]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen toggles sound and syncs timer BGM', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    addTearDown(() async {
      await const ActiveActivityTimerSessionStore().clear();
    });
    final timerAudioService = FakeTimerAudioService();
    final changedConfigs = <ActivityTimerConfig>[];
    final store = ActiveActivityTimerSessionStore();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: changedConfigs.add,
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(timerAudioService.calls.last, 'startOrResumeBgm');
    timerAudioService.calls.clear();

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect(changedConfigs, isEmpty);
    expect(timerAudioService.calls, ['stopBgm']);
    var session = await store.load();
    expect(session, isNotNull);
    expect(session!.config.rideMuted, isTrue);
    expect(session.config.soundEnabled, isTrue);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
    await tester.pump();

    expect(changedConfigs, isEmpty);
    expect(timerAudioService.calls, ['stopBgm', 'startOrResumeBgm']);
    session = await store.load();
    expect(session, isNotNull);
    expect(session!.config.rideMuted, isFalse);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen restored sessions sync timer BGM by state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final startedAt = DateTime(2026, 6, 10, 8);

    Future<List<String>> pumpRestored(
      ActiveActivityTimerSessionState state,
    ) async {
      final timerAudioService = FakeTimerAudioService();
      final config = ActivityTimerConfig.defaults().copyWith(
        duration: const Duration(minutes: 10),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          home: TimerScreen(
            config: ActivityTimerConfig.defaults(),
            restoredSession: ActiveActivityTimerSession(
              sessionId: 'restored-${state.name}',
              startedAt: startedAt,
              config: config,
              state: state,
              pausedAt: state == ActiveActivityTimerSessionState.paused
                  ? startedAt.add(const Duration(minutes: 2))
                  : null,
            ),
            activityProgressService: LocalActivityProgressService(),
            timerAudioService: timerAudioService,
            now: () => startedAt.add(const Duration(minutes: 3)),
            onConfigChanged: (_) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      return timerAudioService.calls;
    }

    expect(await pumpRestored(ActiveActivityTimerSessionState.running), [
      'startOrResumeBgm',
      'stopBgm',
      'stopAll',
    ]);
    expect(await pumpRestored(ActiveActivityTimerSessionState.paused), [
      'pauseBgm',
      'stopBgm',
      'stopAll',
    ]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen stops injected timer audio service on dispose', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
            soundEnabled: false,
            bgmEnabled: false,
            endAlarmEnabled: false,
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(timerAudioService.calls, ['stopAll']);
  });

  testWidgets('TimerScreen stops timer BGM when timer arrives', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var now = DateTime(2026, 6, 10, 8);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(seconds: 1),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          now: () => now,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(timerAudioService.calls.last, 'startOrResumeBgm');
    timerAudioService.calls.clear();

    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 250));

    expect(timerAudioService.calls, ['stopBgm', 'startTimerEndAlarm']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen stops timer BGM on manual completion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final timerAudioService = FakeTimerAudioService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(timerAudioService.calls.last, 'startOrResumeBgm');
    timerAudioService.calls.clear();

    tester.widget<TimerControlBar>(find.byType(TimerControlBar)).onComplete!();
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pump();

    expect(timerAudioService.calls.first, 'stopBgm');
    expect(timerAudioService.calls, contains('playFinishDriveLongSfx'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen plays marker SFX when a course marker is passed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final startedAt = DateTime(2026, 6, 10, 8);
    var now = startedAt;
    final timerAudioService = FakeTimerAudioService();
    final config = ActivityTimerConfig.defaults().copyWith(
      duration: const Duration(minutes: 10),
      markerIds: const ['top_teeth', 'bottom_teeth'],
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: config,
          restoredSession: ActiveActivityTimerSession(
            sessionId: 'marker-sfx-session',
            startedAt: startedAt,
            config: config,
            state: ActiveActivityTimerSessionState.running,
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          now: () => now,
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(timerAudioService.calls, ['startOrResumeBgm']);

    now = startedAt.add(const Duration(minutes: 2));
    await tester.pump(const Duration(milliseconds: 250));

    expect(timerAudioService.calls, contains('playMarkerSfx'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen does not play marker SFX when sound is disabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final startedAt = DateTime(2026, 6, 10, 8);
    var now = startedAt;
    final timerAudioService = FakeTimerAudioService();
    final config = ActivityTimerConfig.defaults().copyWith(
      duration: const Duration(minutes: 10),
      markerIds: const ['top_teeth', 'bottom_teeth'],
      soundEnabled: false,
      bgmEnabled: false,
      endAlarmEnabled: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: config,
          restoredSession: ActiveActivityTimerSession(
            sessionId: 'marker-sfx-muted-session',
            startedAt: startedAt,
            config: config,
            state: ActiveActivityTimerSessionState.running,
          ),
          activityProgressService: LocalActivityProgressService(),
          timerAudioService: timerAudioService,
          now: () => now,
          onConfigChanged: (_) {},
        ),
      ),
    );
    await tester.pump();

    now = startedAt.add(const Duration(minutes: 2));
    await tester.pump(const Duration(milliseconds: 250));

    expect(timerAudioService.calls, isNot(contains('playMarkerSfx')));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('TimerScreen updates active session when paused and resumed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    var now = DateTime(2026, 6, 10, 8);
    final store = ActiveActivityTimerSessionStore();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 35),
          ),
          activityProgressService: LocalActivityProgressService(),
          now: () => now,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(milliseconds: 250));
    tester
        .widget<TimerControlBar>(find.byType(TimerControlBar))
        .onPauseResume!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final pausedSession = await store.load();
    expect(pausedSession, isNotNull);
    expect(pausedSession!.state, ActiveActivityTimerSessionState.paused);
    expect(pausedSession.pausedAt, now);
    expect(pausedSession.totalPausedDuration, Duration.zero);

    now = now.add(const Duration(minutes: 3));
    tester
        .widget<TimerControlBar>(find.byType(TimerControlBar))
        .onPauseResume!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final resumedSession = await store.load();
    expect(resumedSession, isNotNull);
    expect(resumedSession!.state, ActiveActivityTimerSessionState.running);
    expect(resumedSession.pausedAt, isNull);
    expect(resumedSession.totalPausedDuration, const Duration(minutes: 3));

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  testWidgets('TimerScreen clears active session after completion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    final store = ActiveActivityTimerSessionStore();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 10),
          ),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump(const Duration(milliseconds: 100));
    expect(await store.load(), isNotNull);

    tester.widget<TimerControlBar>(find.byType(TimerControlBar)).onComplete!();
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pump(const Duration(milliseconds: 100));

    expect(await store.load(), isNull);

    await tester.pumpAndSettle();

    expect(await store.load(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  testWidgets('TimerScreen restores progress from an active session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'savedActivityTimerPresetsInitialized': true,
    });
    addTearDown(() async {
      await const ActiveActivityTimerSessionStore().clear();
    });
    final startedAt = DateTime(2026, 6, 10, 8);
    final now = startedAt.add(const Duration(minutes: 20));
    final session = ActiveActivityTimerSession(
      sessionId: 'active-session',
      startedAt: startedAt,
      config: ActivityTimerConfig.defaults().copyWith(
        duration: const Duration(minutes: 60),
        vehicleId: 'bus',
      ),
      state: ActiveActivityTimerSessionState.running,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        home: TimerScreen(
          config: ActivityTimerConfig.defaults(),
          restoredSession: session,
          activityProgressService: LocalActivityProgressService(),
          now: () => now,
          onConfigChanged: (_) {},
        ),
      ),
    );
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final roadView = tester.widget<RoadView>(find.byType(RoadView));
    expect(roadView.courseDuration, const Duration(minutes: 60));
    expect(roadView.vehicle.id, 'bus');
    expect(roadView.progress, closeTo(1 / 3, 0.01));
    expect(
      tester.widget<TimerScreen>(find.byType(TimerScreen)).restoredSession,
      session,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  group('BGM lifecycle policy, interruptions, and async race safety', () {
    Future<void> pumpRunningDaily(
      WidgetTester tester, {
      required FakeTimerAudioService audio,
      FakeMotivationAudioService? voice,
      AudioInterruptionMonitor? monitor,
      DateTime Function()? now,
      ActivityTimerConfig? config,
      ActiveActivityTimerSessionState state =
          ActiveActivityTimerSessionState.running,
      DateTime? startedAt,
      bool restored = true,
      UnifiedSessionHandle? sessionHandle,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final effectiveStart = startedAt ?? DateTime(2026, 6, 10, 8);
      final effectiveConfig =
          config ??
          ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 5),
          );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          home: TimerScreen(
            config: effectiveConfig,
            restoredSession: restored
                ? ActiveActivityTimerSession(
                    sessionId: 'bgm-policy-daily',
                    startedAt: effectiveStart,
                    config: effectiveConfig,
                    state: state,
                    pausedAt: state == ActiveActivityTimerSessionState.paused
                        ? effectiveStart.add(const Duration(seconds: 10))
                        : null,
                  )
                : null,
            activityProgressService: LocalActivityProgressService(),
            timerAudioService: sessionHandle == null ? audio : null,
            motivationAudioService: voice,
            audioInterruptionMonitor: monitor,
            sessionHandle: sessionHandle,
            now: now ?? () => effectiveStart.add(const Duration(seconds: 10)),
            onConfigChanged: (_) {},
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('external audio pauses BGM while the ride keeps time', (
      tester,
    ) async {
      final audio = FakeTimerAudioService();
      final monitor = FakeAudioInterruptionMonitor();
      addTearDown(monitor.dispose);
      final started = DateTime(2026, 6, 10, 8);
      var now = started.add(const Duration(seconds: 10));
      await pumpRunningDaily(
        tester,
        audio: audio,
        monitor: monitor,
        startedAt: started,
        now: () => now,
      );
      expect(audio.calls, ['startOrResumeBgm']);
      monitor.state = const AudioSystemState(isOtherAudioPlaying: true);
      monitor.emitExternalAudioBegan();
      await tester.pump();
      expect(audio.calls, ['startOrResumeBgm', 'pauseBgm']);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      now = started.add(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('04:40'), findsWidgets);

      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(
        audio.calls.where((call) => call == 'startOrResumeBgm'),
        hasLength(1),
      );
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      monitor.state = const AudioSystemState();
      final toggle = find.byKey(const ValueKey('timerSoundToggleButton'));
      await tester.tap(toggle);
      await tester.pump();
      await tester.tap(toggle);
      await tester.pump();
      expect(
        audio.calls.where((call) => call == 'startOrResumeBgm'),
        hasLength(2),
      );
    });

    testWidgets(
      'late initial lookup cannot start audio after the screen closes',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor()..holdQueries = true;
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        expect(monitor.pendingQueries, hasLength(1));
        await tester.pumpWidget(const SizedBox.shrink());
        monitor.pendingQueries.single.complete(const AudioSystemState());
        await tester.pump();
        expect(audio.calls, ['stopAll']);
      },
    );

    for (final alarmEnabled in [true, false]) {
      testWidgets(
        'Daily alarm and BGM are independent, alarm enabled: $alarmEnabled',
        (tester) async {
          final audio = FakeTimerAudioService();
          final started = DateTime(2026, 6, 10, 8);
          var now = started.add(const Duration(seconds: 10));
          await pumpRunningDaily(
            tester,
            audio: audio,
            startedAt: started,
            now: () => now,
            config: ActivityTimerConfig.defaults().copyWith(
              soundEnabled: false,
              bgmEnabled: !alarmEnabled,
              endAlarmEnabled: alarmEnabled,
            ),
          );
          expect(audio.calls.contains('startOrResumeBgm'), !alarmEnabled);
          now = started.add(const Duration(hours: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(audio.calls.contains('startTimerEndAlarm'), alarmEnabled);
        },
      );
    }

    testWidgets(
      'inactive keeps running BGM active without pause or duplicate resume',
      (tester) async {
        final audio = FakeTimerAudioService();
        await pumpRunningDaily(tester, audio: audio);
        expect(audio.calls, ['startOrResumeBgm']);
        audio.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audio.calls, isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'Android system UI keeps BGM playing and real background still checks for external audio',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor(
          requiresQuietPlaybackCheck: true,
        );
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        expect(monitor.calls, ['queryStateWithAppAudioStopped']);
        monitor.calls.clear();
        monitor.state = const AudioSystemState(
          isOtherAudioKnown: false,
          supportsSessionReactivation: false,
        );
        expect(audio.calls, ['startOrResumeBgm']);
        audio.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audio.calls, isEmpty);
        expect(monitor.calls, ['queryState']);

        monitor.calls.clear();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        monitor.state = const AudioSystemState(
          isOtherAudioPlaying: true,
          supportsSessionReactivation: false,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);
        expect(monitor.calls, ['queryStateWithAppAudioStopped']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('Android background return leaves a playing voice alone', (
      tester,
    ) async {
      final audio = FakeTimerAudioService();
      final voice = FakeMotivationAudioService();
      final monitor = FakeAudioInterruptionMonitor(
        requiresQuietPlaybackCheck: true,
      );
      addTearDown(monitor.dispose);
      await pumpRunningDaily(
        tester,
        audio: audio,
        voice: voice,
        monitor: monitor,
      );
      voice.isPlaying = true;
      monitor.calls.clear();
      monitor.state = const AudioSystemState(
        isOtherAudioKnown: false,
        supportsSessionReactivation: false,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(monitor.calls, ['queryState', 'queryState']);
      expect(voice.stopCount, 0);
      expect(audio.calls, ['startOrResumeBgm', 'pauseBgm', 'startOrResumeBgm']);
    });

    testWidgets(
      'background pauses once on hidden and only resumes on resumed',
      (tester) async {
        final audio = FakeTimerAudioService();
        await pumpRunningDaily(tester, audio: audio);
        audio.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audio.calls, isEmpty);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'timer expiring while inactive stops BGM immediately and defers alarm until resumed',
      (tester) async {
        final startedAt = DateTime(2026, 6, 10, 8);
        var now = startedAt.add(const Duration(seconds: 10));
        final audio = FakeTimerAudioService();
        await pumpRunningDaily(
          tester,
          audio: audio,
          startedAt: startedAt,
          now: () => now,
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(seconds: 30),
          ),
        );
        audio.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(audio.calls, isEmpty);

        now = startedAt.add(const Duration(seconds: 35));
        await tester.pump(const Duration(milliseconds: 250));
        expect(audio.calls, ['stopBgm']);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audio.calls, ['stopBgm', 'startTimerEndAlarm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('rapid lifecycle transitions avoid duplicate BGM commands', (
      tester,
    ) async {
      final audio = FakeTimerAudioService();
      await pumpRunningDaily(tester, audio: audio);
      audio.calls.clear();

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }

      expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets(
      'background arrival, user pause, or sound off prevents resume on resumed',
      (tester) async {
        final startedAt = DateTime(2026, 6, 10, 8);
        var now = startedAt.add(const Duration(seconds: 5));
        final audio = FakeTimerAudioService();
        await pumpRunningDaily(
          tester,
          audio: audio,
          startedAt: startedAt,
          now: () => now,
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(seconds: 30),
          ),
        );
        audio.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        now = startedAt.add(const Duration(seconds: 35));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audio.calls, ['pauseBgm', 'stopBgm', 'startTimerEndAlarm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'initial inactive mount and preview ending during inactive wait until resumed',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        final audio = FakeTimerAudioService();
        await pumpRunningDaily(tester, audio: audio);
        expect(audio.calls.where((c) => c == 'startOrResumeBgm'), isEmpty);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audio.calls.where((c) => c == 'startOrResumeBgm'), hasLength(1));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // Preview ending while inactive must not start BGM until resumed.
        final previewAudio = FakeTimerAudioService();
        await pumpRunningDaily(tester, audio: previewAudio, restored: false);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(
          previewAudio.calls.where((c) => c == 'startOrResumeBgm'),
          isEmpty,
        );

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(
          previewAudio.calls.where((c) => c == 'startOrResumeBgm'),
          hasLength(1),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'normal background resume checks queryState and suppresses when other audio plays',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.calls.clear();
        monitor.state = const AudioSystemState(isOtherAudioPlaying: true);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.calls, ['queryState']);
        expect(audio.calls, ['pauseBgm']);

        // A ride that yielded to another app stays quiet on foreground return.
        monitor.state = const AudioSystemState(isOtherAudioPlaying: false);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(audio.calls, ['pauseBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'interruptionBegan pauses, active interruption blocks resumed, ended(shouldResume:true) resumes after activation',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor(reactivationResult: false);
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();

        monitor.emitBegan();
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        // Resumed while interruption still rejects session activation.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        // Subsequent ticks do not trigger retry loop.
        final attemptsBeforeTicks = monitor.reactivatedIds.length;
        await tester.pump(const Duration(milliseconds: 500));
        expect(monitor.reactivatedIds.length, attemptsBeforeTicks);

        // Interruption ends with shouldResume=true and activation succeeds.
        monitor.reactivationResult = true;
        monitor.emitEnded(shouldResume: true);
        await tester.pump();
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'missed interruptionEnded uses two-step verification on resumed',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.state = const AudioSystemState(
          secondaryAudioShouldBeSilencedHint: true,
        );

        monitor.emitBegan();
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        // Step 1 sees silenced hint == true -> must NOT call reactivateAudioSession.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.reactivatedIds, isEmpty);
        expect(audio.calls, ['pauseBgm']);

        // Step 1 sees both false, Step 2 fails -> stays interrupted & paused.
        monitor.state = const AudioSystemState(
          isOtherAudioPlaying: false,
          secondaryAudioShouldBeSilencedHint: false,
        );
        monitor.reactivationResult = false;
        // A deliberate resume rechecks after this ride yielded to other audio.
        final toggle = find.byKey(const ValueKey('timerSoundToggleButton'));
        await tester.tap(toggle);
        await tester.pump();
        await tester.tap(toggle);
        await tester.pump();
        expect(monitor.reactivatedIds, [1]);
        expect(audio.calls, ['pauseBgm', 'stopBgm', 'pauseBgm']);

        // Next valid resumed succeeds -> confirms end & resumes.
        monitor.reactivationResult = true;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.reactivatedIds, [1, 2]);
        expect(audio.calls, [
          'pauseBgm',
          'stopBgm',
          'pauseBgm',
          'startOrResumeBgm',
        ]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'interruptionEnded(shouldResume:false) suppresses auto-resume until user escape hatch',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();

        monitor.emitBegan();
        await tester.pump();
        monitor.emitEnded(shouldResume: false);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);
        expect(monitor.reactivatedIds, isEmpty);

        // User pause -> resume escape hatch reactivates and resumes BGM.
        tester
            .widget<TimerControlBar>(find.byType(TimerControlBar))
            .onPauseResume!();
        await tester.pump();
        tester
            .widget<TimerControlBar>(find.byType(TimerControlBar))
            .onPauseResume!();
        await tester.pump();
        expect(monitor.reactivatedIds, [1]);
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        // Sound toggle OFF -> ON escape hatch also recovers after shouldResume=false.
        audio.calls.clear();
        monitor.emitBegan();
        await tester.pump();
        monitor.emitEnded(shouldResume: false);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('timerSoundToggleButton')));
        await tester.pump();
        expect(monitor.reactivatedIds, [1, 2]);
        expect(audio.calls, ['pauseBgm', 'stopBgm', 'startOrResumeBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'interruptionEnded does not resume when timer is paused, arrived, or muted',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();

        monitor.emitBegan();
        await tester.pump();
        // User pauses timer before interruption ends.
        tester
            .widget<TimerControlBar>(find.byType(TimerControlBar))
            .onPauseResume!();
        await tester.pump();
        monitor.emitEnded(shouldResume: true);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'timer ticks while awaiting queryState and reactivateAudioSession do not invalidate generation',
      (tester) async {
        final startedAt = DateTime(2026, 6, 10, 8);
        var now = startedAt.add(const Duration(seconds: 10));
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor()
          ..holdReactivations = true;
        addTearDown(monitor.dispose);
        await pumpRunningDaily(
          tester,
          audio: audio,
          monitor: monitor,
          startedAt: startedAt,
          now: () => now,
        );
        audio.calls.clear();
        monitor.holdQueries = true;

        monitor.emitBegan();
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(1));

        // Multiple timer ticks while queryState is pending.
        for (var i = 0; i < 4; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(monitor.pendingQueries, hasLength(1));

        monitor.pendingQueries.single.complete(const AudioSystemState());
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(1));

        // Multiple timer ticks while reactivateAudioSession is pending.
        for (var i = 0; i < 4; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        monitor.pendingReactivations.single.completer.complete(true);
        await tester.pump();

        expect(audio.calls.where((c) => c.contains('Bgm')), [
          'pauseBgm',
          'startOrResumeBgm',
        ]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'second interruptionBegan during in-flight recovery invalidates generation via interruptionEpoch',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor()
          ..holdReactivations = true;
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.holdQueries = true;

        monitor.emitBegan();
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(1));

        // Second interruptionBegan arrives while _isBgmInterrupted is already true.
        monitor.emitBegan();
        await tester.pump();

        monitor.pendingQueries.single.complete(const AudioSystemState());
        await tester.pump();
        expect(monitor.pendingReactivations, isEmpty);
        expect(audio.calls, ['pauseBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'out-of-order queryState responses and late interruptionBegan do not corrupt state',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.holdQueries = true;

        // resumed #1 starts query #1 (delayed).
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(1));

        // paused -> resumed #2 starts query #2 and completes first.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(2));

        monitor.pendingQueries[1].complete(
          const AudioSystemState(isOtherAudioPlaying: false),
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        // Late query #1 arrives claiming other audio is playing -> must be discarded.
        monitor.pendingQueries[0].complete(
          const AudioSystemState(isOtherAudioPlaying: true),
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        // Query #3 starts, interruptionBegan arrives before query #3 completes.
        audio.calls.clear();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingQueries, hasLength(3));

        monitor.emitBegan();
        await tester.pump();
        monitor.pendingQueries[2].complete(
          const AudioSystemState(isOtherAudioPlaying: false),
        );
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('audible voice blocks stale session deactivation', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final startedAt = DateTime(2026, 6, 10, 8);
      final now = startedAt.add(const Duration(seconds: 5));
      final audio = FakeTimerAudioService();
      final monitor = FakeAudioInterruptionMonitor()..holdReactivations = true;
      addTearDown(monitor.dispose);
      await pumpRunningDaily(
        tester,
        voice: FakeMotivationAudioService()..isPlaying = true,
        audio: audio,
        monitor: monitor,
        startedAt: startedAt,
        now: () => now,
        config: ActivityTimerConfig.defaults().copyWith(
          duration: const Duration(seconds: 30),
        ),
      );
      audio.calls.clear();

      monitor.emitBegan();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(monitor.pendingReactivations, hasLength(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      monitor.pendingReactivations[0].completer.complete(true);
      await tester.pump();
      expect(audio.calls, ['pauseBgm']);
      expect(monitor.deactivatedIds, isEmpty);
      expect(
        monitor.calls.where((c) => c.startsWith('deactivateAudioSession')),
        isEmpty,
      );
    });

    testWidgets(
      'stale reactivateAudioSession compensates safely when idle, skips on alarm or newer activation',
      (tester) async {
        final startedAt = DateTime(2026, 6, 10, 8);
        var now = startedAt.add(const Duration(seconds: 5));
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor()
          ..holdReactivations = true;
        addTearDown(monitor.dispose);
        await pumpRunningDaily(
          tester,
          audio: audio,
          monitor: monitor,
          startedAt: startedAt,
          now: () => now,
          config: ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(seconds: 30),
          ),
        );
        audio.calls.clear();

        // Case 1: paused invalidates id:1 while idle -> compensates id:1.
        monitor.emitBegan();
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(1));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        monitor.pendingReactivations[0].completer.complete(true);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);
        expect(monitor.deactivatedIds, [1]);

        // Case 2: id:2 in flight, then paused -> resumed starts id:3; late id:2 does NOT deactivate id:3.
        monitor.deactivatedIds.clear();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(2));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(monitor.pendingReactivations, hasLength(3));

        monitor.pendingReactivations[1].completer.complete(true);
        await tester.pump();
        expect(monitor.deactivatedIds, isEmpty);

        // Case 3: Timer expires (alarm starts) while id:3 is in flight -> skips compensation.
        now = startedAt.add(const Duration(seconds: 35));
        await tester.pump(const Duration(milliseconds: 250));
        expect(audio.calls, contains('startTimerEndAlarm'));

        monitor.pendingReactivations[2].completer.complete(true);
        await tester.pump();
        expect(monitor.deactivatedIds, isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'unified SessionAudioLease preserves inactive BGM, resumes from background, and blocks late disposed callbacks',
      (tester) async {
        sqfliteFfiInit();
        tester.binding.defaultBinaryMessenger.setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMessageHandler(
            'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
            null,
          );
        });
        late Directory directory;
        late LocalStateDatabase database;
        final startedAt = DateTime(2026, 6, 10, 8);
        var now = startedAt;
        final rootAudio = FakeTimerAudioService();
        late ActiveSessionCoordinator owner;
        late UnifiedSessionHandle handle;
        final config = ActivityTimerConfig.defaults().copyWith(
          duration: const Duration(minutes: 5),
        );
        await tester.runAsync(() async {
          directory = await Directory.systemTemp.createTemp('timey-bgm-lease-');
          database = await LocalStateDatabase.open(
            path: '${directory.path}/session.db',
            factory: databaseFactoryFfiNoIsolate,
          );
          owner = ActiveSessionCoordinator(
            database,
            now: () => now,
            audio: rootAudio,
          );
          handle = await owner.prepare(
            AppMode.daily,
            ActiveActivityTimerSession.encodeConfig(config),
          );
          final gen = handle.attach();
          await owner.begin(handle, gen);
          handle.detach(gen);
        });

        try {
          final monitor1 = FakeAudioInterruptionMonitor();
          addTearDown(monitor1.dispose);
          await pumpRunningDaily(
            tester,
            audio: rootAudio,
            monitor: monitor1,
            sessionHandle: handle,
            startedAt: startedAt,
            now: () => now,
            config: config,
          );
          await tester.pump();
          expect(rootAudio.calls, contains('startOrResumeBgm'));
          rootAudio.calls.clear();
          monitor1.holdQueries = true;

          // inactive keeps BGM playing even though root coordinator foreground becomes false.
          owner.setForeground(false);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          await tester.pump();
          expect(rootAudio.calls, isEmpty);

          // hidden pauses BGM.
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          await tester.pump();
          expect(rootAudio.calls, ['pauseBgm']);

          // resumed triggers queryState #1, then screen is disposed before query completes.
          owner.setForeground(true);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          expect(monitor1.pendingQueries, hasLength(1));

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          rootAudio.calls.clear();

          // Late query response and interruption event on disposed screen cannot affect root audio.
          monitor1.pendingQueries.single.complete(const AudioSystemState());
          monitor1.emitBegan();
          monitor1.emitEnded(shouldResume: true);
          await tester.pump();
          expect(rootAudio.calls, isEmpty);
        } finally {
          var closed = false;
          unawaited(
            owner.close().then((_) {
              closed = true;
            }),
          );
          for (var i = 0; i < 40 && !closed; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump(const Duration(milliseconds: 20));
          }
          expect(closed, isTrue);
          await tester.runAsync(() async {
            await database.close();
            await directory.delete(recursive: true);
          });
        }
      },
    );

    testWidgets(
      'background resume during an active call without interruptionBegan suppresses BGM',
      (tester) async {
        final audio = FakeTimerAudioService();
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.calls.clear();
        monitor.state = const AudioSystemState(isCallActive: true);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(monitor.calls, ['queryState']);
        expect(audio.calls, ['pauseBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'rapid paused-to-resumed waits for queued pauseBgm before calling queryState',
      (tester) async {
        final pauseGate = Completer<void>();
        final audio = _DelayedPauseTimerAudioService(pauseGate);
        final monitor = FakeAudioInterruptionMonitor();
        addTearDown(monitor.dispose);
        await pumpRunningDaily(tester, audio: audio, monitor: monitor);
        audio.calls.clear();
        monitor.calls.clear();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(audio.calls, ['pauseBgm']);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        // queryState must not run while pauseBgm is still completing.
        expect(monitor.calls, isEmpty);

        pauseGate.complete();
        await tester.pump();
        expect(monitor.calls, ['queryState']);
        expect(audio.calls, ['pauseBgm', 'startOrResumeBgm']);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}

class _DelayedPauseTimerAudioService extends FakeTimerAudioService {
  _DelayedPauseTimerAudioService(this.pauseGate);

  final Completer<void> pauseGate;

  @override
  Future<void> pauseBgm() async {
    calls.add('pauseBgm');
    await pauseGate.future;
  }
}
