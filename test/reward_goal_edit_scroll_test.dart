import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/features/mealtime/models/meal_progress_snapshot.dart';
import 'package:timey_rider/features/mealtime/models/reward_goal.dart' as meal;
import 'package:timey_rider/features/mealtime/screens/reward_goal_screen.dart'
    as mealtime;
import 'package:timey_rider/models/activity_progress_snapshot.dart';
import 'package:timey_rider/models/reward_goal.dart' as activity;
import 'package:timey_rider/screens/reward_goal_screen.dart' as daily;
import 'package:timey_rider/services/local_activity_progress_service.dart';

import 'features/mealtime/helpers/meal_test_services.dart';

const _firstGoal = (name: 'Ice cream', stickers: 3);
const _secondGoal = (name: 'Zoo trip', stickers: 7);
const _goals = [_firstGoal, _secondGoal];

void main() {
  final screens = <String, Widget Function()>{
    'Daily activity': () => daily.RewardGoalScreen(
      activityProgressService: _ActivityProgressService(),
    ),
    'Mealtime': () => mealtime.RewardGoalScreen(
      mealProgressService: TestMealProgressService()
        ..snapshot = MealProgressSnapshot(
          history: const [],
          inventory: const [],
          activeRewardGoals: [
            for (final goal in _goals)
              meal.RewardGoal(
                id: goal.name,
                rewardText: goal.name,
                requiredStickerCount: goal.stickers,
                filledSlots: const [],
                createdAt: DateTime(2026),
                status: meal.RewardGoalStatus.active,
              ),
          ],
          earnedRewardGoals: const [],
          usedRewardGoals: const [],
        ),
    ),
  };

  for (final MapEntry(key: mode, value: buildScreen) in screens.entries) {
    testWidgets('$mode scrolls to the form when editing starts', (
      tester,
    ) async {
      await _pumpScreen(tester, buildScreen());

      await _tapGoalEditButton(tester, _firstGoal.name);

      _expectFormAtTop(tester, _firstGoal);
    });

    testWidgets(
      '$mode scrolls to the form when switching or reselecting goals',
      (tester) async {
        await _pumpScreen(tester, buildScreen());
        await _tapGoalEditButton(tester, _firstGoal.name);

        await _tapGoalEditButton(tester, _secondGoal.name, editing: true);
        _expectFormAtTop(tester, _secondGoal);

        await tester.tap(find.widgetWithText(ChoiceChip, '5'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5'))
              .selected,
          isTrue,
        );

        await _tapGoalEditButton(tester, _secondGoal.name, editing: true);
        _expectFormAtTop(tester, _secondGoal);
      },
    );
  }
}

Future<void> _pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(locale: const Locale('en'), home: screen),
  );
  await tester.pumpAndSettle();
}

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Future<void> _tapGoalEditButton(
  WidgetTester tester,
  String name, {
  bool editing = false,
}) async {
  final card = find.ancestor(of: find.text(name), matching: find.byType(Card));
  final editButton = find.descendant(
    of: card,
    matching: find.widgetWithText(OutlinedButton, 'Edit Goal'),
  );
  await tester.scrollUntilVisible(
    editButton,
    120,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  expect(editButton.hitTestable(), findsOneWidget);
  expect(
    _position(tester).pixels,
    greaterThan(_position(tester).minScrollExtent),
  );
  if (editing) {
    expect(find.byType(TextField).hitTestable(), findsNothing);
  }

  await tester.tap(editButton);
  await tester.pumpAndSettle();
}

void _expectFormAtTop(WidgetTester tester, ({String name, int stickers}) goal) {
  final position = _position(tester);
  expect(position.pixels, position.minScrollExtent);
  final field = find.byType(TextField).hitTestable();
  expect(field, findsOneWidget);
  expect(tester.widget<TextField>(field).controller!.text, goal.name);
  final countChip = find.widgetWithText(ChoiceChip, '${goal.stickers}');
  expect(tester.widget<ChoiceChip>(countChip).selected, isTrue);
}

class _ActivityProgressService extends LocalActivityProgressService {
  @override
  Future<ActivityProgressSnapshot> loadSnapshot() async =>
      ActivityProgressSnapshot(
        history: const [],
        inventory: const [],
        activeRewardGoals: [
          for (final goal in _goals)
            activity.RewardGoal(
              id: goal.name,
              rewardText: goal.name,
              requiredStickerCount: goal.stickers,
              filledSlots: const [],
              createdAt: DateTime(2026),
              status: activity.RewardGoalStatus.active,
            ),
        ],
        earnedRewardGoals: const [],
        usedRewardGoals: const [],
      );
}
