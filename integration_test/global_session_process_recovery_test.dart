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
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/coordinated_services.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';

/// Native-only process boundary probe. WRITE waits for a host terminate/force-stop;
/// READ runs in a new process. Separate, clearly named test databases only.
/// No production database, preferences, importer or migration journal is used.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('P5_PROCESS_PROBE_PHASE');
  const runId = String.fromEnvironment('P5_PROCESS_PROBE_ID');
  test('native process recovery $phase', () async {
    expect(phase, anyOf('write', 'read'));
    expect(runId, isNotEmpty);
    final support = await getApplicationSupportDirectory();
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
