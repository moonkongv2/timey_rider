import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/models/purchase_entitlement.dart';
import 'package:timey_rider/services/local_purchase_entitlement_store.dart';
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import '../support/shared_app_test_fakes.dart';
import '../support/progress_preferences_store.dart';

class _Store implements PurchaseEntitlementStore {
  bool failLoad = false;
  PurchaseEntitlement value = const PurchaseEntitlement.locked();
  @override
  Future<PurchaseEntitlement> load() async {
    if (failLoad) throw StateError('cache unavailable');
    return value;
  }

  @override
  Future<void> save(PurchaseEntitlement entitlement) async {
    value = entitlement;
  }
}

void main() {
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
    'native restore Future timeout preserves an owned pack and finishes with an error',
    () async {
      final client = SharedTestPurchaseClient();
      final store = _Store()
        ..value = const PurchaseEntitlement(vehiclePackUnlocked: true);
      final gate = Completer<void>();
      client.restoreAction = () => gate.future;
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
        restoreEventTimeout: const Duration(milliseconds: 20),
      );
      await controller.loadCachedEntitlement();
      await controller.restoreVehiclePack();
      expect(controller.state.ownership, VehiclePackOwnership.owned);
      expect(controller.state.status, VehiclePackPurchaseStatus.error);
      gate.complete();
      controller.dispose();
      await client.close();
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
