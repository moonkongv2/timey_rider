import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

final activeTimerCard = find.byKey(const ValueKey('activeTimerResumeCard'));
final activeTimerCancel = find.byKey(const ValueKey('activeTimerCancelButton'));
final activeTimerResume = find.byKey(const ValueKey('activeTimerResumeButton'));

typedef ActiveTimerCardCase = ({
  Size size,
  double scale,
  bool stacked,
  double? innerWidth,
});

Iterable<ActiveTimerCardCase> activeTimerCardCases(
  Locale locale, {
  bool unified = false,
}) sync* {
  yield (
    size: const Size(360, 800),
    scale: 1.0,
    // Ahem also makes the six-letter English label exceed its 84dp slot.
    stacked: ['en', 'es', 'pt'].contains(locale.languageCode),
    innerWidth: null,
  );
  if (locale.languageCode == 'en') {
    yield (
      size: const Size(375, 800),
      scale: 1.0,
      stacked: false,
      innerWidth: null,
    );
  }
  for (final (width, scale) in [
    (360.0, 1.3),
    (320.0, 1.0),
    (320.0, 1.3),
    (320.0, 2.0),
  ]) {
    yield (
      size: Size(width, 800),
      scale: scale,
      stacked: true,
      innerWidth: null,
    );
  }
  if (locale.languageCode != 'ja') return;
  for (final width in [279.0, 280.0, 281.0]) {
    for (final scale in [1.2, 1.24, 1.25, 1.26]) {
      yield (
        size: Size(width + (unified ? 56 : 64), 800),
        scale: scale,
        stacked: width < 280 || scale >= 1.25,
        innerWidth: width,
      );
    }
  }
}

Future<void> expectActiveTimerCardLayout(
  WidgetTester tester, {
  required String cancelLabel,
  required String resumeLabel,
  required ActiveTimerCardCase layout,
  required String reason,
}) async {
  expect(tester.takeException(), isNull, reason: reason);
  expect(activeTimerCancel, findsOneWidget, reason: reason);
  expect(activeTimerResume, findsOneWidget, reason: reason);
  final cancelRect = tester.getRect(activeTimerCancel);
  final resumeRect = tester.getRect(activeTimerResume);
  if (layout.innerWidth case final width?) {
    expect(
      resumeRect.right - cancelRect.left,
      closeTo(width, 0.01),
      reason: reason,
    );
  }
  final cancelSurface = find.descendant(
    of: activeTimerCancel,
    matching: find.byType(Material),
  );
  final resumeSurface = find.descendant(
    of: activeTimerResume,
    matching: find.byType(InkWell),
  );
  if (layout.stacked) {
    expect(
      cancelRect.bottom,
      lessThanOrEqualTo(resumeRect.top),
      reason: reason,
    );
  } else {
    expect(cancelRect.right, lessThan(resumeRect.left), reason: reason);
    final left = tester.getRect(cancelSurface);
    final right = tester.getRect(resumeSurface);
    expect(left.center.dy, closeTo(right.center.dy, 1), reason: reason);
    expect(left.height, closeTo(right.height, 1), reason: reason);
  }

  for (final (button, hitArea, label) in [
    (activeTimerCancel, activeTimerCancel, cancelLabel),
    (activeTimerResume, resumeSurface, resumeLabel),
  ]) {
    await tester.ensureVisible(button);
    await tester.pump();
    expect(hitArea.hitTestable(), findsOneWidget, reason: reason);
    final bounds = tester.getRect(hitArea);
    expect(bounds.width, greaterThanOrEqualTo(48), reason: reason);
    expect(bounds.height, greaterThanOrEqualTo(48), reason: reason);
    final screen = Offset.zero & layout.size;
    expectRectInside(bounds, screen, reason: reason);
    expectUnclippedLabel(tester, button, label, bounds, reason: reason);
    expect(tester.takeException(), isNull, reason: reason);
  }
}

void expectRectInside(Rect rect, Rect bounds, {required String reason}) {
  expect(rect.left, greaterThanOrEqualTo(bounds.left - 0.01), reason: reason);
  expect(rect.top, greaterThanOrEqualTo(bounds.top - 0.01), reason: reason);
  expect(rect.right, lessThanOrEqualTo(bounds.right + 0.01), reason: reason);
  expect(rect.bottom, lessThanOrEqualTo(bounds.bottom + 0.01), reason: reason);
}

void expectUnclippedLabel(
  WidgetTester tester,
  Finder button,
  String label,
  Rect bounds, {
  required String reason,
}) {
  expect(
    find.descendant(of: button, matching: find.text(label)),
    findsOneWidget,
    reason: reason,
  );
  final richText = find.descendant(
    of: button,
    matching: find.byWidgetPredicate(
      (widget) => widget is RichText && widget.text.toPlainText() == label,
    ),
  );
  final paragraph = tester.renderObject<RenderParagraph>(richText);
  expect(paragraph.didExceedMaxLines, isFalse, reason: reason);
  final textBounds = tester.getRect(richText);
  expectRectInside(textBounds, bounds, reason: reason);
  for (final word in RegExp(r'\S+').allMatches(label)) {
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: word.start, extentOffset: word.end),
    );
    expect(boxes, isNotEmpty, reason: reason);
    for (final box in boxes) {
      expectRectInside(
        box.toRect().shift(textBounds.topLeft),
        textBounds.inflate(0.5),
        reason: reason,
      );
    }
  }
}
