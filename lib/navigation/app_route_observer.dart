import 'package:flutter/material.dart';

class AppRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  final currentRoute = ValueNotifier<Route<dynamic>?>(null);
  final currentPage = ValueNotifier<PageRoute<dynamic>?>(null);

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);
    // Navigator notifications can occur during build. Publish after that frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      currentRoute.value = topRoute;
      // A popup leaves its host page onscreen.
      if (topRoute is PageRoute<dynamic>) currentPage.value = topRoute;
    });
  }
}

final appRouteObserver = AppRouteObserver();
