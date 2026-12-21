import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart' as meal;
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart'
    as meal;
import 'package:timey_rider/features/mealtime/screens/avatar_setup_screen.dart'
    as meal;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/avatar_setup_screen.dart';

import 'support/avatar_test_harness.dart';

Iterable<SemanticsNode> _traversal(SemanticsNode node) sync* {
  yield node;
  for (final child in node.debugListChildrenInOrder(
    DebugSemanticsDumpOrder.traversalOrder,
  )) {
    yield* _traversal(child);
  }
}

void main() {
  const keys = [
    'avatarScaleSlider',
    'avatarOffsetYSlider',
    'avatarOffsetXSlider',
    'avatarRotationSlider',
  ];
  const initial = [1.15, -.075, -.1, 0.0];
  const expectedValues = ['35%', '31%', '25%', '50%'];
  const increments = [.05, .025, .025, 1.0];
  const min = [.7, -.2, -.2, -15.0];
  const max = [2.0, .2, .2, 15.0];
  const divisions = [26, 16, 16, 30];

  for (final mode in AppMode.values) {
    for (final locale in AppTexts.supportedLocales) {
      testWidgets(
        '${mode.name} ${locale.toLanguageTag()} rider slider semantics',
        (tester) async {
          final image = createTemporaryAvatarImage();
          tester.view.physicalSize = const Size(1024, 1366);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          var dailyConfig = ActivityTimerConfig.defaults().copyWith(
            vehicleId: 'motorcycle',
            avatarMode: AvatarImageMode.custom,
            customAvatarVehicleId: 'motorcycle',
            customAvatarImagePath: image.path,
            avatarScale: initial[0],
            avatarOffsetY: -initial[1],
            avatarOffsetX: initial[2],
          );
          var mealConfig = meal.MealTimerConfig.defaults().copyWith(
            vehicleId: 'motorcycle',
            avatarMode: meal.AvatarImageMode.custom,
            customAvatarVehicleId: 'motorcycle',
            customAvatarImagePath: image.path,
            avatarScale: initial[0],
            avatarOffsetY: -initial[1],
            avatarOffsetX: initial[2],
          );
          final isDaily = mode == AppMode.daily;
          final dailyTexts = AppTexts.forLocale(locale).avatarSetup;
          final mealTexts = meal.AppTexts.forLocale(locale).avatarSetup;
          final names = isDaily
              ? [
                  dailyTexts.faceSizeLabel,
                  dailyTexts.verticalPositionLabel,
                  dailyTexts.horizontalPositionLabel,
                  dailyTexts.rotationLabel,
                ]
              : [
                  mealTexts.faceSizeLabel,
                  mealTexts.verticalPositionLabel,
                  mealTexts.horizontalPositionLabel,
                  mealTexts.rotationLabel,
                ];

          Future<void> mount() async {
            await tester.pumpWidget(
              MaterialApp(
                locale: locale,
                supportedLocales: AppTexts.supportedLocales,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: isDaily
                    ? AvatarSetupScreen(
                        config: dailyConfig,
                        onConfigChanged: (config) => dailyConfig = config,
                      )
                    : meal.AvatarSetupScreen(
                        config: mealConfig,
                        onConfigChanged: (config) => mealConfig = config,
                      ),
              ),
            );
            await tester.pumpAndSettle();
            Navigator.of(tester.element(find.byType(BottomSheet))).pop();
            await tester.pumpAndSettle();
            await scrollAvatarAdjustmentIntoView(tester);
            await tester.ensureVisible(find.byKey(ValueKey(keys.last)));
            await tester.pumpAndSettle();
          }

          List<SemanticsNode> nodes() {
            var root = tester.getSemantics(find.byKey(ValueKey(keys.first)));
            while (root.parent != null) {
              root = root.parent!;
            }
            return _traversal(root).toList();
          }

          List<SemanticsNode> sliders() => nodes()
              .where((node) => node.getSemanticsData().flagsCollection.isSlider)
              .toList();

          void checkValues(List<double> values) {
            for (var i = 0; i < keys.length; i++) {
              final slider = avatarSlider(tester, keys[i]);
              expect(slider.value, closeTo(values[i], 1e-9), reason: keys[i]);
              expect(slider.min, min[i]);
              expect(slider.max, max[i]);
              expect(slider.divisions, divisions[i]);
            }
          }

          await mount();
          final sliderNodes = sliders();
          final data = sliderNodes
              .map((node) => node.getSemanticsData())
              .toList();
          expect(data.map((value) => value.label), names);
          expect(data.map((value) => value.value), expectedValues);
          for (final value in data) {
            expect(value.hasAction(SemanticsAction.increase), isTrue);
            expect(value.hasAction(SemanticsAction.decrease), isTrue);
          }
          for (final node in nodes().where(
            (node) => !sliderNodes.contains(node),
          )) {
            for (final name in names) {
              expect(node.label, isNot(contains(name)));
            }
          }
          for (var i = 1; i < keys.length; i++) {
            expect(
              tester.getCenter(find.byKey(ValueKey(keys[i - 1]))).dy,
              lessThan(tester.getCenter(find.byKey(ValueKey(keys[i]))).dy),
            );
          }
          checkValues(initial);
          final edited = initial.toList();
          for (var i = 0; i < keys.length; i++) {
            final initialNode = sliders()[i];
            initialNode.owner!.performAction(
              initialNode.id,
              SemanticsAction.increase,
            );
            edited[i] += increments[i];
            await tester.pump();
            checkValues(edited);

            final increasedNode = sliders()[i];
            increasedNode.owner!.performAction(
              increasedNode.id,
              SemanticsAction.decrease,
            );
            edited[i] -= increments[i];
            await tester.pump();
            checkValues(edited);

            final restoredNode = sliders()[i];
            restoredNode.owner!.performAction(
              restoredNode.id,
              SemanticsAction.increase,
            );
            edited[i] += increments[i];
            await tester.pump();
          }

          await tapVisible(
            tester,
            find.byKey(const ValueKey('avatarConfirmButton')),
          );
          await tester.pumpAndSettle();
          expect(
            isDaily ? dailyConfig.avatarScale : mealConfig.avatarScale,
            closeTo(edited[0], 1e-9),
          );
          expect(
            isDaily ? dailyConfig.avatarOffsetY : mealConfig.avatarOffsetY,
            closeTo(-edited[1], 1e-9),
          );
          expect(
            isDaily ? dailyConfig.avatarOffsetX : mealConfig.avatarOffsetX,
            closeTo(edited[2], 1e-9),
          );
          expect(
            isDaily
                ? dailyConfig.avatarRotationDegrees
                : mealConfig.avatarRotationDegrees,
            closeTo(edited[3], 1e-9),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await mount();
          checkValues(edited);
        },
      );
    }
  }
}
