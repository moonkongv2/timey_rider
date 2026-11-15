import 'package:flutter/material.dart';
import '../../l10n/app_texts.dart';
import '../../services/vehicle_pack_purchase_controller.dart';

/// Ownership and the latest store operation are independent (an owned pack may have an ack error).
class SharedPurchaseStatus extends StatelessWidget {
  const SharedPurchaseStatus({super.key, required this.state});
  final VehiclePackPurchaseState state;
  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context).purchase;
    final message = switch (state.status) {
      VehiclePackPurchaseStatus.loadingProduct =>
        texts.vehiclePackPurchaseLoadingMessage,
      VehiclePackPurchaseStatus.restoring => texts.vehiclePackRestoringMessage,
      VehiclePackPurchaseStatus.pending => texts.vehiclePackPendingMessage,
      VehiclePackPurchaseStatus.purchaseInProgress =>
        texts.vehiclePackPurchaseInProgressMessage,
      VehiclePackPurchaseStatus.error => texts.vehiclePackErrorMessage,
      VehiclePackPurchaseStatus.productUnavailable =>
        texts.vehiclePackPurchaseUnavailableMessage,
      VehiclePackPurchaseStatus.restoreNotFound =>
        texts.vehiclePackRestoreNotFoundMessage,
      VehiclePackPurchaseStatus.canceled => texts.vehiclePackCanceledMessage,
      _ => switch (state.ownership) {
        VehiclePackOwnership.loading => texts.vehiclePackPurchaseLoadingMessage,
        VehiclePackOwnership.owned => texts.vehiclePackPurchasedMessage,
        VehiclePackOwnership.notOwned => texts.vehiclePackPurchaseSubtitle,
        VehiclePackOwnership.error => texts.vehiclePackErrorMessage,
      },
    };
    return Text(message, key: const ValueKey('sharedPurchaseStatus'));
  }
}
