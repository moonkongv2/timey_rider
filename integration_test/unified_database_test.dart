import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';

import '../test/support/unified_storage_fixtures.dart';
import '../test/support/page_limited_database_factory.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native SQLite completion rollback, repeated callbacks, isolation and reopen',
    (tester) async {
      final directory = await getApplicationSupportDirectory();
      final path =
          '${directory.path}/p2_native_${DateTime.now().microsecondsSinceEpoch}.db';
      var db = await LocalStateDatabase.open(path: path);
      try {
        final result = dailyResult('native');
        await prepareDaily(db, result);
        final untouchedMeal = await db.mealtime.load();
        // A real SQLite write error after progress has been updated in the txn.
        final raw = await openDatabase(path, singleInstance: false);
        await raw.execute(
          "CREATE TRIGGER p2_inject_failure BEFORE INSERT ON session_outcomes BEGIN SELECT RAISE(ABORT, 'P2 native injected write failure'); END",
        );
        await expectLater(
          SqliteDailyServices(
            db,
          ).progress.recordActivityResult(result, vehicleId: 'motorcycle'),
          throwsA(isA<DatabaseException>()),
        );
        expect(
          (await SqliteDailyServices(db).progress.loadSnapshot()).history,
          isEmpty,
        );
        expect((await db.loadSession()).active!.key.sessionId, 'native');
        expect(await db.daily.outcome('native'), isNull);
        await raw.execute('DROP TRIGGER p2_inject_failure');
        await raw.close();
        await Future.wait(
          List.generate(
            100,
            (_) => SqliteDailyServices(
              db,
            ).progress.recordActivityResult(result, vehicleId: 'motorcycle'),
          ),
        );
        expect(
          (await SqliteDailyServices(
            db,
          ).progress.loadSnapshot()).inventory.single.count,
          1,
        );
        expect((await db.mealtime.load()).payload, untouchedMeal.payload);
        expect((await db.mealtime.load()).revision, untouchedMeal.revision);
        final daily = await db.daily.load();
        await prepareMeal(db, 'native');
        final revision = (await db.loadSession()).revision;
        await db.mealtime.commitCompletion(
          sessionId: 'native',
          expectedSessionRevision: revision,
          calculate: mealCompletionFixture,
        );
        expect((await db.daily.load()).payload, daily.payload);
        expect((await db.daily.load()).revision, daily.revision);
        await db.close();
        db = await LocalStateDatabase.open(path: path);
        expect(
          (await SqliteDailyServices(
            db,
          ).progress.loadSnapshot()).inventory.single.count,
          1,
        );
        expect((await db.daily.unacknowledgedOutcomes()).length, 1);
        await db.daily.deleteHistory('native', deleteLinkedRewards: true);
        await expectLater(
          SqliteDailyServices(
            db,
          ).progress.recordActivityResult(result, vehicleId: 'motorcycle'),
          throwsA(isA<StorageConflict>()),
        );
        expect(
          (await SqliteDailyServices(db).progress.loadSnapshot()).inventory,
          isEmpty,
        );
        expect(
          (await db.mealtime.outcome('native'))!.status,
          OutcomeStatus.completed,
        );
        final diagnostics = await db.diagnostics();
        expect(diagnostics['journalMode'], 'delete');
        expect(diagnostics['synchronous'], 2);
        expect(diagnostics['integrityCheck'], 'ok');
        // ignore: avoid_print
        print(
          'P2 native VERIFIED ${Platform.operatingSystem}: $diagnostics; native write rollback, completion100, mode isolation, reopen, linked delete',
        );
      } finally {
        await db.close();
        await deleteDatabase(path); // This test's unique file only.
      }
    },
  );
  testWidgets('native real SQLITE_FULL rolls back all completion state', (
    tester,
  ) async {
    final directory = await getApplicationSupportDirectory();
    final path =
        '${directory.path}/p2_full_${DateTime.now().microsecondsSinceEpoch}.db';
    var db = await LocalStateDatabase.open(path: path);
    try {
      await prepareMeal(db, 'quota');
      final before = await db.mealtime.load();
      await db.close();
      db = await LocalStateDatabase.open(
        path: path,
        factory: PageLimitedDatabaseFactory(databaseFactory),
      );
      await expectLater(
        db.mealtime.commitCompletion(
          sessionId: 'quota',
          expectedSessionRevision: (await db.loadSession()).revision,
          calculate: (progress, session) {
            final change = mealCompletionFixture(progress, session);
            return CompletionChange(
              progress: change.progress,
              result: {
                ...change.result,
                'quotaProbe': List.filled(1024 * 1024, 'x').join(),
              },
            );
          },
        ),
        throwsA(
          isA<DatabaseException>().having(
            (e) => e.toString().toLowerCase(),
            'SQLite full',
            contains('full'),
          ),
        ),
      );
      expect(
        (await db.mealtime.load().timeout(const Duration(seconds: 10))).payload,
        before.payload,
      );
      expect(await db.mealtime.outcome('quota'), isNull);
      expect((await db.loadSession()).active!.key.sessionId, 'quota');
      await db.close();
      db = await LocalStateDatabase.open(path: path);
      await db.mealtime.commitCompletion(
        sessionId: 'quota',
        expectedSessionRevision: (await db.loadSession()).revision,
        calculate: mealCompletionFixture,
      );
      expect(
        (await db.mealtime.outcome('quota'))!.status,
        OutcomeStatus.completed,
      );
      // ignore: avoid_print
      print(
        'P2 native VERIFIED ${Platform.operatingSystem}: SQLITE_FULL rollback and reopen/retry',
      );
    } finally {
      await db.close();
      await deleteDatabase(path);
    }
  });
}
