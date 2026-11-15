import '../../../catalogs/vehicle_catalog.dart';
import '../../../catalogs/vehicle_unlock_catalog.dart' as shared;
import '../../../models/purchase_entitlement.dart';

/// Meal's existing presentation API, backed by Timey's only unlock catalog.
abstract final class VehicleUnlockCatalog {
  static bool isUnlocked(
    String id, {
    required PurchaseEntitlement entitlement,
  }) => shared.VehicleUnlockCatalog.isVehicleUnlocked(id, entitlement);
  static String effectiveVehicleId(
    String id, {
    required PurchaseEntitlement entitlement,
  }) => isUnlocked(id, entitlement: entitlement) ? id : 'motorcycle';
  static List<String> lockedVehicleIds(PurchaseEntitlement entitlement) => [
    for (final vehicle in VehicleCatalog.all)
      if (!isUnlocked(vehicle.id, entitlement: entitlement)) vehicle.id,
  ];
}
