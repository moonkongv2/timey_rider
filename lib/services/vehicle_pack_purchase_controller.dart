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

enum VehiclePackRestoreResult { restored, notFound, unconfirmed, failed }

const Object _unset = Object();
const bool _sandboxIapDiagnostics = bool.fromEnvironment(
  'IAP_SANDBOX_DIAGNOSTICS',
);

enum _PurchaseUpdateSource { stream, recovery, retry }

class _RestoreAttempt {
  final firstDelivery = Completer<void>();
  VehiclePackRestoreResult result = VehiclePackRestoreResult.unconfirmed;
  IapPurchaseUpdate? failedDelivery;
}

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
    this.completionError,
    this.completing = false,
    this.entitlementLoadFailed = false,
    this.notFoundIds = const [],
    this.storeAvailable = true,
    this.entitlementLoaded = false,
  });

  const VehiclePackPurchaseState.initial()
    : entitlement = const PurchaseEntitlement.locked(),
      status = VehiclePackPurchaseStatus.idle,
      product = null,
      error = null,
      completionError = null,
      completing = false,
      entitlementLoadFailed = false,
      notFoundIds = const [],
      storeAvailable = true,
      entitlementLoaded = false;

  final PurchaseEntitlement entitlement;
  final VehiclePackPurchaseStatus status;
  final IapProductDetails? product;
  final IapPurchaseError? error;
  // Completion can be retried even after a successful purchase or restore.
  final IapPurchaseError? completionError;
  final bool completing;
  final bool entitlementLoadFailed;
  final List<String> notFoundIds;
  final bool storeAvailable;
  final bool entitlementLoaded;

  bool get vehiclePackUnlocked => entitlement.vehiclePackUnlocked;
  VehiclePackOwnership get ownership {
    if (vehiclePackUnlocked) return VehiclePackOwnership.owned;
    if (entitlementLoadFailed) return VehiclePackOwnership.error;
    return entitlementLoaded
        ? VehiclePackOwnership.notOwned
        : VehiclePackOwnership.loading;
  }

  VehiclePackPurchaseState copyWith({
    PurchaseEntitlement? entitlement,
    VehiclePackPurchaseStatus? status,
    Object? product = _unset,
    Object? error = _unset,
    Object? completionError = _unset,
    bool? completing,
    bool? entitlementLoadFailed,
    List<String>? notFoundIds,
    bool? storeAvailable,
    bool? entitlementLoaded,
  }) {
    return VehiclePackPurchaseState(
      entitlement: entitlement ?? this.entitlement,
      status: status ?? this.status,
      product: product == _unset ? this.product : product as IapProductDetails?,
      error: error == _unset ? this.error : error as IapPurchaseError?,
      completionError: completionError == _unset
          ? this.completionError
          : completionError as IapPurchaseError?,
      completing: completing ?? this.completing,
      entitlementLoadFailed:
          entitlementLoadFailed ?? this.entitlementLoadFailed,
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
      final restore = _restoreAttempt;
      if (restore != null) {
        _restoreSawEmptyBatch |= purchases.isEmpty;
        _restoreSawPackUpdate |= purchases.any(
          (purchase) =>
              purchase.productId == VehicleUnlockCatalog.vehiclePackProductId,
        );
      }
      unawaited(
        _queuePurchaseWork(
          () => _handlePurchaseUpdates(
            purchases,
            _PurchaseUpdateSource.stream,
            restore: restore,
          ),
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
  Future<VehiclePackRestoreResult>? _restoreOperation;
  Future<void>? _nativeRestoreOperation;
  _RestoreAttempt? _restoreAttempt;
  bool _restoreSawEmptyBatch = false;
  bool _restoreSawPackUpdate = false;
  bool _restoreStreamInterrupted = false;
  final Map<String, IapPurchaseUpdate> _failedDeliveries = {};
  final Map<String, ({IapPurchaseUpdate update, IapPurchaseError error})>
  _failedCompletions = {};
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
      blocksNewPurchase || _failedCompletions.isNotEmpty;

  // Cleanup of a closed, canceled transaction is not an open order.
  bool get blocksNewPurchase =>
      _awaitingPurchase ||
      _failedDeliveries.isNotEmpty ||
      _processingPurchaseKeys.isNotEmpty;

  void _handleStreamError(Object error) {
    if (_disposed) return;
    debugPrint('Purchase stream interrupted (${error.runtimeType})');
    _restoreStreamInterrupted = _restoreAttempt != null;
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
          entitlementLoadFailed: false,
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
          entitlementLoadFailed: true,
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
        () => _handlePurchaseUpdates([
          ..._failedDeliveries.values,
          for (final failure in _failedCompletions.values) failure.update,
        ], _PurchaseUpdateSource.retry),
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
    if (_failedDeliveries.isNotEmpty ||
        _failedCompletions.isNotEmpty ||
        _awaitingPurchase) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_disposed || (_retryTimer?.isActive ?? false)) return;
    if (_failedDeliveries.isEmpty &&
        _failedCompletions.isEmpty &&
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
        blocksNewPurchase ||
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
        if (!_awaitingPurchase && _failedDeliveries.isEmpty) {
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

  Future<VehiclePackRestoreResult> restoreVehiclePack() {
    final restoring = _restoreOperation;
    if (restoring != null) return restoring;
    if (_disposed ||
        _awaitingPurchase ||
        _buyOperation != null ||
        _nativeRestoreOperation != null ||
        _state.status == VehiclePackPurchaseStatus.purchaseInProgress ||
        _state.status == VehiclePackPurchaseStatus.pending) {
      return Future.value(VehiclePackRestoreResult.unconfirmed);
    }
    return _restoreOperation = Future.microtask(_restoreVehiclePack)
        .whenComplete(() {
          _restoreOperation = null;
          _restoreAttempt = null;
          if (!_disposed) notifyListeners();
        });
  }

  Future<VehiclePackRestoreResult> _restoreVehiclePack() async {
    if (_disposed) return VehiclePackRestoreResult.unconfirmed;
    final attempt = _restoreAttempt = _RestoreAttempt();
    _restoreSawEmptyBatch = false;
    _restoreSawPackUpdate = false;
    _restoreStreamInterrupted = false;
    _setState(
      _state.copyWith(status: VehiclePackPurchaseStatus.restoring, error: null),
    );
    var outcome = VehiclePackRestoreResult.unconfirmed;
    try {
      // A timeout ends the UI wait. It cannot cancel StoreKit's native request.
      final invocation = _nativeRestoreOperation =
          Future<void>.sync(_purchaseClient.restorePurchases).whenComplete(() {
            _nativeRestoreOperation = null;
            if (!_disposed && _restoreOperation == null) notifyListeners();
          });
      await invocation.timeout(restoreInvocationTimeout);
      await attempt.firstDelivery.future.timeout(
        restoreEventTimeout,
        onTimeout: () {},
      );
      outcome = attempt.result;
      if (outcome == VehiclePackRestoreResult.unconfirmed &&
          _restoreSawEmptyBatch &&
          !_restoreSawPackUpdate &&
          !_restoreStreamInterrupted) {
        outcome = VehiclePackRestoreResult.notFound;
      }
    } on TimeoutException {
      // No conclusive result. Keep the native invocation guard.
    } catch (_) {
      outcome = VehiclePackRestoreResult.failed;
    }
    if (_state.status == VehiclePackPurchaseStatus.restoring) {
      _setState(
        _state.copyWith(
          status: switch (outcome) {
            VehiclePackRestoreResult.restored =>
              VehiclePackPurchaseStatus.restored,
            VehiclePackRestoreResult.failed => VehiclePackPurchaseStatus.error,
            VehiclePackRestoreResult.unconfirmed =>
              VehiclePackPurchaseStatus.restoreUnconfirmed,
            VehiclePackRestoreResult.notFound =>
              _state.vehiclePackUnlocked
                  ? VehiclePackPurchaseStatus.idle
                  : VehiclePackPurchaseStatus.restoreNotFound,
          },
          error: outcome == VehiclePackRestoreResult.failed
              ? _controllerError(
                  'restore_failed',
                  'The store could not restore purchases.',
                )
              : null,
          entitlementLoaded:
              _state.entitlementLoaded ||
              outcome == VehiclePackRestoreResult.notFound,
        ),
      );
    }
    if (_sandboxIapDiagnostics) {
      debugPrintSynchronously('TimeyIAP restore result=${outcome.name}');
    }
    return outcome;
  }

  Future<void> _handlePurchaseUpdates(
    List<IapPurchaseUpdate> purchases,
    _PurchaseUpdateSource source, {
    _BuyAttempt? queryAttempt,
    _RestoreAttempt? restore,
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

      if (_sandboxIapDiagnostics) {
        debugPrintSynchronously(
          'TimeyIAP update status=${purchase.status.name} source=${source.name} '
          'needsCompletion=${purchase.pendingCompletePurchase}',
        );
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
                  if (!_awaitingPurchase && _failedDeliveries.isEmpty) {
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
        case IapPurchaseStatus.restored:
          final restored = purchase.status == IapPurchaseStatus.restored;
          final key = _purchaseKey(purchase);
          if (source != _PurchaseUpdateSource.retry &&
              !_completedPurchaseKeys.contains(key)) {
            _resolveTransaction(purchase);
          }
          // A restore can arrive while delivery is waiting for storage.
          // Preserve the original store object that still requires finish.
          final previous = _failedDeliveries[key];
          final hasStableTransaction =
              _transactionKey(purchase) != null &&
              (purchase.storeTransactionId ?? purchase.purchaseId) != '0';
          final delivery =
              !purchase.pendingCompletePurchase &&
                  previous != null &&
                  previous.pendingCompletePurchase &&
                  hasStableTransaction
              ? previous
              : purchase;
          final attempt = source == _PurchaseUpdateSource.stream
              ? restore
              : _restoreAttempt;
          final delivered = await _deliverVehiclePack(delivery, source);
          if (attempt != null && identical(attempt, _restoreAttempt)) {
            final failedDelivery = attempt.failedDelivery;
            // Only an event received for this restore can supply its first result.
            if (restored &&
                restore != null &&
                !attempt.firstDelivery.isCompleted) {
              attempt.result = delivered
                  ? VehiclePackRestoreResult.restored
                  : VehiclePackRestoreResult.failed;
              attempt.failedDelivery = delivered ? null : delivery;
              attempt.firstDelivery.complete();
            } else if (delivered &&
                failedDelivery != null &&
                (identical(delivery, failedDelivery) ||
                    (hasStableTransaction &&
                        _purchaseKey(failedDelivery) == key))) {
              attempt.result = VehiclePackRestoreResult.restored;
              attempt.failedDelivery = null;
            }
          }
          if (delivered) {
            await _completeIfNeeded(delivery, terminal: false);
          }
        case IapPurchaseStatus.error:
        case IapPurchaseStatus.canceled:
          if (source == _PurchaseUpdateSource.recovery) continue;
          final key = _purchaseKey(purchase);
          if (_failedDeliveries.containsKey(key) ||
              _completedPurchaseKeys.contains(key)) {
            // A stale terminal event must not finish an undelivered purchase
            // or replace a pending purchase acknowledgement with cleanup.
            continue;
          }
          if (source == _PurchaseUpdateSource.stream &&
              _resolveTransaction(
                purchase,
                cancelsLocalFlow: cancelsLocalFlow,
              )) {
            _showTerminalResult(purchase);
          }
          await _completeIfNeeded(purchase, terminal: true);
      }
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

  Future<bool> _deliverVehiclePack(
    IapPurchaseUpdate purchase,
    _PurchaseUpdateSource source,
  ) async {
    final key = _purchaseKey(purchase);
    final restored = purchase.status == IapPurchaseStatus.restored;
    if (!_completedPurchaseKeys.contains(key)) {
      late final PurchaseEntitlement entitlement;
      _processingPurchaseKeys.add(key);
      try {
        entitlement = PurchaseEntitlement(
          vehiclePackUnlocked: true,
          updatedAt: _now(),
          source: restored
              ? PurchaseEntitlementSource.storeRestore
              : PurchaseEntitlementSource.storePurchase,
        );
        await _entitlementStore.save(entitlement);
        if (_sandboxIapDiagnostics) {
          debugPrintSynchronously(
            'TimeyIAP entitlement saved source=${entitlement.source.name}',
          );
        }
      } catch (error) {
        if (_sandboxIapDiagnostics) {
          debugPrintSynchronously('TimeyIAP entitlement save failed');
        }
        _failedDeliveries[key] = purchase;
        _scheduleRetry();
        _setState(
          _state.copyWith(
            status: VehiclePackPurchaseStatus.error,
            error: _controllerError('purchase_cache_failed', '$error'),
          ),
        );
        return false;
      } finally {
        _processingPurchaseKeys.remove(key);
      }
      _failedDeliveries.remove(key);
      _completedPurchaseKeys.add(key);
      final retainOperation =
          _awaitingPurchase ||
          _state.status == VehiclePackPurchaseStatus.restoring;
      _setState(
        _state.copyWith(
          entitlement: entitlement,
          entitlementLoaded: true,
          entitlementLoadFailed: false,
          status: retainOperation
              ? _state.status
              : restored
              ? VehiclePackPurchaseStatus.restored
              : VehiclePackPurchaseStatus.purchased,
          error: retainOperation ? _state.error : null,
        ),
      );
    } else if (source == _PurchaseUpdateSource.stream &&
        restored &&
        _state.status == VehiclePackPurchaseStatus.restoreUnconfirmed) {
      _setState(_state.copyWith(status: VehiclePackPurchaseStatus.restored));
    }
    return true;
  }

  Future<void> _completeIfNeeded(
    IapPurchaseUpdate purchase, {
    required bool terminal,
  }) async {
    final key = _purchaseKey(purchase);
    if (!purchase.pendingCompletePurchase ||
        _acknowledgedPurchaseKeys.contains(key) ||
        !_processingPurchaseKeys.add(key)) {
      return;
    }
    _setState(_state.copyWith(completing: true));
    try {
      await _purchaseClient.completePurchase(purchase);
      if (_sandboxIapDiagnostics) {
        debugPrintSynchronously(
          'TimeyIAP completion succeeded status=${purchase.status.name}',
        );
      }
      _acknowledgedPurchaseKeys.add(key);
      _failedCompletions.remove(key);
    } catch (error) {
      if (_sandboxIapDiagnostics) {
        debugPrintSynchronously(
          'TimeyIAP completion failed status=${purchase.status.name}',
        );
      }
      _failedCompletions[key] = (
        update: purchase,
        error: _controllerError(
          terminal ? 'purchase_completion_failed' : 'purchase_ack_failed',
          '$error',
        ),
      );
      _scheduleRetry();
    } finally {
      _processingPurchaseKeys.remove(key);
      // A completion response must never replace a newer order or restore result.
      final failures = _failedCompletions.values;
      _setState(
        _state.copyWith(
          completing: false,
          completionError: failures.isEmpty
              ? null
              : failures
                    .firstWhere(
                      (failure) => failure.error.code == 'purchase_ack_failed',
                      orElse: () => failures.first,
                    )
                    .error,
        ),
      );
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
    final firstDelivery = _restoreAttempt?.firstDelivery;
    if (firstDelivery != null && !firstDelivery.isCompleted) {
      firstDelivery.complete();
    }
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
