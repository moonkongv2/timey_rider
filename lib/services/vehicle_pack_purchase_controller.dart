import 'dart:async';

import 'package:flutter/foundation.dart';

import '../catalogs/vehicle_unlock_catalog.dart';
import '../models/purchase_entitlement.dart';
import 'iap_purchase_client.dart';
import 'local_purchase_entitlement_store.dart';

enum VehiclePackPurchaseStatus {
  idle,
  loadingProduct,
  productUnavailable,
  purchaseInProgress,
  pending,
  restoring,
  restoreNotFound,
  purchased,
  restored,
  canceled,
  error,
}

enum VehiclePackOwnership { loading, owned, notOwned, error }

const Object _unset = Object();

class VehiclePackPurchaseState {
  const VehiclePackPurchaseState({
    required this.entitlement,
    required this.status,
    this.product,
    this.error,
    this.notFoundIds = const [],
    this.storeAvailable = true,
    this.entitlementLoaded = false,
  });

  const VehiclePackPurchaseState.initial()
    : entitlement = const PurchaseEntitlement.locked(),
      status = VehiclePackPurchaseStatus.idle,
      product = null,
      error = null,
      notFoundIds = const [],
      storeAvailable = true,
      entitlementLoaded = false;

  final PurchaseEntitlement entitlement;
  final VehiclePackPurchaseStatus status;
  final IapProductDetails? product;
  final IapPurchaseError? error;
  final List<String> notFoundIds;
  final bool storeAvailable;
  final bool entitlementLoaded;

  bool get vehiclePackUnlocked => entitlement.vehiclePackUnlocked;
  VehiclePackOwnership get ownership {
    if (vehiclePackUnlocked) return VehiclePackOwnership.owned;
    if (error != null) return VehiclePackOwnership.error;
    return entitlementLoaded
        ? VehiclePackOwnership.notOwned
        : VehiclePackOwnership.loading;
  }

  VehiclePackPurchaseState copyWith({
    PurchaseEntitlement? entitlement,
    VehiclePackPurchaseStatus? status,
    Object? product = _unset,
    Object? error = _unset,
    List<String>? notFoundIds,
    bool? storeAvailable,
    bool? entitlementLoaded,
  }) {
    return VehiclePackPurchaseState(
      entitlement: entitlement ?? this.entitlement,
      status: status ?? this.status,
      product: product == _unset ? this.product : product as IapProductDetails?,
      error: error == _unset ? this.error : error as IapPurchaseError?,
      notFoundIds: List.unmodifiable(notFoundIds ?? this.notFoundIds),
      storeAvailable: storeAvailable ?? this.storeAvailable,
      entitlementLoaded: entitlementLoaded ?? this.entitlementLoaded,
    );
  }
}

class VehiclePackPurchaseController extends ChangeNotifier {
  VehiclePackPurchaseController({
    required this._purchaseClient,
    required this._entitlementStore,
    this.restoreEventTimeout = const Duration(seconds: 3),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _purchaseSubscription = _purchaseClient.purchaseStream.listen(
      _queuePurchaseUpdates,
      onError: (Object error) {
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.error,
            error: _controllerError('purchase_stream_error', '$error'),
          ),
        );
      },
    );
  }

  final IapPurchaseClient _purchaseClient;
  final PurchaseEntitlementStore _entitlementStore;
  final Duration restoreEventTimeout;
  final DateTime Function() _now;
  late final StreamSubscription<List<IapPurchaseUpdate>> _purchaseSubscription;
  Future<void> _purchaseUpdates = Future.value();
  Future<void>? _recoveryOperation;
  Future<IapProductDetails?>? _productOperation;
  Future<bool>? _buyOperation;
  Future<void>? _restoreOperation;
  Completer<void>? _restoreResult;
  final Map<String, IapPurchaseUpdate> _failedCompletions = {};
  Timer? _retryTimer;
  bool _disposed = false;
  bool _unresolvedPurchase = false;
  final Set<String> _completedPurchaseKeys = {};
  final Set<String> _acknowledgedPurchaseKeys = {};
  final Set<String> _processingPurchaseKeys = {};

  VehiclePackPurchaseState _state = const VehiclePackPurchaseState.initial();

  VehiclePackPurchaseState get state => _state;

  /// Drains already queued deliveries before the root closes its database.
  Future<void> get pendingUpdates => _purchaseUpdates;
  bool get hasUnresolvedPurchase =>
      _unresolvedPurchase || _failedCompletions.isNotEmpty;
  void _queuePurchaseUpdates(List<IapPurchaseUpdate> purchases) {
    _purchaseUpdates = _purchaseUpdates
        .then((_) => _handlePurchaseUpdates(purchases))
        .catchError((Object error) {
          _setState(
            _state.copyWith(
              status: VehiclePackPurchaseStatus.error,
              error: _controllerError('purchase_update_failed', '$error'),
            ),
          );
          _scheduleRetry();
        });
  }

  Future<PurchaseEntitlement> loadCachedEntitlement() async {
    try {
      final entitlement = await _entitlementStore.load();
      final recoveredCache = _state.error?.code == 'entitlement_load_failed';
      _setState(
        _state.copyWith(
          entitlement: _state.vehiclePackUnlocked
              ? _state.entitlement
              : entitlement,
          entitlementLoaded: true,
          status: recoveredCache
              ? VehiclePackPurchaseStatus.idle
              : _state.status,
          error: recoveredCache ? null : _state.error,
        ),
      );
    } catch (error) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('entitlement_load_failed', '$error'),
        ),
      );
      rethrow;
    }
    return _state.entitlement;
  }

  Future<void> recoverPurchases() {
    return _recoveryOperation ??= _recoverPurchases().whenComplete(() {
      _recoveryOperation = null;
    });
  }

  Future<void> _recoverPurchases() async {
    if (_disposed) return;
    _retryTimer?.cancel();
    try {
      await _purchaseUpdates;
      for (final purchase in _failedCompletions.values.toList()) {
        if (_disposed) return;
        await _handlePurchaseUpdates([purchase]);
      }
      final client = _purchaseClient;
      if (client is IapPurchaseRecoveryClient) {
        final purchases = await (client as IapPurchaseRecoveryClient)
            .queryExistingPurchases();
        if (_disposed) return;
        _queuePurchaseUpdates(purchases);
        await _purchaseUpdates;
      }
    } catch (error) {
      // A background store query must not revoke cached offline entitlement.
      debugPrint('Unable to recover purchases: $error');
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('purchase_recovery_failed', '$error'),
        ),
      );
      _scheduleRetry();
    }
    if (_failedCompletions.isNotEmpty || _unresolvedPurchase) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_disposed || (_retryTimer?.isActive ?? false)) return;
    _retryTimer = Timer(
      const Duration(seconds: 30),
      () => unawaited(recoverPurchases()),
    );
  }

  Future<IapProductDetails?> loadVehiclePackProduct() {
    if (_disposed) return Future.value(null);
    if (_state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending ||
        _restoreOperation != null) {
      return Future.value(_state.product);
    }
    return _productOperation ??= _loadVehiclePackProduct().whenComplete(() {
      _productOperation = null;
    });
  }

  Future<IapProductDetails?> _loadVehiclePackProduct() async {
    _setState(
      _state.copyWith(
        status: VehiclePackPurchaseStatus.loadingProduct,
        error: null,
        notFoundIds: const [],
      ),
    );

    try {
      final isAvailable = await _purchaseClient.isAvailable();
      if (!isAvailable) {
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.productUnavailable,
            product: null,
            error: _controllerError(
              'store_unavailable',
              'The store is not available.',
            ),
            storeAvailable: false,
          ),
        );
        return null;
      }

      final result = await _purchaseClient.queryProducts({
        VehicleUnlockCatalog.vehiclePackProductId,
      });
      IapProductDetails? product;
      for (final candidate in result.products) {
        if (candidate.id == VehicleUnlockCatalog.vehiclePackProductId) {
          product = candidate;
          break;
        }
      }

      if (product == null) {
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.productUnavailable,
            product: null,
            error:
                result.error ??
                _controllerError(
                  'product_not_found',
                  'The vehicle pack product was not found.',
                ),
            notFoundIds: result.notFoundIds,
            storeAvailable: true,
          ),
        );
        return null;
      }

      _setState(
        _state.copyWith(
          status: _state.status == VehiclePackPurchaseStatus.loadingProduct
              ? VehiclePackPurchaseStatus.idle
              : _state.status,
          product: product,
          error: null,
          notFoundIds: result.notFoundIds,
          storeAvailable: true,
        ),
      );
      return product;
    } catch (error) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          product: null,
          error: _controllerError('product_load_failed', '$error'),
        ),
      );
      return null;
    }
  }

  Future<bool> buyVehiclePack({IapProductDetails? product}) {
    if (_disposed ||
        _state.vehiclePackUnlocked ||
        _restoreOperation != null ||
        _unresolvedPurchase ||
        _failedCompletions.isNotEmpty ||
        _state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending) {
      return Future.value(false);
    }
    return _buyOperation ??= _buyVehiclePack(product: product).whenComplete(() {
      _buyOperation = null;
    });
  }

  Future<bool> _buyVehiclePack({IapProductDetails? product}) async {
    final productToBuy = product ?? _state.product;
    if (productToBuy == null ||
        productToBuy.id != VehicleUnlockCatalog.vehiclePackProductId) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.productUnavailable,
          error: _controllerError(
            'product_not_loaded',
            'The vehicle pack product has not been loaded.',
          ),
        ),
      );
      return false;
    }

    _unresolvedPurchase = true;
    _setState(
      _state.copyWith(
        status: VehiclePackPurchaseStatus.purchaseInProgress,
        error: null,
      ),
    );

    try {
      final didStart = await _purchaseClient.buyNonConsumable(productToBuy);
      if (!didStart) {
        _unresolvedPurchase = false;
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.error,
            error: _controllerError(
              'purchase_not_started',
              'The store did not start the purchase.',
            ),
          ),
        );
      }
      return didStart;
    } catch (error) {
      _unresolvedPurchase = false;
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('purchase_failed', '$error'),
        ),
      );
      return false;
    }
  }

  Future<void> restoreVehiclePack() {
    if (_disposed ||
        _unresolvedPurchase ||
        _state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending) {
      return Future.value();
    }
    return _restoreOperation ??= _restoreVehiclePack().whenComplete(() {
      _restoreOperation = null;
      _restoreResult = null;
    });
  }

  Future<void> _restoreVehiclePack() async {
    final result = _restoreResult = Completer<void>();
    _setState(
      _state.copyWith(status: VehiclePackPurchaseStatus.restoring, error: null),
    );
    try {
      await _purchaseClient.restorePurchases().timeout(restoreEventTimeout);
      await _purchaseUpdates;
      if (!result.isCompleted && !_disposed) {
        await result.future.timeout(restoreEventTimeout, onTimeout: () {});
      }
      await _purchaseUpdates;
      if (_state.status == VehiclePackPurchaseStatus.restoring) {
        _setState(
          _state.copyWith(
            status: _state.vehiclePackUnlocked
                ? VehiclePackPurchaseStatus.restored
                : VehiclePackPurchaseStatus.restoreNotFound,
            entitlementLoaded: true,
            error: null,
          ),
        );
      }
    } catch (error) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('restore_failed', '$error'),
        ),
      );
    }
  }

  Future<void> _handlePurchaseUpdates(List<IapPurchaseUpdate> purchases) async {
    for (final purchase in purchases) {
      if (_disposed) return;
      if (purchase.productId != VehicleUnlockCatalog.vehiclePackProductId) {
        continue;
      }

      switch (purchase.status) {
        case IapPurchaseStatus.pending:
          _unresolvedPurchase = true;
          if (_purchaseClient is IapPurchaseRecoveryClient) {
            _scheduleRetry();
          }
          _setState(
            _state.copyWith(
              status: VehiclePackPurchaseStatus.pending,
              error: null,
            ),
          );
        case IapPurchaseStatus.purchased:
          _unresolvedPurchase = false;
          await _deliverVehiclePack(
            purchase,
            source: PurchaseEntitlementSource.storePurchase,
            successStatus: VehiclePackPurchaseStatus.purchased,
          );
        case IapPurchaseStatus.restored:
          _unresolvedPurchase = false;
          await _deliverVehiclePack(
            purchase,
            source: PurchaseEntitlementSource.storeRestore,
            successStatus: VehiclePackPurchaseStatus.restored,
          );
        case IapPurchaseStatus.error:
          _unresolvedPurchase = false;
          _setState(
            _state.copyWith(
              status: VehiclePackPurchaseStatus.error,
              error:
                  purchase.error ??
                  _controllerError('purchase_error', 'The purchase failed.'),
            ),
          );
          await _completeTerminalPurchaseIfNeeded(purchase);
        case IapPurchaseStatus.canceled:
          _unresolvedPurchase = false;
          _setState(
            _state.copyWith(
              status: VehiclePackPurchaseStatus.canceled,
              error: purchase.error,
            ),
          );
          await _completeTerminalPurchaseIfNeeded(purchase);
      }
    }
  }

  Future<void> _deliverVehiclePack(
    IapPurchaseUpdate purchase, {
    required PurchaseEntitlementSource source,
    required VehiclePackPurchaseStatus successStatus,
  }) async {
    final purchaseKey = _purchaseKey(purchase);
    if (_processingPurchaseKeys.contains(purchaseKey) ||
        (_completedPurchaseKeys.contains(purchaseKey) &&
            (!purchase.pendingCompletePurchase ||
                _acknowledgedPurchaseKeys.contains(purchaseKey)))) {
      return;
    }

    _processingPurchaseKeys.add(purchaseKey);
    try {
      if (!_completedPurchaseKeys.contains(purchaseKey)) {
        late PurchaseEntitlement entitlement;
        try {
          entitlement = PurchaseEntitlement(
            vehiclePackUnlocked: true,
            updatedAt: _now(),
            source: source,
          );
          await _entitlementStore.save(entitlement);
        } catch (error) {
          _failedCompletions[purchaseKey] = purchase;
          _scheduleRetry();
          _setState(
            _state.copyWith(
              status: VehiclePackPurchaseStatus.error,
              error: _controllerError('purchase_cache_failed', '$error'),
            ),
          );
          return;
        }
        _completedPurchaseKeys.add(purchaseKey);
        _setState(
          _state.copyWith(
            entitlement: entitlement,
            entitlementLoaded: true,
            status: successStatus,
            error: null,
          ),
        );
      }
      if (purchase.pendingCompletePurchase &&
          !_acknowledgedPurchaseKeys.contains(purchaseKey)) {
        await _purchaseClient.completePurchase(purchase);
        _acknowledgedPurchaseKeys.add(purchaseKey);
      }
      _failedCompletions.remove(purchaseKey);
      _setState(_state.copyWith(status: successStatus, error: null));
    } catch (error) {
      _failedCompletions[purchaseKey] = purchase;
      _scheduleRetry();
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('purchase_ack_failed', '$error'),
        ),
      );
    } finally {
      _processingPurchaseKeys.remove(purchaseKey);
    }
  }

  Future<void> _completeTerminalPurchaseIfNeeded(
    IapPurchaseUpdate purchase,
  ) async {
    if (!purchase.pendingCompletePurchase) {
      return;
    }
    try {
      await _purchaseClient.completePurchase(purchase);
    } catch (error) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('purchase_completion_failed', '$error'),
        ),
      );
    }
  }

  String _purchaseKey(IapPurchaseUpdate purchase) {
    return [
      purchase.productId,
      purchase.purchaseId ?? '',
      purchase.transactionDate ?? '',
      purchase.status.name,
    ].join('|');
  }

  IapPurchaseError _controllerError(String code, String message) {
    return IapPurchaseError(
      source: 'timey_rider',
      code: code,
      message: message,
    );
  }

  void _setState(VehiclePackPurchaseState state) {
    if (_disposed) return;
    _state = state;
    if (const {
          VehiclePackPurchaseStatus.purchased,
          VehiclePackPurchaseStatus.restored,
          VehiclePackPurchaseStatus.error,
          VehiclePackPurchaseStatus.canceled,
        }.contains(state.status) &&
        !(_restoreResult?.isCompleted ?? true)) {
      _restoreResult!.complete();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    if (!(_restoreResult?.isCompleted ?? true)) _restoreResult!.complete();
    unawaited(_purchaseSubscription.cancel());
    super.dispose();
  }
}
