import 'package:flutter_test/flutter_test.dart';
import 'package:taskify/models/reminder.dart';
import 'package:taskify/services/reminder_plan.dart';

void main() {
  final reminders = Reminder.defaults(); // 8:00, 13:00, 18:00, 21:00

  int id(ReminderSlot slot) => slot.notificationId;

  Map<int, DateTime> plan(DateTime now, int open, [List<Reminder>? list]) => {
    for (final p in planReminders(
      now: now,
      openTasks: open,
      reminders: list ?? reminders,
    ))
      p.id: p.at,
  };

  test('no open tasks: only the morning reminder', () {
    final p = plan(DateTime(2026, 12, 8, 7), 0);
    expect(p.keys, [id(ReminderSlot.morning)]);
    expect(p[id(ReminderSlot.morning)], DateTime(2026, 12, 8, 8));
  });

  test('open tasks: passed slots move to tomorrow, later ones stay today', () {
    final p = plan(DateTime(2026, 12, 8, 14), 2);
    expect(p, {
      id(ReminderSlot.morning): DateTime(2026, 12, 9, 8),
      id(ReminderSlot.afternoon): DateTime(2026, 12, 9, 13),
      id(ReminderSlot.evening): DateTime(2026, 12, 8, 18),
      id(ReminderSlot.night): DateTime(2026, 12, 8, 21),
    });
  });

  test('a slot at exactly now is scheduled for tomorrow', () {
    final p = plan(DateTime(2026, 12, 8, 18), 1);
    expect(p[id(ReminderSlot.evening)], DateTime(2026, 12, 9, 18));
  });

  test('rolls over month end', () {
    final p = plan(DateTime(2026, 12, 31, 22), 1);
    expect(p[id(ReminderSlot.morning)], DateTime(2027, 1, 1, 8));
  });

  test('disabled slots are skipped and the body counts open tasks', () {
    final list = [
      for (final r in reminders)
        r.slot == ReminderSlot.night ? r.copyWith(enabled: false) : r,
    ];
    final items = planReminders(
      now: DateTime(2026, 12, 8, 7),
      openTasks: 3,
      reminders: list,
    );
    expect(items.map((p) => p.id), isNot(contains(id(ReminderSlot.night))));
    final evening = items.firstWhere((p) => p.id == id(ReminderSlot.evening));
    expect(evening.body, 'You still have 3 open tasks.');
    expect(evening.repeatDaily, isFalse);
    expect(items.first.repeatDaily, isTrue);
  });

  group('custom reminders', () {
    final lunch = const Reminder.custom(
      id: 100,
      name: 'After lunch',
      hour: 14,
      minute: 30,
    );
    final daily = const Reminder.custom(
      id: 101,
      hour: 7,
      minute: 15,
      onlyWhenOpen: false,
    );

    test('check-in at their own time, only while tasks are open', () {
      final now = DateTime(2026, 12, 8, 9);
      expect(plan(now, 0, [lunch]), isEmpty);

      final items = planReminders(now: now, openTasks: 2, reminders: [lunch]);
      expect(items.single.at, DateTime(2026, 12, 8, 14, 30));
      expect(items.single.title, 'After lunch');
      expect(items.single.body, 'You still have 2 open tasks.');
      expect(items.single.isCheckIn, isTrue);
      expect(items.single.repeatDaily, isFalse);
    });

    test('"every day" ones fire with nothing open and repeat', () {
      final items = planReminders(
        now: DateTime(2026, 12, 8, 9),
        openTasks: 0,
        reminders: [daily],
      );
      expect(items.single.at, DateTime(2026, 12, 9, 7, 15));
      expect(items.single.title, 'Reminder');
      expect(items.single.isCheckIn, isFalse);
      expect(items.single.repeatDaily, isTrue);
    });

    test('mix with the built-in ones without clashing ids', () {
      final all = [...reminders, lunch, daily];
      final ids = planReminders(
        now: DateTime(2026, 12, 8, 6),
        openTasks: 1,
        reminders: all,
      ).map((p) => p.id);
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, containsAll([100, 101]));
    });

    test('new ids are free and start at 100', () {
      expect(Reminder.nextCustomId(reminders), 100);
      expect(Reminder.nextCustomId([...reminders, lunch, daily]), 102);
    });
  });
}
