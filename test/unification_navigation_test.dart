import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timey_rider/app.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/development/fake_mode_shell_service.dart';
import 'package:timey_rider/development/unification_preview.dart';
import 'package:timey_rider/models/activity_timer_config.dart';
import 'package:timey_rider/models/activity_progress_snapshot.dart';
import 'package:timey_rider/navigation/mode_navigation_controller.dart';
import 'package:timey_rider/screens/home_screen.dart';
import 'package:timey_rider/services/local_activity_progress_service.dart';
import 'package:timey_rider/services/local_settings_service.dart';
import 'package:timey_rider/shared/widgets/mode_home_header.dart';
import 'package:timey_rider/theme/app_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'sentinel': 'preserve'}));

  testWidgets('W01 selection precedes onboarding and shares fake profile', (
    tester,
  ) async {
    final service = FakeModeShellService();
    addTearDown(service.dispose);
    await _pumpPreview(tester, service: service);
    expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboardingScreen')), findsNothing);

    await _select(tester, AppMode.daily);
    expect(find.byKey(const ValueKey('onboardingScreen')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboardingSkipButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '하루');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('previewHome_daily')), findsOneWidget);
    await _switch(tester);
    await _select(tester, AppMode.mealtime);
    expect(find.byKey(const ValueKey('previewHome_mealtime')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(service.childName, '하루');
    expect(service.hasSeenOnboarding, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'sentinel'});
    expect(prefs.getString('sentinel'), 'preserve');

    // A new app root always selects first, even with an existing fake profile.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await _pumpPreview(tester, service: service);
    expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
    await _select(tester, AppMode.daily);
    expect(find.byKey(const ValueKey('previewHome_daily')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboardingScreen')), findsNothing);
  });

  testWidgets('warm resume preserves result route and navigator identity', (
    tester,
  ) async {
    await _pumpPreview(tester);
    await _select(tester, AppMode.daily);
    await tester.tap(find.byKey(const ValueKey('previewResultButton')));
    await tester.pumpAndSettle();
    final context = tester.element(
      find.byKey(const ValueKey('previewResult_daily')),
    );
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    final after = tester.element(
      find.byKey(const ValueKey('previewResult_daily')),
    );
    expect(ModalRoute.of(after), same(route));
    expect(Navigator.of(after), same(navigator));
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(Navigator), findsOneWidget);
  });

  for (final mode in AppMode.values) {
    testWidgets('W02/W09 ${mode.name} result returns to origin home', (
      tester,
    ) async {
      final observer = _StackObserver();
      await _pumpPreview(tester, observer: observer);
      await _select(tester, mode);
      await tester.tap(find.byKey(const ValueKey('previewResultButton')));
      await tester.pumpAndSettle();
      expect(observer.routes.map((route) => route.settings.name), [
        '/',
        ModeNavigationController.homeRoute(mode),
        '/mode/${mode.name}/result',
      ]);
      await tester.tap(find.byKey(const ValueKey('previewResultHomeButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('previewHome_${mode.name}')), findsOneWidget);
      expect(observer.routes.length, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
      expect(observer.routes.length, 1);
    });
  }

  testWidgets('home switching 100 times keeps only selector and one home', (
    tester,
  ) async {
    final observer = _StackObserver();
    await _pumpPreview(tester, observer: observer);
    final selectorRoute = observer.routes.single;
    await _select(tester, AppMode.daily);
    for (var i = 0; i < 100; i++) {
      await _switch(tester);
      expect(observer.routes.length, 2);
      expect(observer.routes.first, same(selectorRoute));
      expect(find.byType(ModeHomeHeader), findsOneWidget);
      expect(find.byKey(const ValueKey('modeSelectionScreen')), findsNothing);
      final mode = i.isEven ? AppMode.mealtime : AppMode.daily;
      expect(find.byKey(ValueKey('previewHome_${mode.name}')), findsOneWidget);
      final homeRoute = observer.routes.last;
      await _select(tester, mode);
      expect(observer.routes.last, same(homeRoute));
    }
  });

  testWidgets('late home and result callbacks cannot undo a mode switch', (
    tester,
  ) async {
    await _pumpPreview(tester);
    await _select(tester, AppMode.daily);
    final oldSwitch = tester
        .widget<ModeHomeHeader>(find.byType(ModeHomeHeader))
        .onSwitchMode;
    await tester.tap(find.byKey(const ValueKey('previewResultButton')));
    await tester.pumpAndSettle();
    final oldHome = tester
        .widget<FilledButton>(
          find.byKey(const ValueKey('previewResultHomeButton')),
        )
        .onPressed!;
    await tester.tap(find.byKey(const ValueKey('previewResultHomeButton')));
    await tester.pumpAndSettle();
    await _switch(tester);
    await _select(tester, AppMode.mealtime);
    oldHome();
    oldSwitch();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('previewHome_mealtime')), findsOneWidget);
  });

  testWidgets('system back to selector invalidates old route callbacks', (
    tester,
  ) async {
    final observer = _StackObserver();
    await _pumpPreview(tester, observer: observer);
    await _select(tester, AppMode.daily);
    final oldSwitch = tester
        .widget<ModeHomeHeader>(find.byType(ModeHomeHeader))
        .onSwitchMode;
    await tester.tap(find.byKey(const ValueKey('previewResultButton')));
    await tester.pumpAndSettle();
    final oldHome = tester
        .widget<FilledButton>(
          find.byKey(const ValueKey('previewResultHomeButton')),
        )
        .onPressed!;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    oldHome();
    oldSwitch();
    await tester.pumpAndSettle();
    expect(observer.routes.length, 1);
    expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('selectMode_mealtime')));
    oldHome();
    oldSwitch();
    await tester.pumpAndSettle();
    expect(observer.routes.length, 2);
    expect(find.byKey(const ValueKey('previewHome_mealtime')), findsOneWidget);
  });

  testWidgets('queued rapid selections resolve to one latest home', (
    tester,
  ) async {
    final observer = _StackObserver();
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        navigatorObservers: [observer],
        home: const Scaffold(),
      ),
    );
    final navigation = ModeNavigationController(
      navigator: key.currentState!,
      homeBuilder: (mode, _) => Scaffold(body: Text(mode.name)),
    );
    addTearDown(navigation.dispose);
    for (var i = 0; i < 20; i++) {
      navigation.selectMode(AppMode.values[i % 2]);
    }
    await tester.pumpAndSettle();
    expect(observer.routes.length, 2);
    expect(find.text('daily'), findsOneWidget);
  });

  testWidgets(
    'W09 selector result reconstructs home and system back uses origin',
    (tester) async {
      final observer = _StackObserver();
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          navigatorObservers: [observer],
          home: const Scaffold(),
        ),
      );
      final navigation = ModeNavigationController(
        navigator: key.currentState!,
        homeBuilder: (mode, _) => Scaffold(body: Text('${mode.name} home')),
      );
      addTearDown(navigation.dispose);
      navigation.showResult(
        AppMode.mealtime,
        (onHome) => Scaffold(
          body: TextButton(onPressed: onHome, child: const Text('home')),
        ),
      );
      await tester.pumpAndSettle();
      expect(observer.routes.length, 3);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('mealtime home'), findsOneWidget);
      navigation.showSelector();
      await tester.pumpAndSettle();
      navigation.returnToHome(AppMode.daily);
      await tester.pumpAndSettle();
      expect(observer.routes.length, 2);
      expect(find.text('daily home'), findsOneWidget);
    },
  );

  testWidgets('app preview never calls production settings or progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      TimeyRiderApp(
        settingsService: _UnusedSettings(),
        activityProgressService: _UnusedProgress(),
        initialConfig: ActivityTimerConfig.defaults(),
        initialHasSeenOnboarding: false,
        showSplashOnStart: false,
        enableUnificationPreview: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('modeSelectionScreen')), findsOneWidget);
    await _select(tester, AppMode.mealtime);
    expect(find.byKey(const ValueKey('onboardingScreen')), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('existing Daily home exposes only an injected switch callback', (
    tester,
  ) async {
    var switches = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          config: ActivityTimerConfig.defaults(),
          activityProgressService: LocalActivityProgressService(),
          onConfigChanged: (_) {},
          onSwitchMode: () => switches++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('switchModeButton')));
    expect(switches, 1);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  for (final size in [const Size(390, 844), const Size(1024, 768)]) {
    testWidgets('selector fits $size with large text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpPreview(tester);
      expect(tester.takeException(), isNull);
      await _select(tester, AppMode.mealtime);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _select(WidgetTester tester, AppMode mode) async {
  final header = find.byType(ModeHomeHeader);
  if (header.evaluate().isNotEmpty) {
    final button = find.descendant(
      of: find.byKey(ValueKey('modeSegment_${mode.name}')),
      matching: find.byType(TextButton),
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
  } else {
    final action = find.byKey(ValueKey('modeEntryAction_${mode.name}'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
  }
  await tester.pumpAndSettle();
}

Future<void> _switch(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('switchModeButton')));
  await tester.pumpAndSettle();
}

Future<void> _pumpPreview(
  WidgetTester tester, {
  FakeModeShellService? service,
  _StackObserver? observer,
}) async {
  final profile =
      service ?? FakeModeShellService(childName: '하루', hasSeenOnboarding: true);
  if (service == null) addTearDown(profile.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ko'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      navigatorObservers: [if (observer != null) observer],
      home: UnificationPreview(service: profile),
    ),
  );
  await tester.pumpAndSettle();
}

class _StackObserver extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = routes.indexOf(oldRoute!);
    routes[index] = newRoute!;
  }
}

class _UnusedSettings extends LocalSettingsService {
  @override
  Future<void> saveHasSeenOnboarding(bool value) =>
      throw StateError('production settings called');

  @override
  Future<void> saveConfig(ActivityTimerConfig config) =>
      throw StateError('production settings called');
}

class _UnusedProgress extends LocalActivityProgressService {
  @override
  Future<ActivityProgressSnapshot> loadSnapshot() =>
      throw StateError('production progress called');
}
