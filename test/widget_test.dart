import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskify/main.dart';
import 'package:taskify/models/task.dart';
import 'package:taskify/screens/home_screen.dart';
import 'package:taskify/services/reminder_service.dart';
import 'package:taskify/services/task_store.dart';

void main() {
  testWidgets('add, complete and delete a task', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    // ReminderService is a no-op off Android/iOS, so the test host is safe.
    await tester.pumpWidget(
      TaskifyApp(store: store, reminderService: ReminderService()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Plan your day'), findsOneWidget);

    await tester.tap(find.text('Type a task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Call the bank');
    await tester.pump(); // Let the Add button enable itself.
    await tester.tap(find.widgetWithText(FilledButton, 'Add task'));
    await tester.pumpAndSettle();
    expect(
      find.text('1 added. Add another, or swipe down when done.'),
      findsOneWidget,
    );

    // Close the sheet.
    Navigator.of(tester.element(find.byType(TextField))).pop();
    await tester.pumpAndSettle();

    expect(find.text('Call the bank'), findsOneWidget);
    expect(find.text('0 of 1 done'), findsOneWidget);

    await tester.tap(find.text('Call the bank'));
    await tester.pumpAndSettle();
    expect(find.text('All done for today 🎉'), findsOneWidget);
    expect(store.loadTasks().single.done, isTrue);

    await tester.drag(find.text('Call the bank'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Call the bank'), findsNothing);
    expect(find.text('Plan your day'), findsOneWidget);
    expect(store.loadTasks(), isEmpty);
  });

  testWidgets('undo brings a deleted task back; old open tasks carry over', (
    tester,
  ) async {
    // A fixed clock, so the test can't flake when run around midnight.
    final now = DateTime(2026, 12, 8, 10);
    final today = dayOf(now);
    final yesterday = DateTime(2026, 12, 7);
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    await store.saveTasks([
      Task(id: 'a', title: 'Old open', date: yesterday),
      Task(id: 'b', title: 'Old done', date: yesterday, done: true),
      Task(id: 'c', title: 'Today task', date: today),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          store: store,
          reminderService: ReminderService(),
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Finished tasks from yesterday are gone; open ones are labelled.
    expect(find.text('Old done'), findsNothing);
    expect(find.text('Old open'), findsOneWidget);
    expect(find.text('From yesterday'), findsOneWidget);
    expect(find.text('0 of 2 done'), findsOneWidget);

    await tester.drag(find.text('Today task'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Today task'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Today task'), findsOneWidget);
    expect(store.loadTasks().map((t) => t.id), ['a', 'b', 'c']);
  });

  testWidgets('progress page shows past days and filters tasks', (
    tester,
  ) async {
    // Tall enough that the whole list is laid out, so "not shown" checks hold.
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 12, 8, 10);
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    await store.saveTasks([
      Task(
        id: 'a',
        title: 'Pay rent',
        date: DateTime(2026, 12, 1),
      ).toggled(DateTime(2026, 12, 1, 9)),
      Task(id: 'b', title: 'Book dentist', date: DateTime(2026, 12, 2)),
      Task(id: 'c', title: 'Old trip', date: DateTime(2026, 11, 20)),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          store: store,
          reminderService: ReminderService(),
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Progress'));
    await tester.pumpAndSettle();

    // This month: December only.
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('Pay rent'), findsOneWidget);
    expect(find.text('Old trip'), findsNothing);

    await tester.tap(find.text('Not done 1'));
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsNothing);
    expect(find.text('Book dentist'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Old trip'), findsOneWidget);

    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All 3'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 done'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'rent');
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
    expect(find.text('Book dentist'), findsNothing);
  });
}
