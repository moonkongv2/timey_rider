import 'package:shared_preferences/shared_preferences.dart';

import '../models/purchase_entitlement.dart';

abstract interface class PurchaseEntitlementStore {
  Future<PurchaseEntitlement> load();

  Future<void> save(PurchaseEntitlement entitlement);
}

class LocalPurchaseEntitlementStore implements PurchaseEntitlementStore {
  const LocalPurchaseEntitlementStore();

  static const _vehiclePackUnlockedKey = 'purchase.vehiclePackUnlocked';
  static const _vehiclePackUpdatedAtKey = 'purchase.vehiclePackUpdatedAt';
  static const _vehiclePackSourceKey = 'purchase.vehiclePackSource';

  @override
  Future<PurchaseEntitlement> load() async {
    final preferences = await SharedPreferences.getInstance();
    final unlockedValue = preferences.get(_vehiclePackUnlockedKey);
    final vehiclePackUnlocked = unlockedValue is bool && unlockedValue;
    if (!vehiclePackUnlocked) {
      return const PurchaseEntitlement.locked();
    }

    return PurchaseEntitlement(
      vehiclePackUnlocked: true,
      updatedAt: _dateTimeFromPreference(
        preferences.get(_vehiclePackUpdatedAtKey),
      ),
      source:
          _sourceFromPreference(preferences.get(_vehiclePackSourceKey)) ??
          PurchaseEntitlementSource.localCache,
    );
  }

  @override
  Future<void> save(PurchaseEntitlement entitlement) async {
    final preferences = await SharedPreferences.getInstance();
    if (!entitlement.vehiclePackUnlocked) {
      _requireWrite(await preferences.setBool(_vehiclePackUnlockedKey, false));
      _requireWrite(await preferences.remove(_vehiclePackUpdatedAtKey));
      _requireWrite(await preferences.remove(_vehiclePackSourceKey));
      return;
    }
    final updatedAt = entitlement.updatedAt;
    if (updatedAt == null) {
      _requireWrite(await preferences.remove(_vehiclePackUpdatedAtKey));
    } else {
      _requireWrite(
        await preferences.setString(
          _vehiclePackUpdatedAtKey,
          updatedAt.toIso8601String(),
        ),
      );
    }
    if (entitlement.source == PurchaseEntitlementSource.none) {
      _requireWrite(await preferences.remove(_vehiclePackSourceKey));
    } else {
      _requireWrite(
        await preferences.setString(
          _vehiclePackSourceKey,
          entitlement.source.name,
        ),
      );
    }
    _requireWrite(await preferences.setBool(_vehiclePackUnlockedKey, true));
  }

  void _requireWrite(bool success) {
    if (!success) throw StateError('Unable to persist purchase entitlement');
  }

  DateTime? _dateTimeFromPreference(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  PurchaseEntitlementSource? _sourceFromPreference(Object? value) {
    if (value is! String) {
      return null;
    }
    for (final source in PurchaseEntitlementSource.values) {
      if (source.name == value) {
        return source;
      }
    }
    return null;
  }
}
