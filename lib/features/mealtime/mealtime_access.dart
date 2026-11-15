import 'package:flutter/widgets.dart';
import '../../models/purchase_entitlement.dart';
import '../../services/vehicle_pack_purchase_controller.dart';

/// Supplied by the future shared Timey profile/purchase owner (P4).
/// P3 defaults to the free vehicles and provides no store operations.
class MealtimeAccess extends InheritedWidget {
  const MealtimeAccess({
    super.key,
    required super.child,
    this.entitlement = const PurchaseEntitlement.locked(),
    this.onPurchase,
    this.onRestore,
    this.purchaseState,
  });
  final PurchaseEntitlement entitlement;
  final Future<void> Function(String vehicleId)? onPurchase;
  final Future<void> Function()? onRestore;
  final VehiclePackPurchaseState? purchaseState;
  static MealtimeAccess? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MealtimeAccess>();
  static MealtimeAccess? read(BuildContext context) =>
      context.getElementForInheritedWidgetOfExactType<MealtimeAccess>()?.widget
          as MealtimeAccess?;
  @override
  bool updateShouldNotify(MealtimeAccess oldWidget) =>
      entitlement != oldWidget.entitlement ||
      onPurchase != oldWidget.onPurchase ||
      onRestore != oldWidget.onRestore ||
      purchaseState != oldWidget.purchaseState;
}
