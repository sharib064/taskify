import 'package:flutter_test/flutter_test.dart';
import 'package:taskify/models/reminder.dart';
import 'package:taskify/services/reminder_plan.dart';

void main() {
  final reminders = Reminder.defaults(); // 8:00, 13:00, 18:00, 21:00

  Map<ReminderSlot, DateTime> plan(DateTime now, int open) => {
    for (final p in planReminders(
      now: now,
      openTasks: open,
      reminders: reminders,
    ))
      p.slot: p.at,
  };

  test('no open tasks: only the morning reminder', () {
    final p = plan(DateTime(2026, 12, 8, 7), 0);
    expect(p.keys, [ReminderSlot.morning]);
    expect(p[ReminderSlot.morning], DateTime(2026, 12, 8, 8));
  });

  test('open tasks: passed slots move to tomorrow, later ones stay today', () {
    final p = plan(DateTime(2026, 12, 8, 14), 2);
    expect(p, {
      ReminderSlot.morning: DateTime(2026, 12, 9, 8),
      ReminderSlot.afternoon: DateTime(2026, 12, 9, 13),
      ReminderSlot.evening: DateTime(2026, 12, 8, 18),
      ReminderSlot.night: DateTime(2026, 12, 8, 21),
    });
  });

  test('a slot at exactly now is scheduled for tomorrow', () {
    final p = plan(DateTime(2026, 12, 8, 18), 1);
    expect(p[ReminderSlot.evening], DateTime(2026, 12, 9, 18));
  });

  test('rolls over month end', () {
    final p = plan(DateTime(2026, 12, 31, 22), 1);
    expect(p[ReminderSlot.morning], DateTime(2027, 1, 1, 8));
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
    expect(items.map((p) => p.slot), isNot(contains(ReminderSlot.night)));
    final evening = items.firstWhere((p) => p.slot == ReminderSlot.evening);
    expect(evening.body, 'You still have 3 open tasks.');
    expect(evening.repeatDaily, isFalse);
    expect(items.first.repeatDaily, isTrue);
  });
}
