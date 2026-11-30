import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import '../support/global_session_scenarios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  globalSessionScenarios(databaseFactoryFfi);

  test(
    'CD-06 failed recovery reload preserves the error and detects arrival',
    () async {
      final directory = await Directory.systemTemp.createTemp('timey-reload-');
      final factory = _FaultingFactory();
      final database = await LocalStateDatabase.open(
        path: '${directory.path}/session.db',
        factory: factory,
      );
      var now = DateTime.utc(2026, 11, 15);
      final owner = ActiveSessionCoordinator(
        database,
        now: () => now,
        audio: const NoopTimerAudioService(),
      );
      addTearDown(() async {
        await owner.close();
        await database.close();
        await directory.delete(recursive: true);
      });
      final handle = await owner.prepare(
        AppMode.daily,
        ActiveActivityTimerSession.encodeConfig(
          ActivityTimerConfig.defaults().copyWith(
            duration: const Duration(minutes: 3),
          ),
        ),
      );
      final generation = handle.attach();
      await owner.begin(handle, generation);
      handle.detach(generation);

      final firstError = StateError('original command failed');
      factory.nextFailure = StateError('recovery read failed');
      final reported = await owner
          .command<void>(() async {
            throw firstError;
          })
          .then<Object?>((_) => null, onError: (Object error) => error);
      expect(factory.nextFailure, isNull);
      expect(owner.needsUnscopedRecovery, isTrue);

      now = now.add(const Duration(minutes: 4));
      owner.refreshFromClock();
      await owner.pendingCommands;
      expect(reported, same(firstError));
      expect(owner.needsUnscopedRecovery, isFalse);
      expect(
        (await database.loadSession()).active?.phase,
        SessionPhase.arrived,
      );
    },
  );
}

class _FaultingFactory implements DatabaseFactory {
  Object? nextFailure;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async => _FaultingDatabase(
    await databaseFactoryFfi.openDatabase(path, options: options),
    this,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Only openDatabase is used');
}

class _FaultingDatabase implements Database {
  _FaultingDatabase(this.delegate, this.factory);

  final Database delegate;
  final _FaultingFactory factory;

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    final failure = factory.nextFailure;
    factory.nextFailure = null;
    if (failure != null) throw failure;
    return delegate.transaction(action, exclusive: exclusive);
  }

  @override
  Future<void> close() => delegate.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Only transaction and close are used');
}
