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
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timey_rider/models/active_activity_timer_session.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/navigation/app_route_observer.dart';
import 'package:timey_rider/services/timer_audio_service.dart';
import 'package:timey_rider/shared/session/active_session_coordinator.dart';
import 'package:timey_rider/shared/session/session_alarm_notice.dart';
import 'package:timey_rider/shared/storage/local_state_database.dart';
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

  testWidgets('large localized Daily headings wrap on a narrow home', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    for (final locale in [const Locale('es'), const Locale('pt', 'BR')]) {
      final heading = AppTexts.forLocale(
        locale,
      ).home.dailyActivitiesTitle('하루');
      await t.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppTexts.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ModeHomeHeader(
                  mode: AppMode.daily,
                  onSwitchMode: () {},
                  heading: heading,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(heading),
          matching: find.byType(RichText),
        ),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: heading);
    }
  });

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
      '${locale.toLanguageTag()} alarm action is readable and keyboard accessible',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 568);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        late LocalStateDatabase database;
        late ActiveSessionCoordinator owner;
        var clock = DateTime.utc(2026, 11, 30);
        await t.runAsync(() async {
          sqfliteFfiInit();
          database = await LocalStateDatabase.open(
            path: inMemoryDatabasePath,
            factory: databaseFactoryFfiNoIsolate,
          );
          owner = ActiveSessionCoordinator(
            database,
            now: () => clock,
            audio: const NoopTimerAudioService(),
          );
          final session = await owner.prepare(
            AppMode.daily,
            ActiveActivityTimerSession.encodeConfig(
              ActivityTimerConfig.defaults().copyWith(soundEnabled: true),
            ),
          );
          final generation = session.attach();
          await owner.begin(session, generation);
          session.detach(generation);
          clock = clock.add(const Duration(hours: 1));
          owner.refreshFromClock();
          await owner.pendingCommands;
        });
        addTearDown(() async {
          await owner.close();
          await database.close();
        });

        final theme = AppTheme.light();
        await t.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: AppTexts.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            navigatorObservers: [appRouteObserver],
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: Stack(
                children: [
                  child!,
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SessionAlarmNotice(owner: owner),
                  ),
                ],
              ),
            ),
            home: const Scaffold(),
          ),
        );
        await t.pumpAndSettle();

        final semantics = t.ensureSemantics();
        try {
          final button = find.byKey(const ValueKey('sessionAlarmMute'));
          final label = ModeTexts.forLocale(locale).mute;
          expect(t.getSemantics(button).label, contains(label));
          expect(button.hitTestable(), findsOneWidget);
          final bounds = t.getRect(button);
          expect(bounds.height, greaterThanOrEqualTo(48));
          expect(bounds.right, lessThanOrEqualTo(320));
          final foreground = t
              .widget<TextButton>(button)
              .style!
              .foregroundColor!
              .resolve({})!;
          expect(
            contrast(foreground, theme.colorScheme.surfaceContainerHigh),
            greaterThanOrEqualTo(4.5),
          );
          final focus = Focus.of(t.element(find.text(label)));
          focus.requestFocus();
          await t.pump();
          expect(focus.hasPrimaryFocus, isTrue);
          await t.runAsync(() async {
            await t.sendKeyEvent(LogicalKeyboardKey.enter);
            await owner.pendingCommands;
          });
          await t.pumpAndSettle();
          expect(owner.active?.alarmAcknowledged, isTrue);
          expect(button, findsNothing);
          expect(t.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
