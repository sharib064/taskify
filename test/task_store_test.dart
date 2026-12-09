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
    // Older unfinished work isn't on the list until the user adds it.
    expect(loaded.where((t) => t.isOnListFor(today)).map((t) => t.id), [
      '3',
      '4',
    ]);
    expect(loaded.where((t) => t.isLeftover(today)).map((t) => t.id), ['1']);
  });

  test('a settled task stops being a leftover and survives a reload', () async {
    final store = await _store();
    final open = Task(id: '1', title: 'Old open', date: yesterday);
    await store.saveTasks([open, open.asSettled().toggled(today)]);

    final loaded = store.loadTasks();

    expect(loaded.first.isLeftover(today), isTrue);
    expect(loaded.last.settled, isTrue);
    expect(loaded.last.isLeftover(today), isFalse);
    // Toggling keeps it settled.
    expect(loaded.last.toggled(today).settled, isTrue);
    expect(open.asSettled().isLeftover(today), isFalse);
  });

  test('titles get a capital first letter and nothing else changes', () {
    expect(tidyTitle('call the bank'), 'Call the bank');
    expect(tidyTitle('  buy iPhone case '), 'Buy iPhone case');
    expect(tidyTitle('Already fine'), 'Already fine');
    expect(tidyTitle('3 emails to send'), '3 emails to send');
    expect(tidyTitle('éclair run'), 'Éclair run');
    expect(tidyTitle('   '), '');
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

  test('custom reminders are saved after the built-in ones', () async {
    final store = await _store();
    final custom = const Reminder.custom(
      id: 100,
      name: 'After lunch',
      hour: 14,
      minute: 30,
      onlyWhenOpen: false,
    );
    await store.saveReminders([...store.loadReminders(), custom]);

    final loaded = store.loadReminders();

    expect(loaded, hasLength(5));
    expect(loaded.take(4).map((r) => r.slot), ReminderSlot.values);
    final back = loaded.last;
    expect(back.isCustom, isTrue);
    expect(
      (back.id, back.name, back.hour, back.minute, back.onlyWhenOpen),
      (100, 'After lunch', 14, 30, false),
    );
  });

  test('reminders saved before custom ones existed still load', () async {
    final store = await _store({
      'reminders.v1':
          '[{"slot":"night","hour":22,"minute":15,"enabled":false}]',
    });

    final loaded = store.loadReminders();

    expect(loaded, hasLength(4));
    final night = loaded.last;
    expect((night.hour, night.minute, night.enabled), (22, 15, false));
    expect(loaded.first.hour, ReminderSlot.morning.defaultHour);
  });

  test('bad or duplicate custom reminders are dropped', () async {
    final store = await _store({
      'reminders.v1':
          '[{"id":100,"hour":9,"minute":0},'
          '{"id":100,"hour":10,"minute":0},'
          '{"id":2,"hour":11,"minute":0},'
          '{"id":101,"minute":0}]',
    });

    final custom = store.loadReminders().where((r) => r.isCustom).toList();

    expect(custom.map((r) => (r.id, r.hour)), [(100, 9)]);
  });
}
