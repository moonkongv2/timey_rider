import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timey_rider/config/app_feature_flags.dart';
import 'package:timey_rider/main.dart' as app;
import 'package:timey_rider/screens/home_screen.dart';

void main() {
  testWidgets(
    'opt-in main opens preview before production bootstrap and preserves local data',
    (tester) async {
      SharedPreferences.setMockInitialValues({'sentinel': 'preserve'});
      await app.main();
      await tester.pump(const Duration(milliseconds: 3500));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(Navigator), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'sentinel'});
      expect(prefs.getString('sentinel'), 'preserve');
    },
    skip: !AppFeatureFlags.unificationPreviewAvailable,
  );
}
