import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import '../test/support/shared_app_test_fakes.dart';

/// Native-only process boundary probe. WRITE waits for a host terminate/force-stop;
/// READ runs in a new process. Separate, clearly named test databases only.
/// No production database, preferences, importer or migration journal is used.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('P5_PROCESS_PROBE_PHASE');
  const runId = String.fromEnvironment('P5_PROCESS_PROBE_ID');
  const audioProbe = bool.fromEnvironment('ACTIVE_TIMER_AUDIO_PROCESS_PROBE');
  test('native process recovery $phase', () async {
    expect(phase, anyOf('write', 'read'));
    expect(runId, isNotEmpty);
    final support = await getApplicationSupportDirectory();
    if (audioProbe) {
      await _probeAudioSettings(support, phase, runId);
      return;
    }
    final directory = Directory('${support.path}/p5_process_probe_$runId');
    final manifest = File('${directory.path}/fixture.json');
    final started = DateTime.utc(2026, 11, 15, 8);
    var clock = started;
    final daily = ActivityTimerConfig.defaults().copyWith(
      duration: const Duration(minutes: 3),
      soundEnabled: false,
    );
    final meal = MealTimerConfig.defaults().copyWith(
      duration: const Duration(minutes: 5),
      soundEnabled: false,
    );
    final cases = [
      'running_daily',
      'paused_meal',
      'choice_daily',
      'confirmed_meal',
      'committed_daily',
    ];
    final identities = <String, String>{};
    if (phase == 'write') {
      expect(
        await directory.exists(),
        isFalse,
        reason: 'Use a fresh explicit run ID; never overwrite a fixture.',
      );
      await directory.create();
      for (final name in cases) {
        clock = started;
        final db = await LocalStateDatabase.open(
          path: '${directory.path}/$name.db',
        );
        final owner = ActiveSessionCoordinator(
          db,
          now: () => clock,
          audio: const NoopTimerAudioService(),
        );
        await owner.initialize();
        final isMeal = name.endsWith('meal');
        final h = await owner.prepare(
          isMeal ? AppMode.mealtime : AppMode.daily,
          isMeal
              ? ActiveMealTimerSession.encodeConfig(meal)
              : ActiveActivityTimerSession.encodeConfig(daily),
        );
        identities[name] = h.key.sessionId;
        final gen = h.attach();
        await owner.begin(h, gen);
        clock = clock.add(const Duration(minutes: 1));
        owner.refreshFromClock();
        if (name == 'paused_meal') {
          h.meal!.pause();
          await CoordinatedMealStore(owner, handle: h, generation: gen).save(
            h.mealSnapshot().copyWith(
              state: ActiveMealTimerSessionState.paused,
              pausedAt: clock,
            ),
          );
        } else if (name == 'confirmed_meal') {
          final session = h.mealSnapshot();
          final result = h.meal!.complete().copyWith(
            sessionId: h.key.sessionId,
          );
          await CoordinatedMealStore(
            owner,
            handle: h,
            generation: gen,
          ).save(session.copyWith(pendingCompletion: result));
        } else if (name == 'choice_daily' || name == 'committed_daily') {
          final result = h.daily!.complete().copyWith(
            sessionId: h.key.sessionId,
            receiveSticker: name == 'committed_daily' ? false : null,
          );
          await CoordinatedDailyStore(owner).savePendingResult(
            PendingActivityResult(session: h.dailySnapshot(), result: result),
          );
          if (name == 'committed_daily') {
            await CoordinatedDailyProgress(
              owner,
            ).recordActivityResult(result, vehicleId: daily.vehicleId);
          }
        }
        await owner.pendingCommands;
        owner
            .dispose(); // Stop clock only. Deliberately leave SQLite connections open.
      }
      await manifest.writeAsString(jsonEncode(identities), flush: true);
      // Host terminates this live app, without close()/SQLite shutdown.
      // ignore: avoid_print
      print('P5_PROCESS_PROBE_READY $runId ${manifest.path}');
      await Completer<void>().future;
    } else {
      identities.addAll(
        Map<String, String>.from(
          jsonDecode(await manifest.readAsString()) as Map,
        ),
      );
      clock = started.add(const Duration(hours: 48));
      for (final name in cases) {
        final db = await LocalStateDatabase.open(
          path: '${directory.path}/$name.db',
        );
        final owner = ActiveSessionCoordinator(
          db,
          now: () => clock,
          audio: const NoopTimerAudioService(),
        );
        await owner.initialize();
        await pumpEventQueue();
        await owner.pendingCommands;
        if (name == 'running_daily') {
          expect(owner.active!.key.sessionId, identities[name]);
          expect(owner.active!.phase, SessionPhase.arrived);
        } else if (name == 'paused_meal') {
          expect(owner.active!.key.sessionId, identities[name]);
          expect(owner.active!.phase, SessionPhase.paused);
          expect(owner.handle!.meal!.elapsed, const Duration(minutes: 1));
        } else if (name == 'choice_daily') {
          expect(owner.active!.key.sessionId, identities[name]);
          expect(owner.active!.phase, SessionPhase.awaitingStickerChoice);
        } else {
          expect(owner.active, isNull);
          expect(owner.outcomes.single.key.sessionId, identities[name]);
          await owner.retryRecovery();
          await owner.retryRecovery();
          expect(owner.outcomes, hasLength(1));
        }
        final d = await CoordinatedDailyProgress(owner).loadSnapshot();
        final m = await CoordinatedMealProgress(owner).loadSnapshot();
        expect(d.history.length, name == 'committed_daily' ? 1 : 0);
        expect(d.inventory, isEmpty);
        expect(m.history.length, name == 'confirmed_meal' ? 1 : 0);
        expect(m.inventory.length, name == 'confirmed_meal' ? 1 : 0);
        await owner.close();
        await db.close();
      }
      // ignore: avoid_print
      print('P5_PROCESS_PROBE_VERIFIED $runId ${jsonEncode(identities)}');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

enum _AudioBoundary {
  runningBeforeReload,
  pausedBeforeReload,
  alarmStarting,
  alarmStopping,
  alarmMuted,
}

Future<void> _probeAudioSettings(
  Directory support,
  String phase,
  String runId,
) async {
  final directory = Directory('${support.path}/timey_audio_process_$runId');
  final manifest = File('${directory.path}/fixture.json');
  final start = DateTime.utc(2026, 11, 15, 8);
  const duration = Duration(minutes: 5);
  final expected = <String, Object?>{};
  if (phase == 'write') {
    expect(await directory.exists(), isFalse, reason: 'Use a fresh run ID');
    await directory.create();
  } else {
    expected.addAll(
      Map<String, Object?>.from(
        jsonDecode(await manifest.readAsString()) as Map,
      ),
    );
  }

  for (final mode in AppMode.values) {
    for (final boundary in _AudioBoundary.values) {
      final name = '${mode.name}_${boundary.name}';
      final db = await LocalStateDatabase.open(
        path: '${directory.path}/$name.db',
      );
      final beforeReload =
          boundary == _AudioBoundary.runningBeforeReload ||
          boundary == _AudioBoundary.pausedBeforeReload;
      final paused = boundary == _AudioBoundary.pausedBeforeReload;
      final clockAtWrite = start.add(const Duration(minutes: 1));
      var now = phase == 'write'
          ? start
          : beforeReload
          ? clockAtWrite
          : start.add(duration);
      final audio = _ProcessAlarmAudio();
      final client = SharedTestPurchaseClient();
      late _AudioProbeCoordinator owner;
      final app = SharedAppController(
        openDatabase: () async => db,
        documentsDirectory: () async => directory,
        purchaseClientFactory: () => client,
        createSessionCoordinator: (db, avatars) =>
            owner = _AudioProbeCoordinator(
              db,
              avatars: avatars,
              now: () => now,
              audio: audio,
            ),
      );
      await app.initialize();
      if (phase == 'write') {
        final defaults = app.modeConfig(mode);
        await app.saveModeConfig(mode, {
          ...defaults,
          for (final key in modeAudioSettingKeys) key: false,
        }, baseline: defaults);
        final config = mode == AppMode.daily
            ? ActiveActivityTimerSession.encodeConfig(
                ActivityTimerConfig.defaults().copyWith(
                  duration: duration,
                  soundEnabled: false,
                  bgmEnabled: false,
                  endAlarmEnabled: false,
                ),
              )
            : ActiveMealTimerSession.encodeConfig(
                MealTimerConfig.defaults().copyWith(
                  duration: duration,
                  soundEnabled: false,
                  bgmEnabled: false,
                  endAlarmEnabled: false,
                ),
              );
        final handle = await owner.prepare(mode, config);
        final generation = handle.attach();
        await owner.begin(handle, generation);
        now = clockAtWrite;
        owner.refreshFromClock();
        if (paused) {
          if (mode == AppMode.daily) {
            handle.daily!.pause();
            await CoordinatedDailyStore(owner).save(
              handle.dailySnapshot().copyWith(
                state: ActiveActivityTimerSessionState.paused,
                pausedAt: now,
              ),
            );
          } else {
            handle.meal!.pause();
            await CoordinatedMealStore(owner).save(
              handle.mealSnapshot().copyWith(
                state: ActiveMealTimerSessionState.paused,
                pausedAt: now,
              ),
            );
          }
        }
        if (boundary == _AudioBoundary.alarmMuted) {
          await handle.setRideMuted(generation, true);
        }
        handle.detach(generation);
        final key = handle.key;
        if (beforeReload) {
          owner.holdSettingsReload = true;
          unawaited(
            app.saveModeAudioSetting(mode, 'bgmEnabled', true, sessionKey: key),
          );
          await owner.settingsCommitted.future.timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw StateError('$name did not commit settings'),
          );
          expect(owner.active!.effectiveConfig['bgmEnabled'], isFalse);
        } else {
          await app.saveModeAudioSetting(
            mode,
            'endAlarmEnabled',
            true,
            sessionKey: key,
          );
          audio.holdStart = boundary == _AudioBoundary.alarmStarting;
          now = start.add(duration);
          owner.refreshFromClock();
          if (boundary == _AudioBoundary.alarmMuted) {
            await owner.pendingCommands;
            expect(owner.active!.phase, SessionPhase.arrived);
            expect(audio.starts, 0);
          } else {
            await audio.started.future.timeout(
              const Duration(seconds: 10),
              onTimeout: () =>
                  throw StateError('$name did not start the alarm'),
            );
          }
          if (boundary == _AudioBoundary.alarmStopping) {
            audio.holdStop = true;
            await owner.acknowledgeAlarm(expectedKey: key);
            await audio.stopping.future.timeout(
              const Duration(seconds: 10),
              onTimeout: () => throw StateError('$name did not stop the alarm'),
            );
          }
        }
        final stored = (await db.loadSession()).active!;
        expected[name] = stored.toJson();
        expect(stored.key, key);
        expect(
          stored.effectiveConfig[beforeReload
              ? 'bgmEnabled'
              : 'endAlarmEnabled'],
          isTrue,
        );
        // Leave the DB, queued command and platform-operation substitute live.
      } else {
        final stored = (await db.loadSession()).active!;
        expect(stored.toJson(), expected[name]);
        expect(owner.active!.toJson(), expected[name]);
        expect(
          app.modeConfig(mode)[beforeReload ? 'bgmEnabled' : 'endAlarmEnabled'],
          isTrue,
        );
        if (beforeReload) {
          expect(
            owner.active!.phase,
            paused ? SessionPhase.paused : SessionPhase.running,
          );
          expect(
            owner.handle!.daily?.elapsed ?? owner.handle!.meal!.elapsed,
            const Duration(minutes: 1),
          );
          expect(audio.bgmStarts, 0);
        }
        await pumpEventQueue();
        expect(audio.starts, boundary == _AudioBoundary.alarmStarting ? 1 : 0);
        expect(
          stored.alarmAcknowledged,
          boundary == _AudioBoundary.alarmStopping,
        );
        expect(owner.outcomes, isEmpty);
        await app.close();
        await client.close();
        await db.close();
      }
    }
  }
  if (phase == 'write') {
    await manifest.writeAsString(jsonEncode(expected), flush: true);
    // ignore: avoid_print
    print('TIMEY_AUDIO_PROCESS_READY $runId ${manifest.path}');
    await Completer<void>().future;
  } else {
    // ignore: avoid_print
    print('TIMEY_AUDIO_PROCESS_VERIFIED $runId');
  }
}

class _AudioProbeCoordinator extends ActiveSessionCoordinator {
  _AudioProbeCoordinator(
    super.database, {
    super.avatars,
    super.now,
    super.audio,
  });

  bool holdSettingsReload = false;
  final settingsCommitted = Completer<void>();

  @override
  Future<T> command<T>(
    Future<T> Function() operation, {
    bool refreshClock = false,
  }) => super.command(() async {
    final result = await operation();
    if (refreshClock && holdSettingsReload) {
      settingsCommitted.complete();
      await Completer<void>().future;
    }
    return result;
  }, refreshClock: refreshClock);
}

class _ProcessAlarmAudio extends NoopTimerAudioService {
  bool holdStart = false, holdStop = false;
  int starts = 0, bgmStarts = 0;
  final started = Completer<void>();
  final stopping = Completer<void>();

  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) async =>
      bgmStarts++;

  @override
  Future<void> startTimerEndAlarm() async {
    starts++;
    if (!started.isCompleted) started.complete();
    if (holdStart) await Completer<void>().future;
  }

  @override
  Future<void> stopTimerEndAlarm() async {
    if (!holdStop) return;
    stopping.complete();
    await Completer<void>().future;
  }
}
