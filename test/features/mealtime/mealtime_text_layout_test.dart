import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/features/mealtime/catalogs/meal_course_catalog.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart';
import 'package:timey_rider/features/mealtime/models/meal_timer_config.dart';
import 'package:timey_rider/features/mealtime/screens/home_screen.dart';
import 'package:timey_rider/features/mealtime/screens/meal_history_screen.dart';
import 'package:timey_rider/features/mealtime/screens/timer_screen.dart';
import 'package:timey_rider/theme/app_theme.dart';
import 'package:timey_rider/widgets/app/app_metric_tile.dart';

import 'helpers/meal_test_services.dart';

void main() {
  setUp(resetMealTestServices);

  for (final (locale, label) in [
    (const Locale('es'), 'Empezar · 35 min'),
    (const Locale('pt', 'BR'), 'Começar · 35 min'),
  ]) {
    testWidgets('Default timer label fits in ${locale.toLanguageTag()}', (
      tester,
    ) async {
      await mountHome(tester, locale, 320, 2, defaultMinutes: 35);
      final button = find.byKey(const ValueKey('startMealtimeButton'));
      expectTextFits(
        tester,
        find.descendant(of: button, matching: find.text(label)),
      );

      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final timer = tester.widget<TimerScreen>(find.byType(TimerScreen));
      expect(timer.config.duration, const Duration(minutes: 35));
    });
  }

  const english = Locale('en');
  const korean = Locale('ko');
  final cases = [
    for (final locale in [english, korean])
      for (final width in [320.0, 375.0])
        for (final scale in [1.0, 2.0]) (locale, width, scale),
    for (final locale in [
      const Locale('ja'),
      const Locale('es'),
      const Locale('pt', 'BR'),
    ])
      (locale, 320.0, 2.0),
  ];

  for (final (locale, width, scale) in cases) {
    testWidgets('${locale.toLanguageTag()} at ${width.toInt()} and ${scale}x', (
      tester,
    ) async {
      final texts = await mountHome(tester, locale, width, scale);
      final presets = MealCourseCatalog.presetMinutes;
      for (final minutes in [15, 35]) {
        expectTextFits(
          tester,
          find.text(texts.home.minuteLabel(minutes)),
          singleLine: true,
        );
        expect(
          find.text(texts.home.alternateCourseSubtitle(minutes)),
          findsNothing,
        );
      }
      expect(find.text(texts.home.minuteLabel(25)), findsNothing);
      final title = texts.home.customSheetTitle;
      final recent = texts.home.recentCustomMinutes(25);
      final combined = find.text('$title · $recent');
      if (combined.evaluate().isNotEmpty) {
        expectTextFits(tester, combined, singleLine: true);
      } else {
        expectTextFits(tester, find.text(title));
        expectTextFits(tester, find.text(recent));
        expect(
          tester.getTopLeft(find.text(recent)).dy,
          greaterThan(tester.getTopLeft(find.text(title)).dy),
        );
      }

      await tester.tap(find.byTooltip(texts.common.settings));
      await tester.pumpAndSettle();
      final selector = find.byType(SegmentedButton<int>);
      expect(selector, findsOneWidget);
      expect(
        tester.widget<SegmentedButton<int>>(selector).showSelectedIcon,
        isFalse,
      );
      if (locale == english) {
        expect(
          tester.widget<SegmentedButton<int>>(selector).direction,
          Axis.vertical,
        );
      }
      for (final minutes in presets) {
        final label = find.descendant(
          of: selector,
          matching: find.text(texts.settings.durationSegmentLabel(minutes)),
        );
        expectTextFits(tester, label, singleLine: true);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('duration selection semantics and saved value at ${scale}x', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final saved = <Duration>[];
      final texts = await mountHome(
        tester,
        english,
        440,
        scale,
        defaultMinutes: 30,
        onConfigChanged: (config) => saved.add(config.duration),
      );
      for (final minutes in [15, 25, 35]) {
        expect(find.text(texts.home.minuteLabel(minutes)), findsOneWidget);
      }

      Future<void> openSettings() async {
        await tester.tap(find.byTooltip(texts.common.settings));
        await tester.pumpAndSettle();
      }

      final selector = find.byType(SegmentedButton<int>);
      final label = find.text(texts.settings.durationSegmentLabel(35));
      final otherLabel = find.text(texts.settings.durationSegmentLabel(25));
      await openSettings();
      final ingredientsSelector = find.byKey(
        const ValueKey('courseIngredientModeSegmentedButton'),
      );
      expect(
        tester.getSize(selector).width,
        tester.getSize(ingredientsSelector).width,
      );
      final durationButton = tester.widget<SegmentedButton<int>>(selector);
      expect(
        durationButton.direction,
        scale == 1 ? Axis.horizontal : Axis.vertical,
      );
      if (scale == 2) {
        expect(
          durationButton.style?.shape?.resolve({}),
          isA<RoundedRectangleBorder>(),
        );
      }
      expect(durationButton.selected, isEmpty);
      expect(
        tester.getSemantics(label).flagsCollection.isSelected,
        Tristate.isFalse,
      );
      await tester.ensureVisible(label);
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(label).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        tester.getSemantics(otherLabel).flagsCollection.isSelected,
        Tristate.isFalse,
      );
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(saved, [const Duration(minutes: 35)]);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(texts.home.minuteLabel(35)), findsNothing);
      final alternate = find.text(texts.home.minuteLabel(25));
      expect(alternate, findsOneWidget);

      await openSettings();
      expect(tester.widget<SegmentedButton<int>>(selector).selected, {35});
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(alternate);
      await tester.tap(alternate);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final timer = tester.widget<TimerScreen>(find.byType(TimerScreen));
      expect(timer.config.duration, const Duration(minutes: 25));
      expect(saved, [const Duration(minutes: 35)]);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  for (final (width, scale, columns) in [
    (560.0, 1.0, 3),
    (375.0, 1.0, 2),
    (320.0, 2.0, 1),
  ]) {
    testWidgets('three presets use $columns column(s)', (tester) async {
      final texts = await mountHome(
        tester,
        english,
        width,
        scale,
        defaultMinutes: 30,
      );
      final buttons = [
        for (final minutes in [15, 25, 35])
          find
              .ancestor(
                of: find.text(texts.home.minuteLabel(minutes)),
                matching: find.byType(InkWell),
              )
              .first,
      ];
      final bounds = buttons.map(tester.getRect).toList();
      expect(
        bounds.map((rect) => rect.top).toSet(),
        hasLength((3 / columns).ceil()),
      );
      if (columns == 2) {
        expect(bounds.last.left, bounds.first.left);
        expect(bounds.last.right, bounds[1].right);
      }
    });
  }

  for (final (width, scale, inline) in [
    (560.0, 1.0, true),
    (320.0, 2.0, false),
  ]) {
    testWidgets('custom time opens its picker at ${scale}x', (tester) async {
      final texts = await mountHome(tester, english, width, scale);
      final title = texts.home.customSheetTitle;
      final recent = texts.home.recentCustomMinutes(25);
      final combined = find.text('$title · $recent');
      expect(combined, inline ? findsOneWidget : findsNothing);
      if (!inline) expect(find.text(recent), findsOneWidget);
      final button = inline ? combined : find.text(title);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, 25);
    });
  }

  for (final (width, scale, stacked) in [
    (440.0, 1.0, false),
    (320.0, 2.0, true),
  ]) {
    testWidgets('meal records open from the summary at ${scale}x', (
      tester,
    ) async {
      final texts = await mountHome(tester, english, width, scale);
      final tiles = find.byType(AppMetricTile);
      expect(tiles, findsNWidgets(3));
      final bounds = [for (var i = 0; i < 3; i++) tester.getRect(tiles.at(i))];
      final types = find.text(texts.home.stickerKindSummaryLabel);
      expectTextFits(tester, types);
      if (stacked) {
        expect(bounds.map((rect) => rect.left).toSet(), hasLength(1));
        expect(bounds.map((rect) => rect.top).toSet(), hasLength(3));
      } else {
        expect(lineCount(tester.renderObject<RenderParagraph>(types)), 2);
        expect(bounds.map((rect) => rect.top).toSet(), hasLength(1));
        expect(bounds.map((rect) => rect.height).toSet(), hasLength(1));
        for (final child in [find.byType(Icon), find.text('0')]) {
          final tops = [
            for (var i = 0; i < 3; i++)
              tester
                  .getTopLeft(find.descendant(of: tiles.at(i), matching: child))
                  .dy,
          ];
          expect(tops.toSet(), hasLength(1));
        }
      }

      await tester.ensureVisible(types);
      await tester.pump();
      await tester.tap(types);
      await tester.pumpAndSettle();
      expect(find.byType(MealHistoryScreen), findsOneWidget);
    });
  }
}

Future<AppTextBundle> mountHome(
  WidgetTester tester,
  Locale locale,
  double width,
  double scale, {
  int defaultMinutes = 25,
  ValueChanged<MealTimerConfig>? onConfigChanged,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: AppTexts.supportedLocales,
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: HomeScreen(
        config: MealTimerConfig.defaults().copyWith(
          duration: Duration(minutes: defaultMinutes),
          courseIngredientMode: CourseIngredientMode.off,
          keepScreenAwake: false,
          soundEnabled: false,
        ),
        mealProgressService: TestMealProgressService(),
        motivationMediaAvailable: false,
        onConfigChanged: onConfigChanged ?? (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return AppTexts.of(tester.element(find.byType(HomeScreen)));
}

void expectTextFits(
  WidgetTester tester,
  Finder finder, {
  bool singleLine = false,
}) {
  final text = tester.renderObject<RenderParagraph>(finder);
  expect(text.didExceedMaxLines, isFalse);
  // Wrapped selections may include spaces past the end of a visible line.
  final boxes = RegExp(r'\S+')
      .allMatches(text.text.toPlainText())
      .expand(
        (word) => text.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        ),
      );
  expect(boxes, isNotEmpty);
  for (final box in boxes) {
    expect(box.left, greaterThanOrEqualTo(-0.5));
    expect(box.right, lessThanOrEqualTo(text.size.width + 0.5));
  }
  if (singleLine) expect(lineCount(text), 1);
}

int lineCount(RenderParagraph text) => text
    .getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: text.text.toPlainText().length,
      ),
    )
    .map((box) => box.top)
    .toSet()
    .length;
