import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/development/unification_preview.dart';
import 'package:timey_rider/features/mealtime/mealtime_access.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart' as meal;
import 'package:timey_rider/main.dart' as app;
import 'package:timey_rider/navigation/unified_mode_shell.dart';
import 'package:timey_rider/screens/home_screen.dart';
import 'package:timey_rider/shared/profile/shared_app_scope.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';

// Substitute only the store platform boundary. The production client, owner,
// SQLite stores, navigation and both mode homes remain unmodified.
class _StorePlatform extends InAppPurchasePlatform {
  final events = StreamController<List<PurchaseDetails>>.broadcast();
  int subscriptions = 0;
  int finishes = 0;
  @override
  Stream<List<PurchaseDetails>> get purchaseStream {
    subscriptions++;
    return events.stream;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    finishes++;
    if (finishes == 1) throw StateError('offline');
  }
}

void main() {
  testWidgets(
    'production shares one store and database across settings and both homes',
    (tester) async {
      sqfliteFfiInit();
      final platform = _StorePlatform();
      InAppPurchasePlatform.instance = platform;
      final previous = databaseFactoryOrNull;
      databaseFactoryOrNull = databaseFactoryFfiNoIsolate;
      addTearDown(() => databaseFactoryOrNull = previous);
      addTearDown(platform.events.close);
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('timey-production-');
        final db = await LocalStateDatabase.open(
          path: '${dir.path}/timey_unified.db',
        );
        await db.shared.saveOnboarding(true);
        await db.shared.patchProfile({'childName': 'Rider'});
        await db.mealtime.saveOnboardingSeen(true);
        await db.close();
        return dir;
      }))!;
      addTearDown(() => dir.delete(recursive: true));
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
      SharedPreferences.setMockInitialValues({'childName': 'legacy'});
      await tester.pumpWidget(
        app.unifiedAppForLaunch(
          release: true,
          platform: TargetPlatform.android,
          previewRequested: false,
        )!,
      );
      await tester.pump(const Duration(milliseconds: 3500));
      final owner = tester
          .widget<SharedAppScope>(find.byType(SharedAppScope))
          .controller;
      Future<void> waitFor(bool Function() ready) async {
        for (var i = 0; i < 200 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(ready(), isTrue, reason: owner.error?.toString());
        await tester.pumpAndSettle();
      }

      await waitFor(() => owner.isReady);
      expect(owner.profile['childName'], 'Rider');
      expect(platform.subscriptions, 1);
      final purchases = owner.purchases;
      platform.events.add([
        PurchaseDetails(
          purchaseID: 'T',
          productID: 'vehicle_pack',
          transactionDate: '1',
          verificationData: PurchaseVerificationData(
            localVerificationData: '',
            serverVerificationData: '',
            source: 'test',
          ),
          status: PurchaseStatus.purchased,
        )..pendingCompletePurchase = true,
      ]);
      await waitFor(() => purchases.state.completionError != null);
      expect(purchases.state.vehiclePackUnlocked, isTrue);
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      for (final mode in ['daily', 'mealtime']) {
        await tap('modeSettingsButton');
        await tap('modeSettings_$mode');
        expect(find.textContaining('retrying'), findsOneWidget);
        expect(find.textContaining('could not be completed'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tap('selectMode_daily');
      await waitFor(() => find.byType(HomeScreen).evaluate().isNotEmpty);
      await tap('switchModeButton');
      await waitFor(() => find.byType(meal.HomeScreen).evaluate().isNotEmpty);
      await tap('switchModeButton');
      await waitFor(() => find.byType(HomeScreen).evaluate().isNotEmpty);
      expect(owner.purchases, same(purchases));
      expect(platform.subscriptions, 1);
      expect(platform.finishes, 1);
      await purchases.recoverPurchases();
      expect(platform.finishes, 2);
      expect(purchases.state.completionError, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      var closed = false;
      owner.close().then((_) => closed = true);
      await waitFor(() => closed);
      expect(platform.events.hasListener, isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final requested in [false, true]) {
      testWidgets('production $platform ignores preview=$requested', (
        tester,
      ) async {
        var attempts = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async {
            attempts++;
            return null;
          },
        );
        SharedPreferences.setMockInitialValues({
          'purchase.vehiclePackUnlocked': true,
          'childName': 'legacy',
        });
        final root = app.unifiedAppForLaunch(
          release: true,
          platform: platform,
          previewRequested: requested,
        )!;
        expect(root.enableUnificationPreview, isFalse);
        expect(root.purchaseController, isNull);
        expect(root.sharedController, isNull);
        expect(root.previewService, isNull);
        await tester.pumpWidget(root);
        await tester.pump(const Duration(milliseconds: 3500));
        await tester.pumpAndSettle();
        expect(find.byType(UnifiedModeShell), findsOneWidget);
        expect(find.byType(UnificationPreview), findsNothing);
        expect(find.byType(Navigator), findsOneWidget);
        expect(
          find.byKey(const ValueKey('modeSelectionScreen')),
          findsOneWidget,
        );
        expect(find.byType(SharedAppScope), findsOneWidget);
        final scope = tester.widget<SharedAppScope>(
          find.byType(SharedAppScope),
        );
        final owner = scope.controller;
        expect(owner.ownsDatabase, isTrue);
        expect(owner.purchaseClientFactory, isNull);
        expect(owner.navigation, isNotNull);
        // No platform directories on the host. Stay in the real shell.
        expect(
          find.byKey(const ValueKey('sessionInitializationRetry')),
          findsOneWidget,
        );
        expect(attempts, 1);
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('sessionInitializationRetry')),
            matching: find.byType(TextButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(attempts, 2);
        final access = tester.widget<MealtimeAccess>(
          find.byType(MealtimeAccess),
        );
        expect(access.entitlement.vehiclePackUnlocked, isFalse);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<SharedAppScope>(find.byType(SharedAppScope)).controller,
          same(owner),
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('childName'), 'legacy');
        expect(prefs.getBool('purchase.vehiclePackUnlocked'), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(owner.navigation, isNull);
        await owner.close();
      });
    }
  }
  test('non-release keeps daily and opt-in preview separate', () {
    expect(
      app.unifiedAppForLaunch(
        release: false,
        platform: TargetPlatform.iOS,
        previewRequested: false,
      ),
      isNull,
    );
    expect(
      app
          .unifiedAppForLaunch(
            release: false,
            platform: TargetPlatform.android,
            previewRequested: true,
          )!
          .enableUnificationPreview,
      isTrue,
    );
    expect(
      app.unifiedAppForLaunch(
        release: true,
        platform: TargetPlatform.macOS,
        previewRequested: true,
      ),
      isNull,
    );
  });
}
