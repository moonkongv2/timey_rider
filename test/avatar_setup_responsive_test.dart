import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart' as meal_text;
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart'
    as meal;
import 'package:timey_rider/features/mealtime/screens/avatar_setup_screen.dart'
    as meal_screen;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/screens/avatar_setup_screen.dart';
import 'package:timey_rider/theme/app_theme.dart';
import 'package:timey_rider/widgets/avatar/selected_rider_image_card.dart';

import 'support/avatar_test_harness.dart';

final _thumbnail = find.byKey(const ValueKey('pendingAvatarImagePreview'));
final _overlay = find.byKey(const ValueKey('avatarCompositeOverlayImage'));
const _sliders = [
  'avatarScaleSlider',
  'avatarOffsetYSlider',
  'avatarOffsetXSlider',
  'avatarRotationSlider',
];

void main() {
  for (final isMealtime in [false, true]) {
    final mode = isMealtime ? 'Mealtime' : 'Daily';

    testWidgets('$mode preserves the edit across the 600px breakpoint', (
      tester,
    ) async {
      final path = createTemporaryAvatarImage().path;
      _setViewport(tester, const Size(599, 1000));
      await _open(tester, isMealtime: isMealtime, path: path);
      await _show(tester, _thumbnail);

      expect(find.byType(SelectedRiderImageCard), findsNothing);
      expect(tester.widget<Image>(_thumbnail).fit, BoxFit.cover);
      expect(tester.getSize(_thumbnail), const Size(535, 535));
      await _show(tester, _overlay);
      final compactOverlaySize = tester.getSize(_overlay);
      await _show(tester, find.byKey(const ValueKey('avatarScaleSlider')));
      expect(_sliders.map((key) => avatarSliderValue(tester, key)), [
        2.0,
        0.05,
        -0.1,
        0.0,
      ]);

      tester.view.physicalSize = const Size(600, 1000);
      await _returnToTop(tester);
      await _show(tester, _thumbnail);
      expect(tester.widget<Image>(_thumbnail).fit, BoxFit.contain);
      expect(tester.getSize(_thumbnail), const Size(72, 72));
      await _show(tester, _overlay);
      expect(
        tester.getSize(_overlay).width / compactOverlaySize.width,
        closeTo(300 / 220, 0.001),
      );

      tester.view.physicalSize = const Size(1280, 800);
      await _returnToTop(tester);
      await _show(tester, _thumbnail);
      final selection = tester.getRect(find.byType(SelectedRiderImageCard));
      expect(selection.width, 680);
      expect(selection.center.dx, 640);
      await _show(tester, find.byKey(const ValueKey('avatarScaleSlider')));
      final slider = find.byKey(const ValueKey('avatarScaleSlider'));
      await tester.tapAt(tester.getCenter(slider));
      await tester.pumpAndSettle();
      final draftScale = avatarSliderValue(tester, 'avatarScaleSlider');
      expect(draftScale, lessThan(2));
      expect(
        tester.getSize(_overlay).width / compactOverlaySize.width,
        closeTo(280 / 220 * draftScale / 2, 0.001),
      );

      tester.view.physicalSize = const Size(599, 1000);
      await _returnToTop(tester);
      await _show(tester, slider);
      expect(avatarSliderValue(tester, 'avatarScaleSlider'), draftScale);
      await tapVisible(tester, find.byKey(const ValueKey('avatarResetButton')));
      await tester.pumpAndSettle();
      expect(_sliders.map((key) => avatarSliderValue(tester, key)), [
        1.0,
        0.0,
        0.0,
        0.0,
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$mode offers photo selection and replacement when expanded', (
      tester,
    ) async {
      final path = createTemporaryAvatarImage().path;
      _setViewport(tester, const Size(800, 1280));
      await _open(tester, isMealtime: isMealtime, pickedPath: path);
      final choose = find.text('Choose rider image');
      await _show(tester, choose);
      expect(find.byType(SelectedRiderImageCard), findsNothing);
      expect(_thumbnail, findsNothing);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.byType(SelectedRiderImageCard), findsOneWidget);
      final chooseAgain = find.text('Choose again');
      expect(chooseAgain, findsOneWidget);
      await tapVisible(tester, chooseAgain);
      await tester.pumpAndSettle();
      expect(_thumbnail, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final locale in AppTexts.supportedLocales) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('$mode fits $locale at text scale $textScale', (
          tester,
        ) async {
          final path = createTemporaryAvatarImage().path;
          _setViewport(tester, const Size(600, 1000));
          await _open(
            tester,
            isMealtime: isMealtime,
            path: path,
            locale: locale,
            textScale: textScale,
          );
          await _show(tester, _thumbnail);
          final context = tester.element(_thumbnail);
          // The modes have separate localization interfaces with these getters.
          final dynamic labels = isMealtime
              ? meal_text.AppTexts.of(context).avatarSetup
              : AppTexts.of(context).avatarSetup;
          for (final label in <String>[
            labels.title,
            labels.selectedImageFallback,
            labels.reuploadButton,
            labels.compositePreviewTitle,
            labels.compositePreviewSubtitle,
            labels.adjustmentTitle,
            labels.faceSizeLabel,
            labels.verticalPositionLabel,
            labels.horizontalPositionLabel,
            labels.rotationLabel,
            labels.resetPositionButton,
            labels.confirmAvatarButton,
            labels.useDefaultImageButton,
            labels.privacyNote,
          ]) {
            await _show(tester, find.text(label));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _open(
  WidgetTester tester, {
  required bool isMealtime,
  String? path,
  String? pickedPath,
  Locale locale = const Locale('en', 'US'),
  double textScale = 1,
}) async {
  final picker = TestAvatarImagePicker(
    pickedPath == null ? null : XFile(pickedPath),
  );
  final imageService = pickedPath == null
      ? null
      : TestLocalAvatarImageService(pickedPath);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: locale,
      supportedLocales: AppTexts.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: isMealtime
          ? meal_screen.AvatarSetupScreen(
              config: meal.MealTimerConfig.defaults().copyWith(
                vehicleId: 'motorcycle',
                avatarMode: meal.AvatarImageMode.custom,
                customAvatarImagePath: path,
                customAvatarVehicleId: 'motorcycle',
                avatarScale: 2,
                avatarOffsetY: -0.05,
                avatarOffsetX: -0.1,
              ),
              onConfigChanged: (_) {},
              imagePicker: picker,
              avatarImageService: imageService,
            )
          : AvatarSetupScreen(
              config: ActivityTimerConfig.defaults().copyWith(
                vehicleId: 'motorcycle',
                avatarMode: AvatarImageMode.custom,
                customAvatarImagePath: path,
                customAvatarVehicleId: 'motorcycle',
                avatarScale: 2,
                avatarOffsetY: -0.05,
                avatarOffsetX: -0.1,
              ),
              onConfigChanged: (_) {},
              imagePicker: picker,
              avatarImageService: imageService,
            ),
    ),
  );
  await tester.pumpAndSettle();
  Navigator.of(
    tester.element(find.byKey(const ValueKey('avatarGuideReplayButton'))),
  ).pop();
  await tester.pumpAndSettle();
  if (path == null) {
    await tester.tap(find.text('Use custom rider').first);
    await tester.pumpAndSettle();
  }
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    140,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  expect(finder, findsOneWidget);
}

Future<void> _returnToTop(WidgetTester tester) async {
  await tester.pumpAndSettle();
  tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .jumpTo(0);
  await tester.pumpAndSettle();
}
