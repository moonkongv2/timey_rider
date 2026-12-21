import 'package:flutter/material.dart';
import '../../l10n/app_texts.dart';
import '../../l10n/text_sets.dart';
import '../../services/vehicle_pack_purchase_controller.dart';

/// Ownership and the latest store operation are independent (an owned pack may have an ack error).
class SharedPurchaseStatus extends StatelessWidget {
  const SharedPurchaseStatus({super.key, required this.state, this.style});
  final VehiclePackPurchaseState state;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).purchase;
    final message =
        vehiclePackOperationMessage(texts, state) ??
        switch (state.ownership) {
          VehiclePackOwnership.loading =>
            texts.vehiclePackPurchaseLoadingMessage,
          VehiclePackOwnership.owned => texts.vehiclePackPurchasedMessage,
          VehiclePackOwnership.notOwned => texts.vehiclePackPurchaseSubtitle,
          VehiclePackOwnership.error => texts.vehiclePackErrorMessage,
        };
    return Text(
      message,
      key: const ValueKey('sharedPurchaseStatus'),
      style: style,
    );
  }
}

String? vehiclePackOperationMessage(
  PurchaseTextSet texts,
  VehiclePackPurchaseState state,
) {
  if (state.error?.code == 'restore_failed') {
    return texts.vehiclePackRestoreFailedMessage;
  }
  if (state.error?.code == 'purchase_cache_failed') {
    return texts.vehiclePackDeliveryRetryMessage;
  }
  if (state.vehiclePackUnlocked &&
      state.completionError?.code == 'purchase_ack_failed' &&
      state.status != VehiclePackPurchaseStatus.restoring &&
      state.status != VehiclePackPurchaseStatus.restoreUnconfirmed) {
    return texts.vehiclePackCompletionRetryMessage;
  }
  return switch (state.status) {
    VehiclePackPurchaseStatus.loadingProduct =>
      texts.vehiclePackPurchaseLoadingMessage,
    VehiclePackPurchaseStatus.restoring => texts.vehiclePackRestoringMessage,
    VehiclePackPurchaseStatus.restored => texts.vehiclePackRestoredMessage,
    VehiclePackPurchaseStatus.restoreUnconfirmed =>
      texts.vehiclePackRestoreUnconfirmedMessage,
    VehiclePackPurchaseStatus.pending => texts.vehiclePackPendingMessage,
    VehiclePackPurchaseStatus.purchaseUnconfirmed =>
      texts.vehiclePackPurchaseUnconfirmedMessage,
    VehiclePackPurchaseStatus.purchaseInProgress =>
      texts.vehiclePackPurchaseInProgressMessage,
    VehiclePackPurchaseStatus.error =>
      state.vehiclePackUnlocked ? null : texts.vehiclePackErrorMessage,
    VehiclePackPurchaseStatus.productUnavailable =>
      texts.vehiclePackPurchaseUnavailableMessage,
    VehiclePackPurchaseStatus.restoreNotFound =>
      texts.vehiclePackRestoreNotFoundMessage,
    VehiclePackPurchaseStatus.canceled => texts.vehiclePackCanceledMessage,
    VehiclePackPurchaseStatus.idle ||
    VehiclePackPurchaseStatus.purchased => null,
  };
}

String vehiclePackRestoreMessage(
  PurchaseTextSet texts,
  VehiclePackRestoreResult result,
) => switch (result) {
  VehiclePackRestoreResult.restored => texts.vehiclePackRestoredMessage,
  VehiclePackRestoreResult.notFound => texts.vehiclePackRestoreNotFoundMessage,
  VehiclePackRestoreResult.unconfirmed =>
    texts.vehiclePackRestoreUnconfirmedMessage,
  VehiclePackRestoreResult.failed => texts.vehiclePackRestoreFailedMessage,
};
