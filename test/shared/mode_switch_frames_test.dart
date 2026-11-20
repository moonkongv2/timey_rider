import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/app_mode.dart';
import 'package:timey_rider/navigation/mode_navigation_controller.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '${platform.name} direct switching never paints the selector in intermediate frames',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 640);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        final navigator = GlobalKey<NavigatorState>();
        final boundary = GlobalKey();
        final observer = _StackObserver();
        final switches = <AppMode, VoidCallback>{};
        await t.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              theme: ThemeData(platform: platform),
              navigatorKey: navigator,
              navigatorObservers: [observer],
              home: const Scaffold(backgroundColor: Color(0xFFF007B9)),
            ),
          ),
        );
        final controller = ModeNavigationController(
          navigator: navigator.currentState!,
          homeBuilder: (mode, onSwitch) {
            switches[mode] = onSwitch;
            return Scaffold(
              backgroundColor: mode == AppMode.mealtime
                  ? const Color(0xFF184F47)
                  : const Color(0xFF203E69),
            );
          },
        );
        addTearDown(controller.dispose);
        unawaited(controller.selectMode(AppMode.mealtime));
        await t.pumpAndSettle();
        final selector = observer.routes.first;
        var mode = AppMode.mealtime;
        for (var cycle = 0; cycle < 3; cycle++) {
          final destination = mode == AppMode.mealtime
              ? AppMode.daily
              : AppMode.mealtime;
          if (cycle < 2) {
            switches[mode]!();
          } else {
            unawaited(controller.selectMode(destination));
          }
          mode = destination;
          for (var frame = 0; frame <= 30; frame++) {
            await t.pump(Duration(milliseconds: frame == 0 ? 0 : 16));
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final selectorPixels = await t.runAsync(() async {
              final image = await render.toImage(pixelRatio: 1);
              final bytes = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!.buffer.asUint8List();
              var pixels = 0;
              for (var i = 0; i < bytes.length; i += 4) {
                if (bytes[i] == 0xF0 &&
                    bytes[i + 1] == 0x07 &&
                    bytes[i + 2] == 0xB9) {
                  pixels++;
                }
              }
              image.dispose();
              return pixels;
            });
            expect(
              selectorPixels,
              0,
              reason: '$platform switch $cycle frame $frame exposed selector',
            );
          }
          expect(observer.routes, hasLength(2));
          expect(observer.routes.first, same(selector));
          expect(
            observer.routes.last.settings.name,
            ModeNavigationController.homeRoute(mode),
          );
        }
        navigator.currentState!.pop();
        await t.pumpAndSettle();
        expect(observer.routes, [selector]);
      },
    );
  }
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
