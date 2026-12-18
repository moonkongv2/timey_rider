import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/avatar_setup_screen.dart';
import 'package:timey_rider/features/mealtime/widgets/avatar/rider_guide_bottom_sheet.dart';
import 'package:timey_rider/features/mealtime/widgets/vehicle_selection_card.dart';

import '../../support/avatar_test_harness.dart'
    show
        avatarPromptText,
        expandAvatarPrompt,
        scrollAvatarPromptToggleIntoView,
        tapVisible,
        vehicleChoiceFinder;

void main() {
  testWidgets('Vehicle selection and AI prompt copy in standalone mealtime', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    MealTimerConfig? changedConfig;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: AvatarSetupScreen(
          config: MealTimerConfig.defaults(),
          onConfigChanged: (config) => changedConfig = config,
        ),
      ),
    );
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(RiderGuideBottomSheet))).pop();
    await tester.pumpAndSettle();

    final card = find.byType(VehicleSelectionCard);
    final texts = AppTexts.ko.avatarSetup;
    void expectVehicleCard(String selectedVehicleId) {
      expect(
        tester.widget<VehicleSelectionCard>(card).selectedVehicleId,
        selectedVehicleId,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text(texts.vehicleSelectionTitle),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('AI 요청 문구')),
        findsNothing,
      );
    }

    final scrollable = find.byType(Scrollable).first;
    final motorcycle = vehicleChoiceFinder('motorcycle');
    final supercar = vehicleChoiceFinder('supercar');
    await tester.scrollUntilVisible(card, 200, scrollable: scrollable);
    expectVehicleCard('motorcycle');
    await tapVisible(tester, supercar);
    await tester.pumpAndSettle();
    expect(changedConfig?.vehicleId, 'supercar');
    expectVehicleCard('supercar');

    final modeSelector = find.byType(SegmentedButton<AvatarImageMode>);
    await tester.scrollUntilVisible(modeSelector, -200, scrollable: scrollable);
    await tapVisible(
      tester,
      find.descendant(
        of: modeSelector,
        matching: find.text(texts.customAvatarMode),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(card, 200, scrollable: scrollable);
    expectVehicleCard('supercar');
    await tapVisible(tester, motorcycle);
    await tester.pumpAndSettle();
    expect(changedConfig?.vehicleId, 'motorcycle');
    expectVehicleCard('motorcycle');

    await expandAvatarPrompt(tester);
    final motorcyclePrompt = avatarPromptText(tester);
    expect(motorcyclePrompt, contains('오토바이 라이더 컨셉'));

    await tester.scrollUntilVisible(supercar, -200, scrollable: scrollable);
    await tapVisible(tester, supercar);
    await tester.pumpAndSettle();
    expect(changedConfig?.vehicleId, 'supercar');
    expectVehicleCard('supercar');

    await scrollAvatarPromptToggleIntoView(tester);
    if (find.byKey(const ValueKey('avatarPromptText')).evaluate().isEmpty) {
      await expandAvatarPrompt(tester);
    }
    final supercarPrompt = avatarPromptText(tester);
    expect(supercarPrompt, contains('레이서 드라이버 컨셉'));
    expect(supercarPrompt, isNot(motorcyclePrompt));

    MethodCall? clipboardCall;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCall = call;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('avatarPromptCopyButton')),
    );
    await tester.pumpAndSettle();
    expect(clipboardCall?.arguments, {'text': supercarPrompt});
    expect(find.text(texts.copyPromptMessage), findsOneWidget);
  });
}
