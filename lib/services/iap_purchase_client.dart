import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart'
    show SK2PurchaseDetails;

enum IapPurchaseStatus { pending, purchased, restored, error, canceled }

class IapProductDetails {
  const IapProductDetails({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.rawPrice,
    required this.currencyCode,
    required this.currencySymbol,
    this.sourceProductDetails,
  });

  final String id;
  final String title;
  final String description;
  final String price;
  final double rawPrice;
  final String currencyCode;
  final String currencySymbol;
  final Object? sourceProductDetails;
}

class IapPurchaseError {
  const IapPurchaseError({
    required this.source,
    required this.code,
    required this.message,
    this.details,
  });

  final String source;
  final String code;
  final String message;
  final Object? details;
}

class IapProductQueryResult {
  const IapProductQueryResult({
    required this.products,
    this.notFoundIds = const [],
    this.error,
  });

  final List<IapProductDetails> products;
  final List<String> notFoundIds;
  final IapPurchaseError? error;
}

class IapPurchaseUpdate {
  const IapPurchaseUpdate({
    required this.productId,
    required this.status,
    this.purchaseId,
    this.storeTransactionId,
    this.transactionDate,
    this.pendingCompletePurchase = false,
    this.isBillingFlowCancellation = false,
    this.error,
    this.sourcePurchaseDetails,
  });

  final String productId;
  final IapPurchaseStatus status;
  final String? purchaseId;

  /// Stable ID for completing this transaction, when different from purchaseId.
  final String? storeTransactionId;
  final String? transactionDate;
  final bool pendingCompletePurchase;

  /// A store sheet cancellation with no underlying transaction to identify.
  final bool isBillingFlowCancellation;
  final IapPurchaseError? error;
  final Object? sourcePurchaseDetails;
}

abstract interface class IapPurchaseClient {
  Stream<List<IapPurchaseUpdate>> get purchaseStream;

  Future<bool> isAvailable();

  Future<IapProductQueryResult> queryProducts(Set<String> productIds);

  Future<bool> buyNonConsumable(IapProductDetails product);

  Future<void> restorePurchases();

  Future<void> completePurchase(IapPurchaseUpdate purchase);
}

abstract interface class IapPurchaseRecoveryClient {
  Future<List<IapPurchaseUpdate>> queryExistingPurchases();
}

class InAppPurchaseClient
    implements IapPurchaseClient, IapPurchaseRecoveryClient {
  InAppPurchaseClient({
    InAppPurchase? inAppPurchase,
    InAppPurchaseAndroidPlatform? androidPlatform,
    InAppPurchaseAndroidPlatformAddition? androidAddition,
  }) : _inAppPurchase = inAppPurchase ?? InAppPurchase.instance,
       _androidPlatformOverride = androidPlatform,
       _androidAdditionOverride = androidAddition;

  final InAppPurchaseAndroidPlatform? _androidPlatformOverride;
  final InAppPurchaseAndroidPlatformAddition? _androidAdditionOverride;

  InAppPurchaseAndroidPlatform? get _androidPlatform {
    final platform = _androidPlatformOverride ?? InAppPurchasePlatform.instance;
    return platform is InAppPurchaseAndroidPlatform ? platform : null;
  }

  @override
  Future<List<IapPurchaseUpdate>> queryExistingPurchases() async {
    if (_androidPlatform == null) return const [];
    final addition =
        _androidAdditionOverride ??
        _inAppPurchase
            .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final response = await addition.queryPastPurchases();
    if (response.error != null) {
      throw StateError('Purchase query failed: ${response.error!.code}');
    }
    // Preserve pending status; restorePurchases marks all Android entries restored.
    return response.pastPurchases.map(_purchaseUpdateFromStore).toList();
  }

  final InAppPurchase _inAppPurchase;

  @override
  Stream<List<IapPurchaseUpdate>> get purchaseStream {
    return _inAppPurchase.purchaseStream.map(
      (purchases) => purchases.map(_purchaseUpdateFromStore).toList(),
    );
  }

  @override
  Future<bool> isAvailable() {
    return _inAppPurchase.isAvailable();
  }

  @override
  Future<IapProductQueryResult> queryProducts(Set<String> productIds) async {
    final response = await _inAppPurchase.queryProductDetails(productIds);
    return IapProductQueryResult(
      products: response.productDetails.map(_productDetailsFromStore).toList(),
      notFoundIds: List.unmodifiable(response.notFoundIDs),
      error: _errorFromStore(response.error),
    );
  }

  @override
  Future<bool> buyNonConsumable(IapProductDetails product) {
    final sourceProduct = product.sourceProductDetails;
    if (sourceProduct is! ProductDetails) {
      throw ArgumentError.value(
        product,
        'product',
        'Product was not loaded by InAppPurchaseClient.',
      );
    }

    return _inAppPurchase.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: sourceProduct),
    );
  }

  @override
  Future<void> restorePurchases() {
    return _inAppPurchase.restorePurchases();
  }

  @override
  Future<void> completePurchase(IapPurchaseUpdate purchase) async {
    final sourcePurchase = purchase.sourcePurchaseDetails;
    if (sourcePurchase is! PurchaseDetails) {
      throw ArgumentError.value(
        purchase,
        'purchase',
        'Purchase was not emitted by InAppPurchaseClient.',
      );
    }

    final androidPlatform = _androidPlatform;
    if (sourcePurchase is GooglePlayPurchaseDetails &&
        androidPlatform != null) {
      final response = await androidPlatform.completePurchase(sourcePurchase);
      if (response.responseCode != BillingResponse.ok) {
        throw StateError(
          'Purchase acknowledgement failed: ${response.responseCode.name}',
        );
      }
      return;
    }
    await _inAppPurchase.completePurchase(sourcePurchase);
  }

  IapProductDetails _productDetailsFromStore(ProductDetails product) {
    return IapProductDetails(
      id: product.id,
      title: product.title,
      description: product.description,
      price: product.price,
      rawPrice: product.rawPrice,
      currencyCode: product.currencyCode,
      currencySymbol: product.currencySymbol,
      sourceProductDetails: product,
    );
  }

  IapPurchaseUpdate _purchaseUpdateFromStore(PurchaseDetails purchase) {
    final error = _errorFromStore(purchase.error);
    return IapPurchaseUpdate(
      productId: purchase.productID,
      status:
          purchase is GooglePlayPurchaseDetails &&
              purchase.billingClientPurchase.purchaseState ==
                  PurchaseStateWrapper.pending
          ? IapPurchaseStatus.pending
          : _purchaseStatusFromStore(purchase.status, error),
      purchaseId: purchase.purchaseID,
      storeTransactionId: purchase is GooglePlayPurchaseDetails
          ? purchase.billingClientPurchase.purchaseToken
          : purchase.purchaseID,
      transactionDate: purchase.transactionDate,
      pendingCompletePurchase: purchase.pendingCompletePurchase,
      isBillingFlowCancellation:
          purchase.status == PurchaseStatus.canceled &&
          (purchase.purchaseID ?? '').isEmpty &&
          (purchase is SK2PurchaseDetails ||
              (purchase.productID.isEmpty &&
                  error?.source == kIAPSource &&
                  error?.message == BillingResponse.userCanceled.toString())),
      error: error,
      sourcePurchaseDetails: purchase,
    );
  }

  IapPurchaseStatus _purchaseStatusFromStore(
    PurchaseStatus status,
    IapPurchaseError? error,
  ) {
    return switch (status) {
      PurchaseStatus.pending => IapPurchaseStatus.pending,
      PurchaseStatus.purchased => IapPurchaseStatus.purchased,
      PurchaseStatus.restored => IapPurchaseStatus.restored,
      PurchaseStatus.canceled => IapPurchaseStatus.canceled,
      PurchaseStatus.error =>
        _isCancellationError(error)
            ? IapPurchaseStatus.canceled
            : IapPurchaseStatus.error,
    };
  }

  IapPurchaseError? _errorFromStore(IAPError? error) {
    if (error == null) {
      return null;
    }
    return IapPurchaseError(
      source: error.source,
      code: error.code,
      message: error.message,
      details: error.details,
    );
  }

  bool _isCancellationError(IapPurchaseError? error) {
    if (error == null) {
      return false;
    }
    final normalized = '${error.code} ${error.message} ${error.details}'
        .toLowerCase();
    return normalized.contains('cancel');
  }
}
