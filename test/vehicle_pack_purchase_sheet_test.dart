import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/models/purchase_entitlement.dart';
import 'package:timey_rider/services/iap_purchase_client.dart';
import 'package:timey_rider/services/local_purchase_entitlement_store.dart';
import 'package:timey_rider/services/vehicle_pack_purchase_controller.dart';
import 'package:timey_rider/widgets/app/app_bouncy_button.dart';
import 'package:timey_rider/widgets/purchase/vehicle_pack_purchase_sheet.dart';

void main() {
  testWidgets('committed pack stays usable across sheet reopen and ack retry', (
    tester,
  ) async {
    final client = _FakeIapPurchaseClient()..failFirstCompletion = true;
    final store = _FakePurchaseEntitlementStore();
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: store,
    );
    addTearDown(controller.dispose);
    await _pumpPurchaseSheetHost(tester, controller: controller);
    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.tap(find.byKey(const ValueKey('vehiclePackPurchaseButton')));
    await tester.pump();
    const event = IapPurchaseUpdate(
      productId: 'vehicle_pack',
      status: IapPurchaseStatus.purchased,
      purchaseId: 'T',
      pendingCompletePurchase: true,
    );
    client.emitPurchase(event);
    await tester.pumpAndSettle();
    expect(store.saves, 1);
    expect(client.completeCount, 1);
    expect(controller.state.ownership, VehiclePackOwnership.owned);
    expect(controller.state.status, VehiclePackPurchaseStatus.purchased);
    void checkRetry() {
      expect(find.textContaining('could not be completed'), findsNothing);
      expect(find.textContaining('retrying'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('vehiclePackPurchaseButton')),
        findsNothing,
      );
    }

    checkRetry();
    await tester.tap(
      find.byKey(const ValueKey('vehiclePackPurchaseDoneButton')),
    );
    await tester.pumpAndSettle();
    await open();
    checkRetry();
    await tester.pump(const Duration(seconds: 30));
    final resume = controller.recoverPurchases();
    client.emitPurchase(event);
    await tester.pump();
    await resume;
    await tester.pump(const Duration(seconds: 31));
    expect(client.completeCount, 2);
    expect(client.buyCount, 1);
    expect(store.saves, 1);
    expect(find.textContaining('retrying'), findsNothing);
    expect(find.text('Vehicle pack unlocked.'), findsOneWidget);
  });

  testWidgets('vehicle pack purchase sheet loads product and starts purchase', (
    tester,
  ) async {
    final client = _FakeIapPurchaseClient();
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _FakePurchaseEntitlementStore(),
    );
    addTearDown(controller.dispose);

    await _pumpPurchaseSheetHost(tester, controller: controller);
    await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
    await tester.pumpAndSettle();

    expect(find.text('Unlock the vehicle pack'), findsOneWidget);
    expect(find.text('Price \$2.99'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vehiclePackPurchaseButton')));
    await tester.pump();

    expect(client.buyCount, 1);
  });

  testWidgets('vehicle pack purchase sheet restores purchases', (tester) async {
    final client = _FakeIapPurchaseClient();
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _FakePurchaseEntitlementStore(),
    );
    addTearDown(controller.dispose);

    await _pumpPurchaseSheetHost(
      tester,
      controller: controller,
      locale: const Locale('ko'),
    );
    await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vehiclePackRestoreButton')));
    await tester.pump();

    expect(client.restoreCount, 1);
    expect(controller.state.status, VehiclePackPurchaseStatus.restoring);
    await tester.pump(controller.restoreEventTimeout);
    await tester.pump();
    expect(
      find.text('스토어에서 복원 결과를 아직 확인하지 못했어요. 잠시 후 다시 확인해 주세요.'),
      findsOneWidget,
    );
  });

  testWidgets('vehicle pack purchase sheet disables actions while pending', (
    tester,
  ) async {
    final client = _FakeIapPurchaseClient();
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _FakePurchaseEntitlementStore(),
    );
    addTearDown(controller.dispose);

    await _pumpPurchaseSheetHost(tester, controller: controller);
    await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
    await tester.pumpAndSettle();

    client.emitPurchase(
      const IapPurchaseUpdate(
        productId: 'vehicle_pack',
        status: IapPurchaseStatus.pending,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Waiting for purchase approval.'), findsOneWidget);
    expect(
      tester
          .widget<AppBouncyButton>(
            find.byKey(const ValueKey('vehiclePackPurchaseButton')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<AppBouncyButton>(
            find.byKey(const ValueKey('vehiclePackRestoreButton')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('vehicle pack purchase sheet retries product loading and buys', (
    tester,
  ) async {
    final client = _FakeIapPurchaseClient(
      queryResults: [
        const IapProductQueryResult(
          products: [],
          notFoundIds: ['vehicle_pack'],
        ),
        _FakeIapPurchaseClient.successfulQueryResult,
      ],
    );
    final controller = VehiclePackPurchaseController(
      purchaseClient: client,
      entitlementStore: _FakePurchaseEntitlementStore(),
    );
    addTearDown(controller.dispose);

    await _pumpPurchaseSheetHost(tester, controller: controller);
    await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Vehicle pack details are not available right now. Try again later.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('vehiclePackPurchaseButton')));
    await tester.pump();

    expect(find.text('Price \$2.99'), findsOneWidget);
    expect(client.queryCount, 2);
    expect(client.buyCount, 1);
  });

  testWidgets(
    'CD-08 uncertain checkout can be dismissed without opening another',
    (tester) async {
      final client = _FakeIapPurchaseClient();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: _FakePurchaseEntitlementStore(),
      );
      addTearDown(controller.dispose);

      await _pumpPurchaseSheetHost(tester, controller: controller);
      await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vehiclePackPurchaseButton')));
      await tester.pump();
      client.interruptStream();
      await tester.pump();

      expect(
        find.text('The store hasn’t confirmed this purchase yet.'),
        findsOneWidget,
      );
      for (final key in [
        'vehiclePackPurchaseButton',
        'vehiclePackRestoreButton',
      ]) {
        expect(
          tester.widget<AppBouncyButton>(find.byKey(ValueKey(key))).onPressed,
          isNull,
        );
      }
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(VehiclePackPurchaseSheet), findsNothing);
      expect(controller.hasUnresolvedPurchase, isTrue);
      expect(client.buyCount, 1);
    },
  );

  testWidgets(
    'vehicle pack purchase sheet shows success after purchase update',
    (tester) async {
      final client = _FakeIapPurchaseClient();
      final store = _FakePurchaseEntitlementStore();
      final controller = VehiclePackPurchaseController(
        purchaseClient: client,
        entitlementStore: store,
        now: () => DateTime(2026, 7, 3),
      );
      addTearDown(controller.dispose);

      await _pumpPurchaseSheetHost(tester, controller: controller);
      await tester.tap(find.byKey(const ValueKey('openPurchaseSheetButton')));
      await tester.pumpAndSettle();

      client.emitPurchase(
        const IapPurchaseUpdate(
          productId: 'vehicle_pack',
          status: IapPurchaseStatus.purchased,
          purchaseId: 'purchase-1',
          pendingCompletePurchase: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(store.savedEntitlement?.vehiclePackUnlocked, isTrue);
      expect(client.completeCount, 1);
      expect(find.text('Vehicle pack unlocked.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('vehiclePackPurchaseDoneButton')),
        findsOneWidget,
      );
    },
  );
}

Future<void> _pumpPurchaseSheetHost(
  WidgetTester tester, {
  required VehiclePackPurchaseController controller,
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppTexts.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) {
          return Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('openPurchaseSheetButton'),
                onPressed: () {
                  showVehiclePackPurchaseSheet(
                    context,
                    controller: controller,
                    vehicleId: 'fire_truck',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _FakePurchaseEntitlementStore implements PurchaseEntitlementStore {
  int saves = 0;
  PurchaseEntitlement? savedEntitlement;

  @override
  Future<PurchaseEntitlement> load() async {
    return const PurchaseEntitlement.locked();
  }

  @override
  Future<void> save(PurchaseEntitlement entitlement) async {
    saves++;
    savedEntitlement = entitlement;
  }
}

class _FakeIapPurchaseClient implements IapPurchaseClient {
  _FakeIapPurchaseClient({List<IapProductQueryResult>? queryResults})
    : queryResults = queryResults ?? const [successfulQueryResult];

  static const successfulQueryResult = IapProductQueryResult(
    products: [
      IapProductDetails(
        id: 'vehicle_pack',
        title: 'Vehicle Pack',
        description: 'Unlock all vehicles',
        price: '\$2.99',
        rawPrice: 2.99,
        currencyCode: 'USD',
        currencySymbol: r'$',
      ),
    ],
  );

  final List<IapProductQueryResult> queryResults;
  final _purchaseStreamController =
      StreamController<List<IapPurchaseUpdate>>.broadcast();
  var buyCount = 0;
  var restoreCount = 0;
  bool failFirstCompletion = false;
  var completeCount = 0;
  var queryCount = 0;

  @override
  Stream<List<IapPurchaseUpdate>> get purchaseStream {
    return _purchaseStreamController.stream;
  }

  @override
  Future<bool> buyNonConsumable(IapProductDetails product) async {
    buyCount += 1;
    return true;
  }

  @override
  Future<void> completePurchase(IapPurchaseUpdate purchase) async {
    completeCount += 1;
    if (failFirstCompletion && completeCount == 1) throw StateError('offline');
  }

  @override
  Future<bool> isAvailable() async {
    return true;
  }

  @override
  Future<IapProductQueryResult> queryProducts(Set<String> productIds) async {
    final index = queryCount.clamp(0, queryResults.length - 1);
    queryCount += 1;
    return queryResults[index];
  }

  @override
  Future<void> restorePurchases() async {
    restoreCount += 1;
  }

  void emitPurchase(IapPurchaseUpdate purchase) {
    _purchaseStreamController.add([purchase]);
  }

  void interruptStream() {
    _purchaseStreamController.addError(StateError('stream interrupted'));
  }
}
