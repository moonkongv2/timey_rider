import 'package:flutter/widgets.dart';
import 'shared_app_controller.dart';

/// Installed above the application's sole Navigator so pushed routes share the same owner.
class SharedAppScope extends InheritedNotifier<SharedAppController> {
  const SharedAppScope({
    super.key,
    required SharedAppController controller,
    required super.child,
  }) : super(notifier: controller);
  SharedAppController get controller => notifier!;
  static SharedAppController of(BuildContext context) => maybeOf(context)!;
  static SharedAppController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SharedAppScope>()?.controller;
  static SharedAppController? read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<SharedAppScope>()?.widget
              as SharedAppScope?)
          ?.controller;
}
