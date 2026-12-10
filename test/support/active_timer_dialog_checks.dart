import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'active_timer_card_checks.dart';

final _dialog = find.byType(AlertDialog);
final _keepButton = find.descendant(
  of: _dialog,
  matching: find.byType(TextButton),
);
final _confirmButton = find.descendant(
  of: _dialog,
  matching: find.byType(FilledButton),
);

Future<void> expectActiveTimerCancelFlow(
  WidgetTester tester, {
  required String keepLabel,
  required String confirmLabel,
  required Future<void> Function() expectPreserved,
  required Future<void> Function() expectCanceled,
  required String reason,
  bool testImplicitDismissals = false,
  Future<void> Function()? settleAfterCancel,
}) async {
  Future<void> openDialog() async {
    expect(activeTimerCancel, findsOneWidget, reason: reason);
    await Scrollable.ensureVisible(
      tester.element(activeTimerCancel),
      alignment: 0.5,
    );
    await tester.pump();
    expect(activeTimerCancel.hitTestable(), findsOneWidget, reason: reason);
    await tester.tap(activeTimerCancel);
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget, reason: reason);
  }

  await openDialog();
  final screen =
      Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio);
  for (final (button, label) in [
    (_keepButton, keepLabel),
    (_confirmButton, confirmLabel),
  ]) {
    final bounds = tester.getRect(button);
    expectRectInside(bounds, screen, reason: reason);
    expect(button.hitTestable(), findsOneWidget, reason: reason);
    expectUnclippedLabel(tester, button, label, bounds, reason: reason);
  }
  expect(
    tester.getRect(_keepButton).overlaps(tester.getRect(_confirmButton)),
    isFalse,
    reason: reason,
  );
  expect(tester.takeException(), isNull, reason: reason);

  Future<void> verifyDismissed() async {
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing, reason: reason);
    expect(activeTimerCard, findsOneWidget, reason: reason);
    await expectPreserved();
  }

  await tester.tap(_keepButton);
  await verifyDismissed();
  if (testImplicitDismissals) {
    await openDialog();
    await tester.binding.handlePopRoute();
    await verifyDismissed();

    await openDialog();
    await tester.tapAt(const Offset(2, 2));
    await verifyDismissed();
  }

  await openDialog();
  await tester.tap(_confirmButton);
  if (settleAfterCancel == null) {
    await tester.pumpAndSettle();
  } else {
    await settleAfterCancel();
  }
  expect(_dialog, findsNothing, reason: reason);
  expect(activeTimerCard, findsNothing, reason: reason);
  expect(tester.takeException(), isNull, reason: reason);
  await expectCanceled();
}
