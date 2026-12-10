import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/features/mealtime/l10n/app_texts.dart' as meal;
import 'package:timey_rider/features/mealtime/screens/user_guide_screen.dart'
    as meal;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/screens/mode_selection_screen.dart';
import 'package:timey_rider/screens/user_guide_screen.dart' as daily;
import 'package:timey_rider/shared/l10n/mode_texts.dart';
import 'package:timey_rider/shared/profile/shared_app_controller.dart';
import 'package:timey_rider/shared/profile/shared_app_scope.dart';
import 'package:timey_rider/shared/session/session_texts.dart';
import 'package:timey_rider/shared/widgets/mode_home_header.dart';
import 'package:timey_rider/shared/widgets/timer_home_button.dart';

Widget localized(Locale locale, Widget child) => MaterialApp(
  locale: locale,
  supportedLocales: AppTexts.supportedLocales,
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: child,
);

void main() {
  test('Korean timer cancellation identifies the session being kept', () {
    const locale = Locale('ko');
    expect(AppTexts.forLocale(locale).home.activeTimerKeepButton, '타이머 유지');
    expect(
      meal.AppTexts.forLocale(locale).home.activeTimerKeepButton,
      '타이머 유지',
    );
  });

  for (final locale in AppTexts.supportedLocales) {
    final id = locale.toLanguageTag();
    final texts = ModeTexts.forLocale(locale);

    test('$id shares canonical terms and preserves dynamic copy inputs', () {
      final daily = AppTexts.forLocale(locale);
      final mealtime = meal.AppTexts.forLocale(locale);
      expect(daily.mode, same(mealtime.mode));
      expect(daily.mode, same(texts));
      expect(daily.common.home, texts.timerHome);
      expect(mealtime.common.home, texts.timerHome);
      expect(daily.common.appTitle, 'Timey Rider');
      expect(mealtime.common.appTitle, 'Timey Rider');
      for (final mode in AppMode.values) {
        expect(texts.switchTo(texts.title(mode)), contains(texts.title(mode)));
        expect(
          texts.currentMode(texts.title(mode)),
          contains(texts.title(mode)),
        );
        expect(
          texts.settingsTitle(texts.title(mode)),
          contains(texts.title(mode)),
        );
      }
      expect(daily.purchase.parentGateQuestion(7, 9), contains('7'));
      expect(daily.purchase.parentGateQuestion(7, 9), contains('9'));
      const price = r'R$ 9,90';
      expect(daily.purchase.vehiclePackPriceLabel(price), contains(price));
      expect(mealtime.purchases.vehiclePackBuyButton(price), contains(price));
      expect(mealtime.avatarSetup.intro, daily.avatarSetup.intro);
      expect(mealtime.avatarSetup.privacyNote, daily.avatarSetup.privacyNote);
      expect(mealtime.avatarSetup.uploadButton, daily.avatarSetup.uploadButton);
      expect(
        mealtime.home.activeTimerCancelButton,
        daily.home.activeTimerCancelButton,
      );
      expect(
        mealtime.home.activeTimerKeepButton,
        daily.home.activeTimerKeepButton,
      );
      expect(daily.home.activeTimerCancelButton, isNot(daily.common.cancel));
      expect(daily.home.activeTimerKeepButton, isNot(daily.common.cancel));
      expect(
        daily.home.activeTimerKeepButton,
        isNot(daily.home.activeTimerCancelButton),
      );
      expect(
        daily.home.activeTimerKeepButton,
        isNot(daily.home.activeTimerResumeButton),
      );
      expect(
        mealtime.home.activeTimerCancelButton,
        isNot(mealtime.common.cancel),
      );
      expect(
        mealtime.home.activeTimerKeepButton,
        isNot(mealtime.common.cancel),
      );
      expect(
        mealtime.home.activeTimerKeepButton,
        isNot(mealtime.home.activeTimerCancelButton),
      );
      expect(
        mealtime.home.activeTimerKeepButton,
        isNot(mealtime.home.activeTimerResumeButton),
      );
      expect(
        mealtime.userGuide.whatIsYamyamItems.first,
        contains('Timey Rider'),
      );
      expect(
        mealtime.userGuide.whatIsYamyamTitle,
        isNot(contains('Yamyam Rider')),
      );
      final sharedCopy = [
        texts.selectorTitle,
        texts.selectorSubtitle,
        texts.selectorFootnote,
        texts.mealtimeBadgeSemantics,
        texts.timerHomeSemantics,
        texts.openTimer,
        texts.openPausedTimer,
        texts.chooseSticker,
        texts.timeIsUp,
        daily.home.activeTimerKeepButton,
        daily.home.activeTimerCancelButton,
        mealtime.home.activeTimerKeepButton,
        mealtime.home.activeTimerCancelButton,
        ...texts.sharedModesGuideItems,
        ...texts.timerExitGuideItems,
      ];
      for (final copy in sharedCopy) {
        expect(copy.trim(), isNotEmpty);
        expect(copy, isNot(contains(r'$')));
        if (locale.languageCode != 'ko') {
          expect(RegExp('[가-힣]').hasMatch(copy), isFalse);
        }
      }
    });

    testWidgets('$id selector labels and actions use the resolved locale', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final semantics = t.ensureSemantics();
      final selected = <AppMode>[];
      await t.pumpWidget(
        localized(locale, ModeSelectionScreen(onModeSelected: selected.add)),
      );
      await t.pumpAndSettle();
      expect(find.text(texts.selectorTitle), findsOneWidget);
      for (final mode in AppMode.values) {
        final card = find.byKey(ValueKey('selectMode_${mode.name}'));
        await t.ensureVisible(card);
        await t.pumpAndSettle();
        final data = t.getSemantics(card).getSemanticsData();
        expect(data.label, texts.entrySemantics(mode));
        expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
        await t.tap(card);
        await t.pumpAndSettle();
      }
      expect(selected, AppMode.values);
      expect(t.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('$id S1, B2, timer home and busy semantics stay localized', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final semantics = t.ensureSemantics();
      var mode = AppMode.mealtime;
      var exits = 0;
      var busy = false;
      late StateSetter update;
      await t.pumpWidget(
        localized(
          locale,
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              final session = SessionTexts(context);
              expect(session.modeTitle(mode), texts.title(mode));
              expect(session.home, texts.timerHome);
              expect(session.saveError, texts.saveError);
              expect(session.wait, texts.wait);
              expect(session.timeIsUp, texts.timeIsUp);
              expect(session.openTimer, texts.openTimer);
              return Scaffold(
                body: ListView(
                  children: [
                    ModeHomeHeader(
                      mode: mode,
                      onSwitchMode: () => setState(() {
                        mode = mode == AppMode.mealtime
                            ? AppMode.daily
                            : AppMode.mealtime;
                      }),
                    ),
                    TimerHomeButton(onPressed: () => exits++, busy: busy),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(texts.mealtimeBadge), findsNothing);
      final mealSegment = find.byKey(const ValueKey('modeSegment_mealtime'));
      expect(
        t.getSemantics(mealSegment).getSemanticsData().label,
        contains(texts.currentMode(texts.mealtimeTitle)),
      );
      expect(
        t
            .getSemantics(mealSegment)
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        ui.Tristate.isTrue,
      );
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await t.pumpAndSettle();
      expect(mode, AppMode.daily);
      expect(find.byKey(const ValueKey('mealtimeSubBrand')), findsNothing);
      await t.tap(find.byKey(const ValueKey('switchModeButton')));
      await t.pumpAndSettle();
      expect(mode, AppMode.mealtime);
      final home = find.byKey(const ValueKey('timerHomeButton'));
      await t.ensureVisible(home);
      await t.pumpAndSettle();
      expect(
        t.getSemantics(home).getSemanticsData().label,
        texts.timerHomeSemantics,
      );
      await t.tap(home);
      expect(exits, 1);
      update(() => busy = true);
      await t.pump();
      expect(t.getSemantics(home).getSemanticsData().label, texts.wait);
      expect(
        t
            .getSemantics(home)
            .getSemanticsData()
            .hasAction(ui.SemanticsAction.tap),
        isFalse,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    });

    for (final mode in AppMode.values) {
      testWidgets(
        '$id ${mode.name} guide distinguishes unified and legacy navigation',
        (t) async {
          final owner = SharedAppController(
            openDatabase: () async =>
                throw StateError('Guide must not open storage'),
            documentsDirectory: () async => Directory.systemTemp,
          );
          addTearDown(owner.dispose);
          final guide = mode == AppMode.daily
              ? const daily.UserGuideScreen()
              : const meal.UserGuideScreen();
          final oldCopy = mode == AppMode.daily
              ? AppTexts.forLocale(locale).userGuide.exitResumeItems
              : meal.AppTexts.forLocale(locale).userGuide.exitResumeItems;
          await t.pumpWidget(localized(locale, guide));
          await t.scrollUntilVisible(find.text(oldCopy.first), 250);
          await t.pumpAndSettle();
          expect(find.text(oldCopy.first), findsOneWidget);
          await t.pumpWidget(const SizedBox.shrink());
          await t.pumpWidget(
            SharedAppScope(controller: owner, child: localized(locale, guide)),
          );
          await t.scrollUntilVisible(
            find.text(texts.sharedModesGuideTitle),
            250,
          );
          await t.pumpAndSettle();
          expect(find.text(texts.sharedModesGuideTitle), findsOneWidget);
          await t.scrollUntilVisible(
            find.text(texts.timerExitGuideItems.first),
            250,
          );
          await t.pumpAndSettle();
          expect(find.text(texts.timerExitGuideItems.first), findsOneWidget);
          expect(find.text(oldCopy.first), findsNothing);
          expect(owner.isReady, isFalse);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  test('unknown locale falls back to English; pt resolves Brazilian copy', () {
    expect(ModeTexts.forLocale(const Locale('fr')), same(ModeTexts.en));
    expect(ModeTexts.forLocale(const Locale('pt')), same(ModeTexts.ptBr));
  });
}
