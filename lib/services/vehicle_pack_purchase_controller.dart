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
  purchaseUnconfirmed,
  restoring,
  restoreNotFound,
  restoreUnconfirmed,
  purchased,
  restored,
  canceled,
  error,
}

enum VehiclePackOwnership { loading, owned, notOwned, error }

const Object _unset = Object();

enum _PurchaseUpdateSource { stream, recovery, retry }

class _BuyAttempt {
  _BuyAttempt(this.startedAt);

  final DateTime startedAt;
  final Set<String> previousTransactions = {};
  final Map<String, IapPurchaseUpdate> settledBeforeStreamPending = {};

  bool canBindPending(
    String key,
    IapPurchaseUpdate purchase, {
    required bool earlierQuery,
  }) {
    // Play supplies Unix milliseconds for its purchase time. Never attach a
    // known older transaction or the result of a pre-launch inventory query.
    final millis = int.tryParse(purchase.transactionDate ?? '');
    if (earlierQuery ||
        (millis != null && millis < startedAt.millisecondsSinceEpoch)) {
      previousTransactions.add(key);
    }
    return !previousTransactions.contains(key);
  }
}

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
    this.restoreInvocationTimeout = const Duration(seconds: 60),
    this.restoreEventTimeout = const Duration(seconds: 3),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _purchaseSubscription = _purchaseClient.purchaseStream.listen((purchases) {
      if (_restoreResult != null) {
        _restoreSawEmptyBatch |= purchases.isEmpty;
        _restoreSawPackUpdate |= purchases.any(
          (purchase) =>
              purchase.productId == VehicleUnlockCatalog.vehiclePackProductId,
        );
      }
      unawaited(
        _queuePurchaseWork(
          () => _handlePurchaseUpdates(purchases, _PurchaseUpdateSource.stream),
        ),
      );
    }, onError: _handleStreamError);
  }

  final IapPurchaseClient _purchaseClient;
  final PurchaseEntitlementStore _entitlementStore;
  final Duration restoreInvocationTimeout;
  final Duration restoreEventTimeout;
  final DateTime Function() _now;
  late final StreamSubscription<List<IapPurchaseUpdate>> _purchaseSubscription;
  Future<void> _purchaseUpdates = Future.value();
  Future<void>? _recoveryOperation;
  Future<IapProductDetails?>? _productOperation;
  Future<bool>? _buyOperation;
  Future<void>? _restoreOperation;
  Future<void>? _nativeRestoreOperation;
  Completer<void>? _restoreResult;
  bool _restoreSawEmptyBatch = false;
  bool _restoreSawPackUpdate = false;
  bool _restoreStreamInterrupted = false;
  final Map<String, IapPurchaseUpdate> _failedCompletions = {};
  Timer? _retryTimer;
  bool _disposed = false;
  bool _unkeyedStorePending = false;
  bool _purchaseNeedsConfirmation = false;
  final Set<String> _pendingPurchaseKeys = {};
  _BuyAttempt? _buyAttempt;
  final Set<String> _terminalPurchaseKeys = {};
  final Set<String> _completedPurchaseKeys = {};
  final Set<String> _acknowledgedPurchaseKeys = {};
  final Set<String> _processingPurchaseKeys = {};

  VehiclePackPurchaseState _state = const VehiclePackPurchaseState.initial();

  VehiclePackPurchaseState get state => _state;

  /// Drains already queued deliveries before the root closes its database.
  Future<void> get pendingUpdates => _purchaseUpdates;
  bool get isRestoreRunning =>
      _restoreOperation != null || _nativeRestoreOperation != null;
  bool get _awaitingPurchase =>
      _buyAttempt != null ||
      _unkeyedStorePending ||
      _pendingPurchaseKeys.isNotEmpty;
  bool get hasUnresolvedPurchase =>
      _awaitingPurchase ||
      _failedCompletions.isNotEmpty ||
      _processingPurchaseKeys.isNotEmpty;

  void _handleStreamError(Object error) {
    if (_disposed) return;
    debugPrint('Purchase stream interrupted (${error.runtimeType})');
    _restoreStreamInterrupted = _restoreResult != null;
    _purchaseNeedsConfirmation = true;
    if (_buyOperation == null) _showUnconfirmedPurchase();
    _scheduleRetry();
  }

  void _showUnconfirmedPurchase() {
    if (_awaitingPurchase &&
        (_state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
            (_state.status == VehiclePackPurchaseStatus.pending &&
                _pendingPurchaseKeys.isEmpty &&
                _buyAttempt != null))) {
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.purchaseUnconfirmed,
          error: null,
        ),
      );
    }
  }

  Future<void> _queuePurchaseWork(Future<void> Function() operation) {
    return _purchaseUpdates = _purchaseUpdates
        .then((_) => operation())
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
      await _queuePurchaseWork(
        () => _handlePurchaseUpdates(
          _failedCompletions.values.toList(),
          _PurchaseUpdateSource.retry,
        ),
      );
      if (_disposed) return;
      final client = _purchaseClient;
      if (client is IapPurchaseRecoveryClient) {
        final queryAttempt = _buyAttempt;
        final purchases = await (client as IapPurchaseRecoveryClient)
            .queryExistingPurchases();
        if (_disposed) return;
        await _queuePurchaseWork(
          () => _handlePurchaseUpdates(
            purchases,
            _PurchaseUpdateSource.recovery,
            queryAttempt: queryAttempt,
          ),
        );
      }
    } catch (error) {
      // A background query failure says nothing about ownership or the transaction.
      debugPrint('Unable to recover purchases: $error');
      _scheduleRetry();
    }
    if (_failedCompletions.isNotEmpty || _awaitingPurchase) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_disposed || (_retryTimer?.isActive ?? false)) return;
    if (_failedCompletions.isEmpty &&
        _purchaseClient is! IapPurchaseRecoveryClient) {
      return;
    }
    _retryTimer = Timer(
      const Duration(seconds: 30),
      () => unawaited(recoverPurchases()),
    );
  }

  Future<IapProductDetails?> loadVehiclePackProduct() {
    if (_disposed) return Future.value(null);
    if (_state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending ||
        _state.status == VehiclePackPurchaseStatus.purchaseUnconfirmed ||
        isRestoreRunning) {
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
        isRestoreRunning ||
        hasUnresolvedPurchase ||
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

    _buyAttempt = _BuyAttempt(_now());
    _purchaseNeedsConfirmation = false;
    _setState(
      _state.copyWith(
        status: VehiclePackPurchaseStatus.purchaseInProgress,
        error: null,
      ),
    );

    try {
      final didStart = await _purchaseClient.buyNonConsumable(productToBuy);
      if (!didStart && _buyAttempt != null) {
        _buyAttempt = null;
        if (_pendingPurchaseKeys.isEmpty && _failedCompletions.isEmpty) {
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
      } else if (_purchaseNeedsConfirmation) {
        _showUnconfirmedPurchase();
      }
      return didStart;
    } catch (error) {
      debugPrint('Native purchase invocation failed (${error.runtimeType})');
      _showUnconfirmedPurchase();
      _scheduleRetry();
      return false;
    }
  }

  Future<void> restoreVehiclePack() {
    if (_disposed ||
        _awaitingPurchase ||
        _buyOperation != null ||
        _state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending) {
      return Future.value();
    }
    final restoring = _restoreOperation;
    if (restoring != null) return restoring;
    if (_nativeRestoreOperation != null) return Future.value();
    return _restoreOperation = Future<void>.microtask(_restoreVehiclePack)
        .whenComplete(() {
          _restoreOperation = null;
          _restoreResult = null;
          if (!_disposed) notifyListeners();
        });
  }

  Future<void> _restoreVehiclePack() async {
    if (_disposed) return;
    final result = _restoreResult = Completer<void>();
    _restoreSawEmptyBatch = false;
    _restoreSawPackUpdate = false;
    _restoreStreamInterrupted = false;
    _setState(
      _state.copyWith(status: VehiclePackPurchaseStatus.restoring, error: null),
    );
    try {
      // A timeout ends the UI wait. It cannot cancel StoreKit's native request.
      final invocation = _nativeRestoreOperation =
          Future<void>.sync(_purchaseClient.restorePurchases).whenComplete(() {
            _nativeRestoreOperation = null;
            if (!_disposed && _restoreOperation == null) notifyListeners();
          });
      await invocation.timeout(restoreInvocationTimeout);
      if (!result.isCompleted && !_disposed) {
        await result.future.timeout(restoreEventTimeout, onTimeout: () {});
      }
      if (_state.status == VehiclePackPurchaseStatus.restoring) {
        final storeReportedEmpty =
            _restoreSawEmptyBatch &&
            !_restoreSawPackUpdate &&
            !_restoreStreamInterrupted;
        _setState(
          _state.copyWith(
            status: storeReportedEmpty
                ? (_state.vehiclePackUnlocked
                      ? VehiclePackPurchaseStatus.idle
                      : VehiclePackPurchaseStatus.restoreNotFound)
                : VehiclePackPurchaseStatus.restoreUnconfirmed,
            entitlementLoaded: _state.entitlementLoaded || storeReportedEmpty,
          ),
        );
      }
    } on TimeoutException {
      if (_state.status == VehiclePackPurchaseStatus.restoring) {
        _setState(
          _state.copyWith(status: VehiclePackPurchaseStatus.restoreUnconfirmed),
        );
      }
    } catch (error) {
      if (_state.status == VehiclePackPurchaseStatus.restoring) {
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.error,
            error: _controllerError('restore_failed', '$error'),
          ),
        );
      }
    }
  }

  Future<void> _handlePurchaseUpdates(
    List<IapPurchaseUpdate> purchases,
    _PurchaseUpdateSource source, {
    _BuyAttempt? queryAttempt,
  }) async {
    for (final purchase in purchases) {
      if (_disposed) return;
      // Play's sheet cancellation has no product or transaction ID.
      final cancelsLocalFlow =
          source == _PurchaseUpdateSource.stream &&
          _buyAttempt != null &&
          purchase.isBillingFlowCancellation &&
          (purchase.productId.isEmpty ||
              purchase.productId == VehicleUnlockCatalog.vehiclePackProductId);
      if (purchase.productId != VehicleUnlockCatalog.vehiclePackProductId &&
          !cancelsLocalFlow) {
        continue;
      }

      switch (purchase.status) {
        case IapPurchaseStatus.pending:
          final transaction = _transactionKey(purchase);
          if (transaction != null) {
            final attempt = _buyAttempt;
            final canBind =
                attempt == null ||
                attempt.canBindPending(
                  transaction,
                  purchase,
                  earlierQuery:
                      source == _PurchaseUpdateSource.recovery &&
                      !identical(queryAttempt, attempt),
                );
            if (_terminalPurchaseKeys.contains(transaction)) {
              // Recovery may observe pending before the stream delivers its events
              // in reverse order. Bind only a pending seen in this buy attempt.
              if (canBind &&
                  source == _PurchaseUpdateSource.stream &&
                  _buyAttempt != null) {
                final settled = attempt?.settledBeforeStreamPending.remove(
                  transaction,
                );
                if (settled != null) {
                  _buyAttempt = null;
                  if (_pendingPurchaseKeys.isEmpty &&
                      _failedCompletions.isEmpty) {
                    _showTerminalResult(settled);
                  }
                }
              }
              continue;
            }
            _pendingPurchaseKeys.add(transaction);
            if (canBind && source == _PurchaseUpdateSource.stream) {
              _buyAttempt = null;
              _unkeyedStorePending = false;
            }
          } else {
            _unkeyedStorePending = true;
            if (source == _PurchaseUpdateSource.stream) _buyAttempt = null;
          }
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
          if (source != _PurchaseUpdateSource.retry) {
            _resolveTransaction(purchase);
          }
          await _deliverVehiclePack(
            purchase,
            source: PurchaseEntitlementSource.storePurchase,
            successStatus: VehiclePackPurchaseStatus.purchased,
          );
        case IapPurchaseStatus.restored:
          if (source != _PurchaseUpdateSource.retry) {
            _resolveTransaction(purchase);
          }
          await _deliverVehiclePack(
            purchase,
            source: PurchaseEntitlementSource.storeRestore,
            successStatus: VehiclePackPurchaseStatus.restored,
          );
        case IapPurchaseStatus.error:
        case IapPurchaseStatus.canceled:
          if (source == _PurchaseUpdateSource.recovery) continue;
          final resolved =
              source == _PurchaseUpdateSource.stream &&
              _resolveTransaction(purchase, cancelsLocalFlow: cancelsLocalFlow);
          final wasRetrying = _failedCompletions.containsKey(
            _purchaseKey(purchase),
          );
          final completed = await _completeTerminalPurchaseIfNeeded(purchase);
          final recoveredFailure =
              wasRetrying &&
              !_awaitingPurchase &&
              _failedCompletions.isEmpty &&
              _state.error?.code == 'purchase_completion_failed';
          if (completed && (resolved || recoveredFailure)) {
            _showTerminalResult(purchase);
          } else if (completed && wasRetrying && !_disposed) {
            // A product reload can replace the displayed error while the ack is
            // outstanding. The purchase guard still changed on success.
            notifyListeners();
          }
      }
      if (source == _PurchaseUpdateSource.stream) _completeRestoreWait();
    }
  }

  void _showTerminalResult(IapPurchaseUpdate purchase) {
    final canceled = purchase.status == IapPurchaseStatus.canceled;
    _setState(
      _state.copyWith(
        status: canceled
            ? VehiclePackPurchaseStatus.canceled
            : VehiclePackPurchaseStatus.error,
        error:
            purchase.error ??
            (canceled
                ? null
                : _controllerError('purchase_error', 'The purchase failed.')),
      ),
    );
  }

  bool _resolveTransaction(
    IapPurchaseUpdate purchase, {
    bool cancelsLocalFlow = false,
  }) {
    final transaction = _transactionKey(purchase);
    final grantsPack =
        purchase.status == IapPurchaseStatus.purchased ||
        purchase.status == IapPurchaseStatus.restored;
    if (transaction != null) {
      if (!_terminalPurchaseKeys.add(transaction) && !grantsPack) return false;
      final wasPending = _pendingPurchaseKeys.remove(transaction);
      if (wasPending && _buyAttempt != null && !grantsPack) {
        _buyAttempt?.settledBeforeStreamPending[transaction] = purchase;
      }
    }
    if ((_buyAttempt != null || _unkeyedStorePending) &&
        !grantsPack &&
        !cancelsLocalFlow) {
      // Settle this store transaction independently of the unidentified buy.
      _purchaseNeedsConfirmation = true;
      if (_buyOperation == null) _showUnconfirmedPurchase();
      _scheduleRetry();
      return false;
    }
    if (grantsPack || cancelsLocalFlow) {
      _buyAttempt = null;
      if (grantsPack) _unkeyedStorePending = false;
    }
    return !_awaitingPurchase;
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
      final waitingForRestore =
          _state.status == VehiclePackPurchaseStatus.restoring ||
          (_state.status == VehiclePackPurchaseStatus.restoreUnconfirmed &&
              purchase.status == IapPurchaseStatus.restored);
      if (waitingForRestore && !_failedCompletions.containsKey(purchaseKey)) {
        _setState(_state.copyWith(status: successStatus));
      }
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
            status: _awaitingPurchase ? _state.status : successStatus,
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
      _setState(
        _state.copyWith(
          status: _awaitingPurchase ? _state.status : successStatus,
          error: null,
        ),
      );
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

  Future<bool> _completeTerminalPurchaseIfNeeded(
    IapPurchaseUpdate purchase,
  ) async {
    final key = _purchaseKey(purchase);
    if (!purchase.pendingCompletePurchase ||
        _acknowledgedPurchaseKeys.contains(key)) {
      return true;
    }
    _processingPurchaseKeys.add(key);
    try {
      await _purchaseClient.completePurchase(purchase);
      _acknowledgedPurchaseKeys.add(key);
      _failedCompletions.remove(key);
      return true;
    } catch (error) {
      _failedCompletions[key] = purchase;
      _scheduleRetry();
      _setState(
        _state.copyWith(
          status: VehiclePackPurchaseStatus.error,
          error: _controllerError('purchase_completion_failed', '$error'),
        ),
      );
      return false;
    } finally {
      _processingPurchaseKeys.remove(key);
    }
  }

  String? _transactionKey(IapPurchaseUpdate purchase) {
    final id = purchase.storeTransactionId ?? purchase.purchaseId;
    return id == null || id.isEmpty ? null : '${purchase.productId}|$id';
  }

  String _purchaseKey(IapPurchaseUpdate purchase) {
    return _transactionKey(purchase) ??
        [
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
    notifyListeners();
  }

  void _completeRestoreWait() {
    if (!(_restoreResult?.isCompleted ?? true)) _restoreResult!.complete();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _completeRestoreWait();
    unawaited(_purchaseSubscription.cancel());
    super.dispose();
  }
}
