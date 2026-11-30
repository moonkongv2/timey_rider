import 'package:flutter/material.dart';

import '../app_mode.dart';

/// Shared origin-mode routes. Session and purchase lifetimes remain at root.
class ModeNavigationController {
  ModeNavigationController({
    required this.navigator,
    required this.homeBuilder,
    this.canNavigate,
  });

  final NavigatorState navigator;
  final bool Function()? canNavigate;
  final Widget Function(AppMode mode, VoidCallback onSwitchMode) homeBuilder;
  Future<void> _commands = Future.value();
  int _request = 0;
  int _homeGeneration = 0;
  Route<void>? _homeRoute;
  bool _disposed = false;

  static String homeRoute(AppMode mode) => '/mode/${mode.name}/home';

  Future<void> _enqueue(VoidCallback command) {
    final request = ++_request;
    final next = _commands.then((_) async {
      if (_disposed ||
          !navigator.mounted ||
          request != _request ||
          canNavigate?.call() == false) {
        return;
      }
      command();
      await WidgetsBinding.instance.endOfFrame;
    });
    _commands = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  void _pushHome(AppMode mode, {bool replaceCurrentHome = false}) {
    final generation = ++_homeGeneration;
    final route = _ModeHomeRoute(
      instantEntry: replaceCurrentHome,
      reduceMotion:
          MediaQuery.maybeOf(navigator.context)?.disableAnimations ?? false,
      settings: RouteSettings(name: homeRoute(mode)),
      builder: (_) => homeBuilder(mode, () {
        if (!_isCurrentHome(generation) || _homeRoute?.isCurrent != true) {
          return;
        }
        _enqueue(() {
          if (!_isCurrentHome(generation) || _homeRoute?.isCurrent != true) {
            return;
          }
          _pushHome(
            mode == AppMode.mealtime ? AppMode.daily : AppMode.mealtime,
            replaceCurrentHome: true,
          );
        });
      }),
    );
    _homeRoute = route;
    if (replaceCurrentHome) {
      // Peer homes replace in place so the selector stays covered every frame.
      navigator.pushReplacement<void, void>(route);
    } else {
      navigator.push<void>(route);
    }
  }

  bool _isCurrentHome(int generation) =>
      generation == _homeGeneration && (_homeRoute?.isActive ?? false);

  Future<void> selectMode(AppMode mode) => _enqueue(() {
    if (_homeRoute?.isCurrent == true) {
      if (_homeRoute?.settings.name != homeRoute(mode)) {
        _pushHome(mode, replaceCurrentHome: true);
      }
      return;
    }
    navigator.popUntil((route) => route.isFirst);
    _pushHome(mode);
  });

  void _showSelector() {
    ++_homeGeneration;
    _homeRoute = null;
    navigator.popUntil((route) => route.isFirst);
  }

  Future<void> showSelector() => _enqueue(_showSelector);

  void _returnToHome(AppMode mode) {
    navigator.popUntil(
      (route) => route.settings.name == homeRoute(mode) || route.isFirst,
    );
    if (navigator.canPop()) return;
    _pushHome(mode);
  }

  Future<void> returnToHome(AppMode mode, {bool Function()? isCurrent}) =>
      _enqueue(() {
        if (isCurrent?.call() == false) return;
        _returnToHome(mode);
      });

  /// Also models opening a result from the selector: selector → home → result.
  Future<void> showResult(
    AppMode mode,
    Widget Function(VoidCallback onHome) resultBuilder, {
    bool Function()? isCurrent,
  }) => _enqueue(() {
    if (isCurrent?.call() == false) return;
    navigator.popUntil((route) => route.isFirst);
    _pushHome(mode);
    final generation = _homeGeneration;
    navigator.push<void>(
      MaterialPageRoute(
        settings: RouteSettings(name: '/mode/${mode.name}/result'),
        builder: (_) => resultBuilder(() {
          if (!_isCurrentHome(generation)) return;
          _enqueue(() {
            if (_isCurrentHome(generation)) _returnToHome(mode);
          });
        }),
      ),
    );
  });

  /// All real timers use the same origin-home contract as recovered results.
  Future<void> showTimer(
    AppMode mode,
    Widget Function() builder, {
    bool Function()? isCurrent,
  }) => _enqueue(() {
    if (isCurrent?.call() == false) return;
    navigator.popUntil((route) => route.isFirst);
    _pushHome(mode);
    navigator.push<void>(
      MaterialPageRoute(
        settings: RouteSettings(name: '/mode/${mode.name}/timer'),
        builder: (_) => builder(),
      ),
    );
  });

  void dispose() {
    _disposed = true;
    ++_request;
    ++_homeGeneration;
  }
}

class _ModeHomeRoute extends MaterialPageRoute<void> {
  _ModeHomeRoute({
    required this.reduceMotion,
    this.instantEntry = false,
    required super.builder,
    super.settings,
  });
  final bool reduceMotion;
  final bool instantEntry;
  @override
  Duration get transitionDuration =>
      reduceMotion || instantEntry ? Duration.zero : super.transitionDuration;
  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : super.reverseTransitionDuration;
}
