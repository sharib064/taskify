import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskify/models/reminder.dart';
import 'package:taskify/models/task.dart';
import 'package:taskify/services/task_store.dart';

Future<TaskStore> _store([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return TaskStore(await SharedPreferences.getInstance());
}

void main() {
  final today = DateTime(2026, 12, 8);
  final yesterday = DateTime(2026, 12, 7);

  test('saves and loads tasks', () async {
    final store = await _store();
    await store.saveTasks([
      Task(id: '1', title: 'Buy milk', date: today),
      Task(id: '2', title: 'Gym', date: today, done: true),
    ]);

    final loaded = store.loadTasks();

    expect(loaded.map((t) => t.title), ['Buy milk', 'Gym']);
    expect(loaded.map((t) => t.done), [false, true]);
    expect(loaded.first.date, today);
  });

  test('keeps finished tasks as history, off today\'s list', () async {
    final store = await _store();
    final finishedToday = Task(
      id: '4',
      title: 'Old, done today',
      date: yesterday,
    ).toggled(today.add(const Duration(hours: 9)));
    await store.saveTasks([
      Task(id: '1', title: 'Old open', date: yesterday),
      Task(id: '2', title: 'Old done', date: yesterday, done: true),
      Task(id: '3', title: 'Today done', date: today, done: true),
      finishedToday,
    ]);

    final loaded = store.loadTasks();

    expect(loaded.map((t) => t.id), ['1', '2', '3', '4']);
    expect(loaded.last.completedDay, today);
    expect(loaded.where((t) => t.isOnListFor(today)).map((t) => t.id), [
      '1',
      '3',
      '4',
    ]);
  });

  test('reopening a task clears when it was finished', () {
    final done = Task(id: '1', title: 'x', date: today).toggled(today);
    expect(done.completedAt, today);
    expect(done.toggled(today).completedAt, isNull);
  });

  test('ignores corrupt task data', () async {
    final store = await _store({'tasks.v1': 'not json'});
    expect(store.loadTasks(), isEmpty);
  });

  test('reminders default to one per slot and round-trip', () async {
    final store = await _store();
    final defaults = store.loadReminders();
    expect(defaults.map((r) => r.slot), ReminderSlot.values);
    expect(defaults.every((r) => r.enabled), isTrue);

    final changed = [
      for (final r in defaults)
        r.slot == ReminderSlot.evening
            ? r.copyWith(hour: 19, minute: 30, enabled: false)
            : r,
    ];
    await store.saveReminders(changed);

    final evening = store.loadReminders().firstWhere(
      (r) => r.slot == ReminderSlot.evening,
    );
    expect((evening.hour, evening.minute, evening.enabled), (19, 30, false));
  });
}
