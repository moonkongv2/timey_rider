import 'dart:async';
import 'package:timey_rider/catalogs/vehicle_unlock_catalog.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';

IapProductDetails sharedTestProduct() => IapProductDetails(
  id: VehicleUnlockCatalog.vehiclePackProductId,
  title: 'Vehicle Pack',
  description: 'Test product',
  price: r'$2.99',
  rawPrice: 2.99,
  currencyCode: 'USD',
  currencySymbol: r'$',
);
IapPurchaseUpdate sharedTestPurchase({
  IapPurchaseStatus status = IapPurchaseStatus.purchased,
  bool needsAck = true,
  String purchaseId = 'p4-purchase',
  String? storeTransactionId,
}) => IapPurchaseUpdate(
  productId: VehicleUnlockCatalog.vehiclePackProductId,
  status: status,
  purchaseId: purchaseId,
  storeTransactionId: storeTransactionId,
  transactionDate: '2026-11-14',
  pendingCompletePurchase: needsAck,
);

/// Store events are controlled test inputs; this never calls StoreKit/Play Billing.
class SharedTestPurchaseClient
    implements IapPurchaseClient, IapPurchaseRecoveryClient {
  final updates = StreamController<List<IapPurchaseUpdate>>.broadcast();
  int streamReads = 0,
      queries = 0,
      buys = 0,
      restores = 0,
      completions = 0,
      recoveries = 0;
  int ackFailures = 0;
  Object? queryError, recoveryError;
  Future<void> Function()? restoreAction;
  Future<bool> Function()? buyAction;
  Future<IapProductQueryResult> Function()? queryAction;
  List<IapPurchaseUpdate> recovered = [];
  final queriedIds = <Set<String>>[];
  @override
  Stream<List<IapPurchaseUpdate>> get purchaseStream {
    streamReads++;
    return updates.stream;
  }

  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<IapProductQueryResult> queryProducts(Set<String> productIds) async {
    queries++;
    queriedIds.add(productIds);
    if (queryError != null) throw queryError!;
    return queryAction?.call() ??
        IapProductQueryResult(products: [sharedTestProduct()]);
  }

  @override
  Future<bool> buyNonConsumable(IapProductDetails product) async {
    buys++;
    return buyAction?.call() ?? true;
  }

  @override
  Future<void> restorePurchases() async {
    restores++;
    await restoreAction?.call();
  }

  @override
  Future<void> completePurchase(IapPurchaseUpdate purchase) async {
    completions++;
    if (ackFailures > 0) {
      ackFailures--;
      throw StateError('injected native acknowledgement failure');
    }
  }

  @override
  Future<List<IapPurchaseUpdate>> queryExistingPurchases() async {
    recoveries++;
    if (recoveryError != null) throw recoveryError!;
    return recovered;
  }

  void emit(IapPurchaseUpdate value) => updates.add([value]);
  Future<void> close() => updates.close();
}
