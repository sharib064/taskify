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

  testWidgets('undo brings a deleted task back', (tester) async {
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

    // Earlier days stay off today's list; unfinished work is only offered.
    expect(find.text('Old done'), findsNothing);
    expect(find.text('1 unfinished task from earlier'), findsOneWidget);
    expect(find.text('0 of 1 done'), findsOneWidget);

    await tester.drag(find.text('Today task'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Today task'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Today task'), findsOneWidget);
    expect(store.loadTasks().map((t) => t.id), ['a', 'b', 'c']);
  });

  group('earlier unfinished tasks', () {
    final now = DateTime(2026, 12, 8, 10);
    final yesterday = DateTime(2026, 12, 7);

    Future<TaskStore> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = TaskStore(await SharedPreferences.getInstance());
      await store.saveTasks([
        Task(id: 'a', title: 'Old open', date: yesterday),
        Task(id: 'c', title: 'Today task', date: dayOf(now)),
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
      return store;
    }

    testWidgets('"Add to today" brings them in as new tasks', (tester) async {
      final store = await open(tester);

      await tester.tap(find.text('Add to today'));
      await tester.pumpAndSettle();

      expect(find.text('1 unfinished task from earlier'), findsNothing);
      expect(find.text('Old open'), findsOneWidget);
      expect(find.text('0 of 2 done'), findsOneWidget);
      final tasks = store.loadTasks();
      expect(tasks, hasLength(3));
      // The original stays in the history, settled and not done.
      expect(tasks.first.settled, isTrue);
      expect(tasks.first.done, isFalse);
      expect(tasks.last.title, 'Old open');
      expect(tasks.last.date, dayOf(now));
    });

    testWidgets('"Skip these" drops them without adding', (tester) async {
      final store = await open(tester);

      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(find.text('Unfinished from earlier'), findsOneWidget);
      await tester.tap(find.text('Skip these'));
      await tester.pumpAndSettle();

      expect(find.text('1 unfinished task from earlier'), findsNothing);
      expect(find.text('Old open'), findsNothing);
      expect(store.loadTasks(), hasLength(2));
      expect(store.loadTasks().first.settled, isTrue);
    });

    testWidgets('unticked tasks stay on offer', (tester) async {
      final store = await open(tester);

      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      // Nothing picked, so neither button does anything.
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add 0 to today'),
            )
            .onPressed,
        isNull,
      );
      expect(store.loadTasks().first.settled, isFalse);
    });
  });

  testWidgets('past task titles are offered as one-tap suggestions', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 8, 10);
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    await store.saveTasks([
      Task(id: '1', title: 'Buy milk', date: DateTime(2026, 12, 1), done: true),
      Task(id: '2', title: 'Buy milk', date: DateTime(2026, 12, 3), done: true),
      Task(id: '3', title: 'Gym', date: DateTime(2026, 12, 3), done: true),
      Task(id: '4', title: 'Gym', date: dayOf(now)),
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

    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    expect(find.text('From your past tasks'), findsOneWidget);
    // "Gym" is already planned for today, so only "Buy milk" is offered.
    expect(find.widgetWithText(ActionChip, 'Gym'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'Buy milk'));
    await tester.pumpAndSettle();

    expect(
      find.text('1 added. Add another, or swipe down when done.'),
      findsOneWidget,
    );
    // Used once, it is no longer suggested.
    expect(find.text('From your past tasks'), findsNothing);
    final added = store.loadTasks().last;
    expect(
      (added.title, added.date, added.done),
      ('Buy milk', dayOf(now), false),
    );
  });

  testWidgets('a task typed in lower case is saved with a capital', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      TaskifyApp(store: store, reminderService: ReminderService()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Type a task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'call the bank');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add task'));
    await tester.pumpAndSettle();

    expect(store.loadTasks().single.title, 'Call the bank');
  });

  testWidgets('a custom reminder can be added, edited and deleted', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          store: store,
          reminderService: ReminderService(),
          clock: () => DateTime(2026, 12, 8, 10),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reminders'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add custom reminder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'After lunch');
    await tester.tap(find.text('Every day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add reminder'));
    await tester.pumpAndSettle();

    expect(find.text('After lunch'), findsOneWidget);
    expect(find.text('Every day'), findsOneWidget);
    var custom = store.loadReminders().where((r) => r.isCustom).single;
    expect((custom.name, custom.onlyWhenOpen), ('After lunch', false));

    // Tapping the card edits it.
    await tester.tap(find.text('After lunch'));
    await tester.pumpAndSettle();
    expect(find.text('Edit reminder'), findsOneWidget);
    await tester.tap(find.text('When tasks are open'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    custom = store.loadReminders().where((r) => r.isCustom).single;
    expect(custom.onlyWhenOpen, isTrue);

    await tester.tap(find.text('After lunch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete reminder'));
    await tester.pumpAndSettle();
    expect(find.text('After lunch'), findsNothing);
    expect(store.loadReminders(), hasLength(4));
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
