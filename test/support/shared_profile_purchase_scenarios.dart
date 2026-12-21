import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/catalogs/vehicle_unlock_catalog.dart';
import 'package:timey_rider/features/mealtime/models/active_meal_timer_session.dart';
import 'package:timey_rider/features/mealtime/models/meal_session_result.dart';
import 'package:timey_rider/features/mealtime/services/local_meal_progress_service.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/pending_activity_result.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
import 'package:timey_rider/shared/storage/sqlite_daily_services.dart';
import 'package:timey_rider/shared/storage/storage_models.dart';
import 'shared_app_test_fakes.dart';
import 'unified_storage_fixtures.dart';

/// Runs unchanged over real FFI and native SQLite. IAP input is explicitly simulated.
void sharedProfilePurchaseScenarios(DatabaseFactory factory) {
  late Directory directory, documents;
  late LocalStateDatabase db;
  late SharedAppController owner;
  late SharedTestPurchaseClient client;
  final clients = <SharedTestPurchaseClient>[];
  final owners = <SharedAppController>[];
  Future<void> settle() async {
    await pumpEventQueue();
    await owner.purchases.pendingUpdates;
  }

  Future<void> bind() async {
    db = await LocalStateDatabase.open(
      path: '${directory.path}/shared.db',
      factory: factory,
    );
    client = SharedTestPurchaseClient();
    clients.add(client);
    owner = SharedAppController(
      openDatabase: () async => db,
      documentsDirectory: () async => documents,
      purchaseClientFactory: () => client,
      restoreEventTimeout: const Duration(milliseconds: 50),
    );
    owners.add(owner);
    await owner.initialize();
    await settle();
  }

  Future<String> photo() async {
    final picked = File('${directory.path}/picked.png');
    await picked.writeAsBytes(
      image.encodePng(image.Image(width: 3, height: 3)),
      flush: true,
    );
    return owner.avatars.savePickedAvatarImage(XFile(picked.path));
  }

  Future<void> usePhoto(String path) => owner.saveProfile({
    ...owner.presentationProfile,
    'avatarMode': 'custom',
    'customAvatarImagePath': path,
    'customAvatarVehicleId': 'motorcycle',
    'customAvatarsByVehicle': {
      'motorcycle': {
        'imagePath': path,
        'scale': 1.2,
        'offsetX': 0.1,
        'offsetY': -0.2,
        'rotationDegrees': 5.0,
      },
    },
  }, baseline: owner.presentationProfile);
  Future<void> defaultPhoto() => owner.saveProfile({
    ...owner.presentationProfile,
    'avatarMode': 'defaultImage',
    'customAvatarImagePath': null,
    'customAvatarVehicleId': null,
    'customAvatarsByVehicle': <String, Object?>{},
  }, baseline: owner.presentationProfile);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('timey-p4-');
    documents = Directory('${directory.path}/Documents');
    await documents.create();
    await bind();
  });
  tearDown(() async {
    db.onTransactionStage = null;
    for (final value in owners) {
      await value.close();
    }
    owners.clear();
    for (final value in clients) {
      await value.close();
    }
    clients.clear();
    await db.close();
    await directory.delete(recursive: true);
  });
  test(
    'one initialization and one store stream for both mode projections',
    () async {
      await Future.wait(List.generate(20, (_) => owner.initialize()));
      expect(client.streamReads, 1);
      expect(owner.purchases.state.ownership, VehiclePackOwnership.notOwned);
      final baseline = owner.modeConfig(AppMode.daily);
      await owner.saveProfile({
        ...baseline,
        'childName': '하루',
        'vehicleId': 'supercar',
      }, baseline: baseline);
      expect(owner.modeConfig(AppMode.daily)['childName'], '하루');
      expect(owner.modeConfig(AppMode.mealtime)['childName'], '하루');
      expect(owner.modeConfig(AppMode.daily)['vehicleId'], 'supercar');
      expect(owner.modeConfig(AppMode.mealtime)['vehicleId'], 'supercar');
    },
  );
  test(
    'Meal onboarding cache changes only after saving and survives reopening',
    () async {
      expect(owner.hasSeenMealtimeOnboarding, isFalse);
      await db.close();
      await expectLater(owner.finishMealtimeOnboarding(), throwsA(anything));
      expect(owner.hasSeenMealtimeOnboarding, isFalse);
      await owner.close();
      await bind();
      expect(owner.hasSeenMealtimeOnboarding, isFalse);
      await owner.finishMealtimeOnboarding();
      expect(owner.hasSeenMealtimeOnboarding, isTrue);
      expect(owner.hasSeenOnboarding, isFalse);
      await owner.close();
      await db.close();
      await bind();
      expect(owner.hasSeenMealtimeOnboarding, isTrue);
      expect(owner.hasSeenOnboarding, isFalse);
    },
  );
  test(
    'stale mode drafts merge field changes without losing another name or vehicle edit',
    () async {
      final old = owner.presentationProfile;
      await Future.wait([
        owner.saveProfile({...old, 'childName': '하루'}, baseline: old),
        owner.saveProfile({...old, 'vehicleId': 'supercar'}, baseline: old),
      ]);
      expect(owner.profile['childName'], '하루');
      expect(owner.profile['vehicleId'], 'supercar');
      final daily = await db.daily.load();
      await owner.saveModeConfig(AppMode.mealtime, {
        ...owner.modeConfig(AppMode.mealtime),
        'durationMs': const Duration(minutes: 35).inMilliseconds,
      }, baseline: owner.modeConfig(AppMode.mealtime));
      expect((await db.daily.load()).payload, daily.payload);
      expect(
        owner.modeConfig(AppMode.mealtime)['durationMs'],
        const Duration(minutes: 35).inMilliseconds,
      );
      expect(
        owner.modeConfig(AppMode.daily)['durationMs'],
        (daily.payload['settings'] as Map)['durationMs'],
      );
    },
  );
  test(
    'mode settings plus profile rollback together at shared write; retry persists once',
    () async {
      final baseline = owner.modeConfig(AppMode.mealtime);
      final before = (await db.mealtime.load()).payload;
      db.onTransactionStage = (stage) {
        if (stage == 'configShared') {
          throw StateError('injected shared config failure');
        }
      };
      final next = {
        ...baseline,
        'childName': '새 이름',
        'durationMs': const Duration(minutes: 35).inMilliseconds,
      };
      await expectLater(
        owner.saveModeConfig(AppMode.mealtime, next, baseline: baseline),
        throwsStateError,
      );
      expect((await db.mealtime.load()).payload, before);
      expect(owner.profile['childName'], baseline['childName']);
      db.onTransactionStage = null;
      await owner.saveModeConfig(AppMode.mealtime, next, baseline: baseline);
      expect(owner.profile['childName'], '새 이름');
    },
  );
  test(
    'flushed avatar uses relative metadata and resolves after database reopen and sandbox-root move',
    () async {
      final path = await photo();
      expect(await File(path).exists(), isTrue);
      await usePhoto(path);
      final stored = (await db.shared.load()).payload['profile'] as Map;
      expect(
        stored['customAvatarImagePath'],
        startsWith('unified_avatar_images/'),
      );
      expect(jsonEncode(stored), isNot(contains(documents.path)));
      await owner.close();
      await db.close();
      documents = await documents.rename('${directory.path}/MovedDocuments');
      await bind();
      final resolved =
          owner.presentationProfile['customAvatarImagePath'] as String;
      expect(resolved, startsWith(documents.path));
      expect(await File(resolved).exists(), isTrue);
      expect(owner.missingAvatar, isFalse);
      expect(
        owner.modeConfig(AppMode.daily)['customAvatarImagePath'],
        resolved,
      );
      expect(
        owner.modeConfig(AppMode.mealtime)['customAvatarImagePath'],
        resolved,
      );
    },
  );
  test(
    'missing or outside avatar cannot be committed; DB failure retains prior profile and new file for retry',
    () async {
      final old = owner.profile;
      await expectLater(
        usePhoto('${documents.path}/unified_avatar_images/missing.png'),
        throwsA(isA<UnifiedDataException>()),
      );
      await expectLater(
        usePhoto('${directory.path}/outside.png'),
        throwsA(isA<UnifiedDataException>()),
      );
      expect(owner.profile, old);
      final path = await photo();
      db.onTransactionStage = (stage) {
        if (stage == 'shared') throw StateError('injected profile failure');
      };
      await expectLater(usePhoto(path), throwsStateError);
      expect(owner.profile, old);
      expect((await db.shared.load()).payload['profile'], old);
      expect(await File(path).exists(), isTrue);
      db.onTransactionStage = null;
      await usePhoto(path);
      expect(owner.presentationProfile['customAvatarImagePath'], path);
    },
  );
  for (final mode in AppMode.values) {
    test(
      '${mode.name} active and recoverable outcome retain avatar when shared profile changes',
      () async {
        final path = await photo();
        await usePhoto(path);
        final original = owner.presentationProfile;
        if (mode == AppMode.daily) {
          final services = SqliteDailyServices(db, avatarImages: owner.avatars);
          final config = ActiveActivityTimerSession.decodeConfig({
            ...owner.modeConfig(mode),
            'activityId': 'brushing',
            'durationMs': const Duration(minutes: 3).inMilliseconds,
          });
          final session = ActiveActivityTimerSession(
            sessionId: 'photo-daily',
            startedAt: unifiedTestStart,
            config: config,
            state: ActiveActivityTimerSessionState.running,
          );
          await services.activeSessions.save(session);
          expect(
            (await db.loadSession()).active!.config['customAvatarImagePath'],
            startsWith('unified_avatar_images/'),
          );
          await defaultPhoto();
          await owner.avatars.deleteAvatarImage(path);
          expect(
            (await services.activeSessions.load())!
                .config
                .customAvatarImagePath,
            path,
          );
          final result = dailyResult('photo-daily');
          await services.activeSessions.savePendingResult(
            PendingActivityResult(session: session, result: result),
          );
          final pending = (await services.activeSessions.loadPendingResult())!;
          expect(pending.session.config.customAvatarImagePath, path);
          await services.progress.recordActivityResult(
            pending.result,
            vehicleId: config.vehicleId,
          );
        } else {
          final progress = LocalMealProgressService(db, owner.avatars);
          final config = ActiveMealTimerSession.decodeConfig(
            owner.modeConfig(mode),
          );
          final result = MealSessionResult(
            sessionId: 'photo-mealtime',
            startedAt: unifiedTestStart,
            endedAt: unifiedTestStart.add(const Duration(minutes: 2)),
            targetDuration: config.duration,
            actualDuration: const Duration(minutes: 2),
            completedBeforeArrival: true,
          );
          final session = ActiveMealTimerSession(
            sessionId: 'photo-mealtime',
            startedAt: unifiedTestStart,
            config: config,
            state: ActiveMealTimerSessionState.running,
          );
          await progress.activeSessions.save(session);
          await defaultPhoto();
          await owner.avatars.deleteAvatarImage(path);
          expect(
            (await progress.activeSessions.load())!
                .config
                .customAvatarImagePath,
            path,
          );
          await progress.activeSessions.save(
            session.copyWith(pendingCompletion: result),
          );
          await progress.recordMealResult(result, vehicleId: config.vehicleId);
        }
        final outcome =
            (await (mode == AppMode.daily ? db.daily : db.mealtime)
                    .unacknowledgedOutcomes())
                .single;
        expect(
          outcome.config!['customAvatarImagePath'],
          startsWith('unified_avatar_images/'),
        );
        await owner.avatars.deleteAvatarImage(path);
        expect(await File(path).exists(), isTrue);
        await owner.close();
        await db.close();
        await bind();
        expect(owner.profile['avatarMode'], 'defaultImage');
        expect(await File(path).exists(), isTrue);
        expect(original['customAvatarImagePath'], path);
      },
    );
  }
  test(
    'profile and purchase writes preserve each other and both reward wallets',
    () async {
      final daily = (await db.daily.load()).payload;
      final meal = (await db.mealtime.load()).payload;
      final baseline = owner.presentationProfile;
      final saving = owner.saveProfile({
        ...baseline,
        'childName': '하루',
      }, baseline: baseline);
      client.emit(sharedTestPurchase());
      await saving;
      await settle();
      expect(owner.profile['childName'], '하루');
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      expect(
        (await db.shared.load()).payload['entitlement'],
        containsPair('vehiclePackUnlocked', true),
      );
      expect((await db.daily.load()).payload, daily);
      expect((await db.mealtime.load()).payload, meal);
    },
  );
  test(
    'cache failure never unlocks or acknowledges; recovery delivers after retry',
    () async {
      db.onTransactionStage = (stage) {
        if (stage == 'shared') throw StateError('injected cache failure');
      };
      client.emit(sharedTestPurchase());
      await settle();
      expect(owner.purchases.state.vehiclePackUnlocked, isFalse);
      expect(client.completions, 0);
      expect(owner.purchases.state.error!.code, 'purchase_cache_failed');
      expect(
        await owner.purchases.buyVehiclePack(product: sharedTestProduct()),
        isFalse,
      );
      db.onTransactionStage = null;
      await owner.purchases.recoverPurchases();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      expect(client.completions, 1);
      await owner.close();
      await db.close();
      await bind();
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
    },
  );
  test(
    'ack failure keeps durable ownership; duplicate callback retries ack without re-delivery',
    () async {
      client.ackFailures = 1;
      client.emit(sharedTestPurchase());
      await settle();
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
      expect(
        owner.purchases.state.completionError!.code,
        'purchase_ack_failed',
      );
      final revision = (await db.shared.load()).revision;
      client.emit(sharedTestPurchase());
      await settle();
      expect(client.completions, 2);
      expect((await db.shared.load()).revision, revision);
      expect(owner.purchases.state.error, isNull);
      expect(owner.purchases.state.completionError, isNull);
    },
  );
  test(
    'delivery before native ack is requested does not suppress a later required ack',
    () async {
      client.emit(sharedTestPurchase(needsAck: false));
      await settle();
      expect(client.completions, 0);
      client.emit(sharedTestPurchase());
      await settle();
      expect(client.completions, 1);
    },
  );
  test(
    'CD-08 offline reopen preserves ownership and accepts late store acknowledgement',
    () async {
      client.ackFailures = 1;
      client.emit(sharedTestPurchase());
      await settle();
      expect(
        owner.purchases.state.completionError?.code,
        'purchase_ack_failed',
      );
      final entitlement = (await db.shared.load()).payload['entitlement'];
      expect(entitlement, containsPair('vehiclePackUnlocked', true));

      await owner.close();
      await db.close();
      await bind();
      await settle();
      client.recoveryError = StateError('offline query failed');
      await owner.purchases.recoverPurchases();
      expect(owner.purchases.state.status, VehiclePackPurchaseStatus.idle);
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
      expect((await db.shared.load()).payload['entitlement'], entitlement);

      client.recoveryError = null;
      client.recovered = [sharedTestPurchase()];
      await owner.purchases.recoverPurchases();
      client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await settle();
      expect(client.completions, 1);
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
      expect(owner.purchases.state.error, isNull);
    },
  );
  test(
    'late restore events are awaited with one native request and remain valid after timeout',
    () async {
      Timer? delayed;
      client.restoreAction = () async {
        delayed = Timer(
          const Duration(milliseconds: 10),
          () => client.emit(
            sharedTestPurchase(status: IapPurchaseStatus.restored),
          ),
        );
      };
      await Future.wait(
        List.generate(10, (_) => owner.purchases.restoreVehiclePack()),
      );
      delayed?.cancel();
      expect(client.restores, 1);
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      expect(owner.purchases.state.status, VehiclePackPurchaseStatus.restored);
      await owner.close();
      await db.close();
      await bind();
      await owner.purchases.restoreVehiclePack();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await settle();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
    },
  );
  test(
    'restore error/empty query/stream error never revoke owned cache',
    () async {
      client.emit(sharedTestPurchase());
      await settle();
      client.restoreAction = () async =>
          throw StateError('store temporarily unavailable');
      await owner.purchases.restoreVehiclePack();
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
      expect(owner.purchases.state.status, VehiclePackPurchaseStatus.error);
      client.updates.addError(StateError('stream disconnected'));
      await settle();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      client.recoveryError = StateError('query unavailable');
      await owner.purchases.recoverPurchases();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
      client.recoveryError = null;
      await owner.purchases.recoverPurchases();
      expect(owner.purchases.state.vehiclePackUnlocked, isTrue);
    },
  );
  test(
    'product load/buy are single-flight; pending and pending-stream errors prevent repurchase',
    () async {
      await Future.wait(
        List.generate(20, (_) => owner.purchases.loadVehiclePackProduct()),
      );
      expect(client.queries, 1);
      expect(client.queriedIds.single, {
        VehicleUnlockCatalog.vehiclePackProductId,
      });
      final started = await Future.wait(
        List.generate(20, (_) => owner.purchases.buyVehiclePack()),
      );
      expect(started.where((value) => value).length, 1);
      expect(client.buys, 1);
      client.emit(
        sharedTestPurchase(status: IapPurchaseStatus.pending, needsAck: false),
      );
      await settle();
      client.updates.addError(StateError('pending stream disconnected'));
      await settle();
      expect(
        await owner.purchases.buyVehiclePack(product: sharedTestProduct()),
        isFalse,
      );
      expect(client.buys, 1);
      expect(owner.purchases.state.vehiclePackUnlocked, isFalse);
    },
  );
  test(
    'silent restore is unconfirmed and later success updates both projections',
    () async {
      await owner.purchases.restoreVehiclePack();
      expect(
        owner.purchases.state.status,
        VehiclePackPurchaseStatus.restoreUnconfirmed,
      );
      expect(owner.purchases.state.ownership, VehiclePackOwnership.notOwned);
      client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await settle();
      expect(owner.purchases.state.ownership, VehiclePackOwnership.owned);
      expect(
        VehicleUnlockCatalog.isVehicleUnlocked(
          'bus',
          owner.purchases.state.entitlement,
        ),
        isTrue,
      );
    },
  );
  test(
    'Documents failure reports an initialization error without temp fallback or a second store listener',
    () async {
      await owner.close();
      var failDirectory = true;
      client = SharedTestPurchaseClient();
      clients.add(client);
      owner = SharedAppController(
        openDatabase: () async => db,
        documentsDirectory: () async {
          if (failDirectory) {
            throw const FileSystemException('Documents unavailable');
          }
          return documents;
        },
        purchaseClientFactory: () => client,
      );
      owners.add(owner);
      await expectLater(
        owner.initialize(),
        throwsA(isA<FileSystemException>()),
      );
      expect(owner.isReady, isFalse);
      expect(owner.error, isA<FileSystemException>());
      expect(client.streamReads, 0);
      failDirectory = false;
      await owner.initialize();
      expect(owner.isReady, isTrue);
      expect(client.streamReads, 1);
    },
  );
  test(
    'avatar flush failure leaves profile untouched; missing saved files retain metadata and warn',
    () async {
      await owner.close();
      client = SharedTestPurchaseClient();
      clients.add(client);
      owner = SharedAppController(
        openDatabase: () async => db,
        documentsDirectory: () async => documents,
        purchaseClientFactory: () => client,
        avatarWriter: (file, bytes) async =>
            throw const FileSystemException('injected flush failure'),
      );
      owners.add(owner);
      await owner.initialize();
      final before = owner.profile;
      await expectLater(photo(), throwsA(isA<FileSystemException>()));
      expect(owner.profile, before);
      expect((await db.shared.load()).payload['profile'], before);
      await owner.close();
      await db.close();
      await bind();
      final path = await photo();
      await usePhoto(path);
      final saved = owner.profile;
      await File(path).delete();
      await owner.close();
      await db.close();
      await bind();
      expect(owner.missingAvatar, isTrue);
      expect(owner.profile, saved);
      await owner.saveProfile(
        {'childName': '파일이 없어도 이름은 유지'},
        baseline: {'childName': saved['childName']},
      );
      expect(
        owner.profile['customAvatarImagePath'],
        saved['customAvatarImagePath'],
      );
    },
  );
  for (final mode in AppMode.values) {
    test(
      '${mode.name} stale runtime draft cannot revert newer profile, avatar or settings',
      () async {
        final path = await photo();
        await usePhoto(path);
        final old = owner.modeConfig(mode);
        await owner.saveModeConfig(mode, {
          ...old,
          'childName': '최신 이름',
          'durationMs': const Duration(minutes: 35).inMilliseconds,
        }, baseline: old);
        await defaultPhoto();
        await owner.saveModeConfig(mode, {
          ...old,
          'motivationVideoEnabled': false,
        }, baseline: old);
        expect(owner.profile['childName'], '최신 이름');
        expect(owner.profile['avatarMode'], 'defaultImage');
        expect(owner.profile['customAvatarImagePath'], isNull);
        expect(
          owner.modeConfig(mode)['durationMs'],
          const Duration(minutes: 35).inMilliseconds,
        );
        expect(owner.modeConfig(mode)['motivationVideoEnabled'], isFalse);
        final baseline = owner.modeConfig(mode);
        await Future.wait([
          owner.saveModeConfig(mode, {
            ...baseline,
            'showRemainingTime': false,
          }, baseline: baseline),
          owner.saveModeConfig(mode, {
            ...baseline,
            'keepScreenAwake': true,
          }, baseline: baseline),
        ]);
        expect(owner.modeConfig(mode)['showRemainingTime'], isFalse);
        expect(owner.modeConfig(mode)['keepScreenAwake'], isTrue);
        expect(await File(path).exists(), isTrue);
      },
    );
  }
}
