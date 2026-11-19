import 'dart:ui' as ui;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/shared/widgets/mode_home_header.dart';
import 'package:timey_rider/shared/widgets/timer_home_button.dart';
import 'package:timey_rider/shared/widgets/session_banner_actions.dart';
import 'package:timey_rider/shared/l10n/mode_texts.dart';
import 'package:timey_rider/theme/app_colors.dart';
import 'package:timey_rider/theme/app_theme.dart';
import 'package:timey_rider/navigation/mode_navigation_controller.dart';

double contrast(Color a, Color b) {
  final values = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (values.last + .05) / (values.first + .05);
}

void main() {
  testWidgets('reduced motion uses zero-duration shared home routes', (
    t,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    final navigation = ModeNavigationController(
      navigator: key.currentState!,
      homeBuilder: (mode, onSwitch) => Scaffold(
        body: ModeHomeHeader(mode: mode, onSwitchMode: onSwitch),
      ),
    );
    unawaited(navigation.selectMode(AppMode.mealtime));
    await t.pumpAndSettle();
    var context = t.element(find.byType(ModeHomeHeader));
    expect(ModalRoute.of(context)!.transitionDuration, Duration.zero);
    await t.tap(find.byKey(const ValueKey('switchModeButton')));
    await t.pumpAndSettle();
    context = t.element(find.byType(ModeHomeHeader));
    expect(
      ModalRoute.of(context)!.settings.name,
      ModeNavigationController.homeRoute(AppMode.daily),
    );
    expect(ModalRoute.of(context)!.transitionDuration, Duration.zero);
    navigation.dispose();
  });

  test(
    'shared entry/header text and selected outline meet contrast targets',
    () {
      for (final pair in [
        (AppColors.brown900, AppColors.orangeDeep),
        (AppColors.white, AppColors.brown900),
        (AppColors.brown700, AppColors.cream),
        (AppColors.brown500, AppColors.yellow),
        (AppColors.brown900, AppColors.creamDark),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      expect(
        contrast(AppColors.brown700, AppColors.surfaceWarm),
        greaterThanOrEqualTo(3),
      );
    },
  );

  testWidgets(
    'S1 keyboard focus identifies destination; Tab and Enter switch',
    (t) async {
      final semantics = t.ensureSemantics();
      var mode = AppMode.mealtime;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: StatefulBuilder(
            builder: (context, update) => Scaffold(
              body: ModeHomeHeader(
                mode: mode,
                onSettings: () {},
                onSwitchMode: () => update(() {
                  mode = mode == AppMode.mealtime
                      ? AppMode.daily
                      : AppMode.mealtime;
                }),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final selected = find.byKey(const ValueKey('modeSegment_mealtime'));
      expect(
        t.getSemantics(selected).getSemanticsData().flagsCollection.isFocused,
        ui.Tristate.isTrue,
      );
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final focusedButton = t.widget<TextButton>(
        find.byKey(const ValueKey('switchModeButton')),
      );
      final focusOutline = focusedButton.style!.side!.resolve({
        WidgetState.focused,
      })!;
      expect(focusOutline.width, 2);
      expect(
        contrast(focusOutline.color, AppColors.creamDark),
        greaterThanOrEqualTo(3),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(mode, AppMode.daily);
      semantics.dispose();
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final locale in AppTexts.supportedLocales) {
      testWidgets(
        '${platform.name} ${locale.toLanguageTag()} timer home scales without clipping',
        (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = const Size(320, 568);
          addTearDown(t.view.resetDevicePixelRatio);
          addTearDown(t.view.resetPhysicalSize);
          for (final scale in [1.0, 1.3, 2.0, 3.2]) {
            await t.pumpWidget(
              MaterialApp(
                theme: AppTheme.light().copyWith(platform: platform),
                locale: locale,
                supportedLocales: AppTexts.supportedLocales,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    appBar: AppBar(
                      toolbarHeight: TimerHomeButton.preferredHeight(context),
                      leadingWidth: TimerHomeButton.preferredWidth(context),
                      leading: TimerHomeButton(onPressed: () {}),
                    ),
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '$locale $scale');
            final target = t.getRect(
              find.byKey(const ValueKey('timerHomeButton')),
            );
            expect(target.width, greaterThanOrEqualTo(48));
            expect(target.height, greaterThanOrEqualTo(48));
            expect(target.right, lessThanOrEqualTo(320));
            final paragraph = t.renderObject<RenderParagraph>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('timerHomeButton')),
                    matching: find.byType(RichText),
                  )
                  .last,
            );
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: paragraph.text
                    .toPlainText(includeSemanticsLabels: false)
                    .length,
              ),
            );
            for (final box in boxes) {
              expect(
                box.bottom,
                lessThanOrEqualTo(paragraph.size.height + 1),
                reason: '$locale $scale clipped label',
              );
            }
          }
        },
      );
    }
  }

  for (final locale in AppTexts.supportedLocales) {
    testWidgets(
      '${locale.toLanguageTag()} banner contrast, bounded height and all recovery actions',
      (t) async {
        final texts = ModeTexts.forLocale(locale);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        for (final size in [
          const Size(320, 568),
          const Size(834, 1194),
          const Size(1194, 834),
        ]) {
          t.view.physicalSize = size;
          var taps = 0;
          await t.pumpWidget(
            MaterialApp(
              key: ValueKey(size),
              theme: AppTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: Column(
                children: [
                  const Expanded(child: Placeholder()),
                  Material(
                    child: SessionBannerActions(
                      actions: [
                        for (final label in [
                          '${texts.mealtimeTitle} · ${texts.arrived}',
                          texts.results(3),
                          texts.mute,
                        ])
                          TextButton(
                            onPressed: () => taps++,
                            child: Text(label),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final panel = find.byType(SessionBannerActions);
          expect(
            t.getSize(panel).height,
            lessThanOrEqualTo(size.height * .4 + 1),
          );
          final buttons = find.byType(TextButton);
          for (var i = 0; i < 3; i++) {
            await t.ensureVisible(buttons.at(i));
            await t.pumpAndSettle();
            final foreground = TextButtonTheme.of(
              t.element(buttons.at(i)),
            ).style!.foregroundColor!.resolve({})!;
            expect(
              contrast(foreground, AppColors.white),
              greaterThanOrEqualTo(4.5),
            );
            expect(t.getSize(buttons.at(i)).height, greaterThanOrEqualTo(48));
            await t.tap(buttons.at(i));
            await t.pumpAndSettle();
          }
          expect(taps, 3);
        }
      },
    );
  }
}
