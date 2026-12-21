import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/models/purchase_entitlement.dart';
import 'package:timey_rider/services/local_purchase_entitlement_store.dart';
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import '../support/shared_app_test_fakes.dart';
import '../support/progress_preferences_store.dart';

class _Store implements PurchaseEntitlementStore {
  bool failLoad = false;
  bool failSave = false;
  int saves = 0;
  PurchaseEntitlement value = const PurchaseEntitlement.locked();
  @override
  Future<PurchaseEntitlement> load() async {
    if (failLoad) throw StateError('cache unavailable');
    return value;
  }

  @override
  Future<void> save(PurchaseEntitlement entitlement) async {
    if (failSave) throw StateError('save failed');
    saves++;
    value = entitlement;
  }
}

class _HeldAckClient extends SharedTestPurchaseClient {
  final retryStarted = Completer<void>();
  final releaseAck = Completer<void>();

  @override
  Future<void> completePurchase(IapPurchaseUpdate purchase) async {
    await super.completePurchase(purchase);
    if (completions == 2) {
      retryStarted.complete();
      await releaseAck.future;
    }
  }
}

class _HeldInventoryClient extends SharedTestPurchaseClient {
  final queried = Completer<void>();
  final inventory = Completer<List<IapPurchaseUpdate>>();
  @override
  Future<List<IapPurchaseUpdate>> queryExistingPurchases() {
    queried.complete();
    return inventory.future;
  }
}

void main() {
  group('independent delivery, completion and restore results', () {
    late _HeldAckClient client;
    late _Store store;
    late VehiclePackPurchaseController controller;
    setUp(() {
      client = _HeldAckClient();
      store = _Store();
      controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
        restoreEventTimeout: const Duration(milliseconds: 25),
      );
    });
    tearDown(() async {
      if (!client.releaseAck.isCompleted) client.releaseAck.complete();
      controller.dispose();
      await client.close();
    });
    Future<void> send(IapPurchaseUpdate update) async {
      client.emit(update);
      await pumpEventQueue();
      await controller.pendingUpdates;
    }

    test(
      'a purchase received during restore cannot confirm that restore',
      () async {
        client.restoreAction = () => send(sharedTestPurchase());
        expect(
          await controller.restoreVehiclePack(),
          VehiclePackRestoreResult.unconfirmed,
        );
        expect(controller.state.ownership, VehiclePackOwnership.owned);
        expect(
          controller.state.status,
          VehiclePackPurchaseStatus.restoreUnconfirmed,
        );
        expect(store.saves, 1);
        expect(client.completions, 1);
      },
    );

    test('IRV-01 persistent restore save failure remains a failure', () async {
      store.failSave = true;
      client.restoreAction = () async {
        await send(
          sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          ),
        );
        await controller.recoverPurchases();
      };
      expect(
        await controller.restoreVehiclePack(),
        VehiclePackRestoreResult.failed,
      );
      expect(controller.state.error?.code, 'purchase_cache_failed');
      expect(controller.state.vehiclePackUnlocked, isFalse);
      expect(store.saves, 0);
      expect(client.completions, 0);
    });

    for (final purchaseId in ['separate purchase', '0']) {
      test(
        'IRV-01 a separate purchase cannot recover a failed restore ($purchaseId)',
        () async {
          store.failSave = true;
          client.restoreAction = () async {
            await send(
              sharedTestPurchase(
                status: IapPurchaseStatus.restored,
                needsAck: false,
                purchaseId: purchaseId == '0' ? '0' : 'restore',
              ),
            );
            store.failSave = false;
            await send(sharedTestPurchase(purchaseId: purchaseId));
          };
          expect(
            await controller.restoreVehiclePack(),
            VehiclePackRestoreResult.failed,
          );
          expect(controller.state.vehiclePackUnlocked, isTrue);
          expect(store.saves, 1);
          expect(client.completions, 1);
        },
      );
    }

    test(
      'IRV-01 a prior restore save retry cannot confirm a new restore',
      () async {
        store.failSave = true;
        client.restoreAction = () => send(
          sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          ),
        );
        expect(
          await controller.restoreVehiclePack(),
          VehiclePackRestoreResult.failed,
        );

        store.failSave = false;
        client.restoreAction = controller.recoverPurchases;
        expect(
          await controller.restoreVehiclePack(),
          VehiclePackRestoreResult.unconfirmed,
        );
        expect(controller.state.vehiclePackUnlocked, isTrue);
        expect(store.saves, 1);
        expect(client.completions, 0);
      },
    );

    test('IRV-01 a queued event still belongs to the prior restore', () async {
      await send(sharedTestPurchase(purchaseId: 'already delivered'));
      client.emit(sharedTestPurchase(purchaseId: 'finish held'));
      await client.retryStarted.future.timeout(const Duration(seconds: 1));

      client.restoreAction = () async {
        client.emit(
          sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          ),
        );
        await pumpEventQueue();
      };
      expect(
        await controller.restoreVehiclePack(),
        VehiclePackRestoreResult.unconfirmed,
      );
      expect(store.saves, 2);

      client.restoreAction = () async {
        client.releaseAck.complete();
        await controller.pendingUpdates;
      };
      expect(
        await controller.restoreVehiclePack(),
        VehiclePackRestoreResult.unconfirmed,
      );
      expect(store.saves, 3);
      expect(client.completions, 2);
    });

    test('IRV-01 native restore failure wins after a save retry', () async {
      store.failSave = true;
      client.restoreAction = () async {
        await send(
          sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          ),
        );
        store.failSave = false;
        await controller.recoverPurchases();
        throw StateError('native restore failed');
      };
      expect(
        await controller.restoreVehiclePack(),
        VehiclePackRestoreResult.failed,
      );
      expect(controller.state.vehiclePackUnlocked, isTrue);
      expect(store.saves, 1);
      expect(client.completions, 0);
    });

    test(
      'restore confirms delivery while finish is held, then the queue drains once',
      () async {
        await send(sharedTestPurchase(purchaseId: 'already delivered'));
        final event = sharedTestPurchase(status: IapPurchaseStatus.restored);
        client.restoreAction = () async => client.emit(event);
        final restoring = controller.restoreVehiclePack();
        await client.retryStarted.future.timeout(const Duration(seconds: 1));
        expect(await restoring, VehiclePackRestoreResult.restored);
        expect(controller.state.completing, isTrue);
        expect(controller.state.ownership, VehiclePackOwnership.owned);
        final recovery = controller.recoverPurchases();
        client.emit(event);
        await pumpEventQueue();
        expect(client.completions, 2);
        client.releaseAck.complete();
        await recovery;
        await controller.pendingUpdates;
        expect(controller.state.completing, isFalse);
        expect(controller.state.status, VehiclePackPurchaseStatus.restored);
        expect(client.completions, 2);
        expect(store.saves, 2);
      },
    );

    test(
      'retry of an older restore does not replace a new restore failure',
      () async {
        client.ackFailures = 1;
        client.restoreAction = () =>
            send(sharedTestPurchase(status: IapPurchaseStatus.restored));
        expect(
          await controller.restoreVehiclePack(),
          VehiclePackRestoreResult.restored,
        );
        expect(controller.state.completionError?.code, 'purchase_ack_failed');
        client.restoreAction = () async => throw StateError('offline');
        expect(
          await controller.restoreVehiclePack(),
          VehiclePackRestoreResult.failed,
        );
        expect(controller.state.error?.code, 'restore_failed');
        client.releaseAck.complete();
        await controller.recoverPurchases();
        expect(controller.state.error?.code, 'restore_failed');
        expect(controller.state.completionError, isNull);
        expect(controller.state.ownership, VehiclePackOwnership.owned);
        expect(store.saves, 1);
        expect(client.completions, 2);
      },
    );

    test('success for one key leaves the other key scheduled', () async {
      client.ackFailures = 2;
      final first = sharedTestPurchase(purchaseId: 'first');
      await send(first);
      await send(sharedTestPurchase(purchaseId: 'second'));
      await send(first);
      expect(controller.state.completionError?.code, 'purchase_ack_failed');
      expect(controller.hasUnresolvedPurchase, isTrue);
      await controller.recoverPurchases();
      expect(controller.state.completionError, isNull);
      expect(controller.hasUnresolvedPurchase, isFalse);
      expect(store.saves, 2);
      expect(client.completions, 4);
    });

    test(
      'a restore during delivery retry does not lose the original finish',
      () async {
        store.failSave = true;
        await send(sharedTestPurchase());
        expect(store.saves, 0);
        expect(client.completions, 0);
        expect(controller.state.vehiclePackUnlocked, isFalse);
        await send(sharedTestPurchase(status: IapPurchaseStatus.canceled));
        expect(client.completions, 0);
        store.failSave = false;
        await send(
          sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          ),
        );
        await controller.recoverPurchases();
        expect(store.saves, 1);
        expect(client.completions, 1);
        expect(controller.state.ownership, VehiclePackOwnership.owned);
      },
    );

    for (final restoreFirst in [true, false]) {
      test(
        'restore without finish never suppresses a later required finish (restore first: $restoreFirst)',
        () async {
          final restored = sharedTestPurchase(
            status: IapPurchaseStatus.restored,
            needsAck: false,
          );
          if (restoreFirst) await send(restored);
          expect(client.completions, 0);
          client.ackFailures = 1;
          await send(sharedTestPurchase());
          await send(restored);
          expect(client.completions, 1);
          expect(controller.state.completionError?.code, 'purchase_ack_failed');
          client.releaseAck.complete();
          await controller.recoverPurchases();
          await send(sharedTestPurchase());
          expect(client.completions, 2);
          expect(store.saves, 1);
          expect(controller.state.completionError, isNull);
        },
      );
    }

    test(
      'a closed cancellation can be retried without its cleanup replacing the next buy',
      () async {
        await controller.loadCachedEntitlement();
        final product = sharedTestProduct();
        expect(await controller.buyVehiclePack(product: product), isTrue);
        await send(
          sharedTestPurchase(
            status: IapPurchaseStatus.pending,
            needsAck: false,
          ),
        );
        client.ackFailures = 1;
        await send(sharedTestPurchase(status: IapPurchaseStatus.canceled));
        expect(controller.state.status, VehiclePackPurchaseStatus.canceled);
        expect(
          controller.state.completionError?.code,
          'purchase_completion_failed',
        );
        expect(controller.state.ownership, VehiclePackOwnership.notOwned);
        expect(await controller.buyVehiclePack(product: product), isTrue);
        client.releaseAck.complete();
        await controller.recoverPurchases();
        expect(
          controller.state.status,
          VehiclePackPurchaseStatus.purchaseInProgress,
        );
        expect(controller.state.completionError, isNull);
        expect(controller.blocksNewPurchase, isTrue);
        expect(client.buys, 2);
        expect(store.saves, 0);
      },
    );

    test(
      'unknown StoreKit exception and empty query cannot release a purchase',
      () async {
        client.buyAction = () async => throw PlatformException(code: 'unknown');
        await controller.loadCachedEntitlement();
        final product = sharedTestProduct();
        expect(await controller.buyVehiclePack(product: product), isFalse);
        await controller.recoverPurchases();
        expect(await controller.buyVehiclePack(product: product), isFalse);
        expect(
          controller.state.status,
          VehiclePackPurchaseStatus.purchaseUnconfirmed,
        );
        expect(controller.state.ownership, VehiclePackOwnership.notOwned);
        expect(client.buys, 1);
        expect(store.saves, 0);
        expect(client.completions, 0);
      },
    );
  });

  for (final terminal in [
    IapPurchaseStatus.canceled,
    IapPurchaseStatus.error,
  ]) {
    test(
      'CD-08 unrelated ${terminal.name} before the first pending keeps the buy guarded',
      () async {
        final client = SharedTestPurchaseClient();
        final controller = VehiclePackPurchaseController(
          purchaseClient: client,
          entitlementStore: _Store(),
        );
        addTearDown(() async {
          controller.dispose();
          await client.close();
        });
        final product = sharedTestProduct();
        expect(await controller.buyVehiclePack(product: product), isTrue);
        final old = sharedTestPurchase(
          status: terminal,
          storeTransactionId: 'old',
          needsAck: true,
        );
        client.emit(old);
        client.emit(old);
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(client.completions, 1);
        expect(
          controller.state.status,
          VehiclePackPurchaseStatus.purchaseUnconfirmed,
        );
        await controller.recoverPurchases();
        expect(controller.hasUnresolvedPurchase, isTrue);
        expect(await controller.buyVehiclePack(product: product), isFalse);
        expect(client.buys, 1);
        client.emit(sharedTestPurchase(storeTransactionId: 'current'));
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(controller.state.vehiclePackUnlocked, isTrue);
        expect(controller.hasUnresolvedPurchase, isFalse);
      },
    );
  }

  for (final ackFails in [false, true]) {
    test(
      'CD-08 an unrelated error cannot mask a native launch refusal (ack failure: $ackFails)',
      () async {
        final client = SharedTestPurchaseClient()
          ..ackFailures = ackFails ? 1 : 0;
        final launch = Completer<bool>();
        client.buyAction = () => launch.future;
        final controller = VehiclePackPurchaseController(
          purchaseClient: client,
          entitlementStore: _Store(),
        );
        addTearDown(() async {
          controller.dispose();
          await client.close();
        });
        final buying = controller.buyVehiclePack(product: sharedTestProduct());
        client.emit(
          sharedTestPurchase(
            status: IapPurchaseStatus.error,
            storeTransactionId: 'old',
            needsAck: true,
          ),
        );
        await pumpEventQueue();
        expect(
          controller.state.status,
          VehiclePackPurchaseStatus.purchaseInProgress,
        );
        launch.complete(false);
        expect(await buying, isFalse);
        expect(controller.state.error?.code, 'purchase_not_started');
        expect(
          controller.state.completionError?.code,
          ackFails ? 'purchase_completion_failed' : null,
        );
        expect(controller.hasUnresolvedPurchase, ackFails);
        await controller.recoverPurchases();
        expect(client.completions, ackFails ? 2 : 1);
        expect(controller.hasUnresolvedPurchase, isFalse);
      },
    );
  }

  test(
    'CD-08 direct store sheet cancellation ends only a local unkeyed buy',
    () async {
      final client = SharedTestPurchaseClient();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      final product = sharedTestProduct();
      for (final id in ['', product.id]) {
        expect(await controller.buyVehiclePack(product: product), isTrue);
        client.emit(
          IapPurchaseUpdate(
            productId: id,
            status: IapPurchaseStatus.canceled,
            isBillingFlowCancellation: true,
          ),
        );
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(controller.state.status, VehiclePackPurchaseStatus.canceled);
        expect(controller.hasUnresolvedPurchase, isFalse);
      }
      expect(client.buys, 2);
      client.restoreAction = () async => client.emit(
        sharedTestPurchase(status: IapPurchaseStatus.restored, needsAck: false),
      );
      expect(
        await controller.restoreVehiclePack(),
        VehiclePackRestoreResult.restored,
      );
      expect(client.restores, 1);
      expect(client.completions, 0);
    },
  );

  test(
    'CD-08 stream error retains the buy guard until store evidence arrives',
    () async {
      final client = SharedTestPurchaseClient();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      expect(
        await controller.buyVehiclePack(product: sharedTestProduct()),
        isTrue,
      );
      client.updates.addError(StateError('stream interrupted'));
      await pumpEventQueue();
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.purchaseUnconfirmed,
      );
      expect(controller.state.error, isNull);
      expect(controller.hasUnresolvedPurchase, isTrue);

      await controller.recoverPurchases();
      expect(controller.hasUnresolvedPurchase, isTrue);
      expect(
        await controller.buyVehiclePack(product: sharedTestProduct()),
        isFalse,
      );
      expect(client.buys, 1);
      await controller.restoreVehiclePack();
      expect(client.restores, 0);

      final purchase = sharedTestPurchase();
      client.recovered = [purchase];
      await controller.recoverPurchases();
      client.emit(purchase);
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.hasUnresolvedPurchase, isFalse);
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(client.completions, 1);
    },
  );

  test('CD-08 a late terminal event permits another purchase', () async {
    final client = SharedTestPurchaseClient();
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _Store(),
    );
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    await controller.buyVehiclePack(product: sharedTestProduct());
    final pending = sharedTestPurchase(
      status: IapPurchaseStatus.pending,
      needsAck: false,
    );
    client.recovered = [pending];
    await controller.recoverPurchases();
    expect(controller.hasUnresolvedPurchase, isTrue);
    client.emit(pending);
    await pumpEventQueue();
    await controller.pendingUpdates;
    await controller.recoverPurchases();
    expect(controller.state.status, VehiclePackPurchaseStatus.pending);
    expect(controller.hasUnresolvedPurchase, isTrue);
    client.emit(
      sharedTestPurchase(status: IapPurchaseStatus.canceled, needsAck: false),
    );
    await pumpEventQueue();
    await controller.pendingUpdates;
    expect(controller.hasUnresolvedPurchase, isFalse);
    expect(
      await controller.buyVehiclePack(product: sharedTestProduct()),
      isTrue,
    );
    expect(client.buys, 2);
  });

  for (final beforeLaunch in [true, false]) {
    test(
      'CD-08 historical inventory and late stream pending cannot release a new buy (pre-launch query: $beforeLaunch)',
      () async {
        final client = _HeldInventoryClient();
        final controller = VehiclePackPurchaseController(
          purchaseClient: client,
          entitlementStore: _Store(),
          now: () => DateTime.fromMillisecondsSinceEpoch(2000),
        );
        addTearDown(() async {
          controller.dispose();
          await client.close();
        });
        final product = sharedTestProduct();
        if (!beforeLaunch) await controller.buyVehiclePack(product: product);
        final recovery = controller.recoverPurchases();
        await client.queried.future;
        if (beforeLaunch) await controller.buyVehiclePack(product: product);
        final old = IapPurchaseUpdate(
          productId: product.id,
          storeTransactionId: 'older',
          status: IapPurchaseStatus.pending,
          transactionDate: beforeLaunch ? null : '1000',
        );
        client.inventory.complete([old]);
        await recovery;
        client.emit(
          sharedTestPurchase(
            status: IapPurchaseStatus.canceled,
            storeTransactionId: 'older',
          ),
        );
        client.emit(old);
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(controller.hasUnresolvedPurchase, isTrue);
        expect(await controller.buyVehiclePack(product: product), isFalse);
        expect(client.buys, 1);
        client.emit(
          IapPurchaseUpdate(
            productId: product.id,
            status: IapPurchaseStatus.canceled,
            isBillingFlowCancellation: true,
          ),
        );
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(controller.hasUnresolvedPurchase, isFalse);
      },
    );
  }

  test(
    'CD-08 reconciles a recovered pending token when its stream pending arrives last',
    () async {
      final client = SharedTestPurchaseClient();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      final product = sharedTestProduct();
      await controller.buyVehiclePack(product: product);
      final pending = sharedTestPurchase(
        status: IapPurchaseStatus.pending,
        storeTransactionId: 'current',
        needsAck: false,
      );
      client.recovered = [pending];
      await controller.recoverPurchases();
      client.emit(
        sharedTestPurchase(
          status: IapPurchaseStatus.canceled,
          storeTransactionId: 'current',
        ),
      );
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.purchaseUnconfirmed,
      );
      expect(await controller.buyVehiclePack(product: product), isFalse);
      client.emit(pending);
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.status, VehiclePackPurchaseStatus.canceled);
      expect(controller.hasUnresolvedPurchase, isFalse);
      expect(client.completions, 1);
      expect(await controller.buyVehiclePack(product: product), isTrue);
      client.emit(pending);
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.hasUnresolvedPurchase, isTrue);
    },
  );

  testWidgets(
    'CD-08 an interrupted native buy stays locked and automatically recovers',
    (tester) async {
      final client = SharedTestPurchaseClient();
      final native = Completer<bool>();
      client.buyAction = () => native.future;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      final buying = controller.buyVehiclePack(product: sharedTestProduct());
      client.updates.addError(StateError('stream interrupted'));
      await tester.pump();
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.purchaseInProgress,
      );
      native.complete(true);
      await tester.pump();
      expect(await buying, isTrue);
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.purchaseUnconfirmed,
      );
      expect(
        await controller.buyVehiclePack(product: sharedTestProduct()),
        isFalse,
      );
      expect(client.buys, 1);
      expect(client.recoveries, 0);
      client.recovered = [sharedTestPurchase()];
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(client.recoveries, 1);
      expect(client.completions, 1);
      expect(controller.state.vehiclePackUnlocked, isTrue);
    },
  );

  for (final status in [
    VehiclePackPurchaseStatus.idle,
    VehiclePackPurchaseStatus.purchased,
    VehiclePackPurchaseStatus.purchaseInProgress,
    VehiclePackPurchaseStatus.pending,
  ]) {
    test('CD-08 a background query error preserves ${status.name}', () async {
      final client = SharedTestPurchaseClient();
      final store = _Store();
      if (status == VehiclePackPurchaseStatus.idle) {
        store.value = const PurchaseEntitlement(vehiclePackUnlocked: true);
      }
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      await controller.loadCachedEntitlement();
      if (status != VehiclePackPurchaseStatus.idle) {
        await controller.buyVehiclePack(product: sharedTestProduct());
      }
      if (status == VehiclePackPurchaseStatus.purchased ||
          status == VehiclePackPurchaseStatus.pending) {
        client.emit(
          sharedTestPurchase(
            status: status == VehiclePackPurchaseStatus.purchased
                ? IapPurchaseStatus.purchased
                : IapPurchaseStatus.pending,
            needsAck: false,
          ),
        );
        await pumpEventQueue();
        await controller.pendingUpdates;
      }
      expect(controller.state.status, status);
      final ownership = controller.state.ownership;
      final unresolved = controller.hasUnresolvedPurchase;
      client.recoveryError = StateError('offline query failed');
      await controller.recoverPurchases();
      expect(controller.state.ownership, ownership);
      expect(controller.hasUnresolvedPurchase, unresolved);
      expect(controller.state.status, status);
    });
  }

  test('CD-08 an ack retry is serialized with stream delivery', () async {
    final client = _HeldAckClient()..ackFailures = 1;
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _Store(),
    );
    addTearDown(() async {
      controller.dispose();
      await client.close();
    });
    client.emit(sharedTestPurchase());
    await pumpEventQueue();
    await controller.pendingUpdates;
    expect(controller.state.completionError?.code, 'purchase_ack_failed');

    final recovery = controller.recoverPurchases();
    await client.retryStarted.future;
    late VehiclePackPurchaseStatus duringAck;
    try {
      client.emit(
        sharedTestPurchase(status: IapPurchaseStatus.pending, needsAck: false),
      );
      await pumpEventQueue();
      duringAck = controller.state.status;
    } finally {
      client.releaseAck.complete();
      await recovery;
      await controller.pendingUpdates;
    }
    expect(client.completions, 2);
    expect(duringAck, VehiclePackPurchaseStatus.purchased);
  });

  test(
    'CD-08 pending survives a stream error and an unrelated cancellation',
    () async {
      final client = SharedTestPurchaseClient();
      final store = _Store();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      await controller.loadCachedEntitlement();
      await controller.buyVehiclePack(product: sharedTestProduct());
      client.emit(
        sharedTestPurchase(
          status: IapPurchaseStatus.pending,
          purchaseId: 'pending-order',
          storeTransactionId: 'stable-token',
          needsAck: false,
        ),
      );
      client.updates.addError(StateError('stream interrupted'));
      client.emit(
        sharedTestPurchase(
          status: IapPurchaseStatus.canceled,
          purchaseId: 'other-order',
          needsAck: false,
        ),
      );
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.status, VehiclePackPurchaseStatus.pending);
      expect(controller.state.ownership, VehiclePackOwnership.notOwned);
      expect(controller.hasUnresolvedPurchase, isTrue);
      expect(
        await controller.buyVehiclePack(product: sharedTestProduct()),
        isFalse,
      );
      expect(client.buys, 1);
      expect(store.saves, 0);

      client.emit(
        sharedTestPurchase(
          purchaseId: 'final-order',
          storeTransactionId: 'stable-token',
        ),
      );
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.vehiclePackUnlocked, isTrue);
      expect(controller.hasUnresolvedPurchase, isFalse);
      expect(client.completions, 1);
    },
  );

  test(
    'CD-08 purchase and restore updates share a transaction ack during retry',
    () async {
      final client = _HeldAckClient()..ackFailures = 1;
      final store = _Store();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      client.emit(sharedTestPurchase(storeTransactionId: 'stable-token'));
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.completionError?.code, 'purchase_ack_failed');
      final restore = sharedTestPurchase(
        status: IapPurchaseStatus.restored,
        storeTransactionId: 'stable-token',
        purchaseId: 'different-display-id',
      );
      client.recovered = [restore];
      final recovering = controller.recoverPurchases();
      await client.retryStarted.future;
      client.emit(restore);
      await pumpEventQueue();
      client.releaseAck.complete();
      await recovering;
      await controller.pendingUpdates;
      expect(client.completions, 2); // One failed attempt, one success.
      expect(store.saves, 1);
      expect(controller.state.vehiclePackUnlocked, isTrue);
      expect(controller.state.error, isNull);
    },
  );

  for (final streamFirst in [true, false]) {
    test(
      'CD-08 terminal acknowledgement retries without unlocking or repeating success (stream first: $streamFirst)',
      () async {
        final client = SharedTestPurchaseClient()..ackFailures = 1;
        final controller = VehiclePackPurchaseController(
          purchaseClient: client,
          entitlementStore: _Store(),
        );
        addTearDown(() async {
          controller.dispose();
          await client.close();
        });
        final canceled = sharedTestPurchase(status: IapPurchaseStatus.canceled);
        client.emit(canceled);
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(
          controller.state.completionError?.code,
          'purchase_completion_failed',
        );
        expect(controller.hasUnresolvedPurchase, isTrue);
        if (!streamFirst) await controller.recoverPurchases();
        client.emit(canceled);
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(client.completions, 2);
        expect(controller.state.status, VehiclePackPurchaseStatus.canceled);
        expect(controller.hasUnresolvedPurchase, isFalse);
        expect(controller.state.vehiclePackUnlocked, isFalse);
      },
    );
  }

  test(
    'CD-08 replay clears only its own completion error after product lookup',
    () async {
      final client = SharedTestPurchaseClient()..ackFailures = 1;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      final canceled = sharedTestPurchase(status: IapPurchaseStatus.canceled);
      client.emit(canceled);
      await pumpEventQueue();
      expect(
        controller.state.completionError?.code,
        'purchase_completion_failed',
      );
      await controller.loadVehiclePackProduct();
      expect(controller.state.error, isNull);
      expect(controller.hasUnresolvedPurchase, isTrue);
      final observed = <bool>[];
      controller.addListener(
        () => observed.add(controller.hasUnresolvedPurchase),
      );
      client.emit(canceled);
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(observed, contains(false));
      expect(controller.state.completionError, isNull);
      expect(controller.state.product, isNotNull);
      expect(client.completions, 2);
    },
  );

  test(
    'HR-01 the event wait starts after the delayed native invocation',
    () async {
      final client = SharedTestPurchaseClient();
      final native = Completer<void>();
      client.restoreAction = () => native.future;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
        restoreEventTimeout: const Duration(milliseconds: 10),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      final restore = controller.restoreVehiclePack();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(controller.state.status, VehiclePackPurchaseStatus.restoring);
      expect(client.restores, 1);
      native.complete();
      await restore;
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.restoreUnconfirmed,
      );
      expect(controller.state.error, isNull);

      client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.status, VehiclePackPurchaseStatus.restored);
      expect(controller.state.vehiclePackUnlocked, isTrue);
      expect(client.completions, 1);
    },
  );

  test(
    'HR-01 only a successful restore with an empty stream batch reports no purchase',
    () async {
      final client = SharedTestPurchaseClient();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _Store(),
        restoreEventTimeout: const Duration(milliseconds: 10),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      client.restoreAction = () async {
        await controller
            .recoverPurchases(); // An empty background query is not restore evidence.
        client.updates.addError(StateError('stream interrupted'));
        client.updates.add([]);
      };
      await controller.restoreVehiclePack();
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.restoreUnconfirmed,
      );
      client.restoreAction = () async => client.updates.add([]);
      await controller.restoreVehiclePack();
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.restoreNotFound,
      );
      expect(controller.state.vehiclePackUnlocked, isFalse);
    },
  );

  test(
    'ownership explicitly distinguishes initial loading, cache error, not-owned and owned',
    () async {
      final client = SharedTestPurchaseClient();
      final store = _Store()..failLoad = true;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
      );
      expect(controller.state.ownership, VehiclePackOwnership.loading);
      await expectLater(controller.loadCachedEntitlement(), throwsStateError);
      expect(controller.state.ownership, VehiclePackOwnership.error);
      store.failLoad = false;
      await controller.loadCachedEntitlement();
      expect(controller.state.ownership, VehiclePackOwnership.notOwned);
      expect(controller.state.error, isNull);
      client.emit(sharedTestPurchase());
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      client.queryError = StateError('store query temporarily failed');
      await controller.loadVehiclePackProduct();
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(controller.state.error, isNotNull);
      client.queryError = null;
      await controller.loadVehiclePackProduct();
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(controller.state.error, isNull);
      controller.dispose();
      await client.close();
    },
  );
  test(
    'delivery preparation failure releases its processing key for the next callback',
    () async {
      final client = SharedTestPurchaseClient();
      final store = _Store();
      var calls = 0;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
        now: () {
          if (calls++ == 0) throw StateError('injected clock failure');
          return DateTime.utc(2026, 11, 15);
        },
      );
      client.emit(sharedTestPurchase());
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.error!.code, 'purchase_cache_failed');
      client.emit(sharedTestPurchase());
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.state.vehiclePackUnlocked, isTrue);
      expect(client.completions, 1);
      controller.dispose();
      await client.close();
    },
  );
  test(
    'HR-01 native restore wait expires without starting a duplicate request',
    () async {
      final client = SharedTestPurchaseClient();
      final store = _Store()
        ..value = const PurchaseEntitlement(vehiclePackUnlocked: true);
      final gate = Completer<void>();
      client.restoreAction = () => gate.future;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
        restoreInvocationTimeout: const Duration(milliseconds: 20),
        restoreEventTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(() async {
        controller.dispose();
        await client.close();
      });
      await controller.loadCachedEntitlement();
      await controller.restoreVehiclePack();
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(
        controller.state.status,
        VehiclePackPurchaseStatus.restoreUnconfirmed,
      );
      expect(controller.state.error, isNull);
      expect(controller.isRestoreRunning, isTrue);
      await controller.restoreVehiclePack();
      expect(client.restores, 1);
      gate.complete();
      client.emit(sharedTestPurchase(status: IapPurchaseStatus.restored));
      await pumpEventQueue();
      await controller.pendingUpdates;
      expect(controller.isRestoreRunning, isFalse);
      expect(controller.state.status, VehiclePackPurchaseStatus.restored);
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(client.completions, 1);
    },
  );
  for (final key in [
    'purchase.vehiclePackSource',
    'purchase.vehiclePackUnlocked',
  ]) {
    test(
      'legacy Timey false native write at $key is never acknowledged as a purchase',
      () async {
        final disk = installProgressPreferencesStore()..failKey = key;
        final client = SharedTestPurchaseClient();
        final controller = VehiclePackPurchaseController(
          purchaseClient: client,
          entitlementStore: const LocalPurchaseEntitlementStore(),
        );
        client.emit(sharedTestPurchase());
        await pumpEventQueue();
        await controller.pendingUpdates;
        expect(controller.state.vehiclePackUnlocked, isFalse);
        expect(client.completions, 0);
        expect(controller.state.error!.code, 'purchase_cache_failed');
        expect(
          (await disk.getAll())['flutter.purchase.vehiclePackUnlocked'],
          isNot(true),
        );
        controller.dispose();
        await client.close();
      },
    );
  }
}
