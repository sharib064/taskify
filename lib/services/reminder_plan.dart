import '../models/reminder.dart';

/// One notification to schedule.
class PlannedReminder {
  const PlannedReminder({
    required this.slot,
    required this.at,
    required this.title,
    required this.body,
    this.repeatDaily = false,
  });

  final ReminderSlot slot;

  /// Local wall-clock time of the first delivery.
  final DateTime at;
  final String title;
  final String body;
  final bool repeatDaily;
}

/// Works out which reminders to schedule, given the time [now] and the number
/// of [openTasks].
///
/// Each enabled slot is scheduled at its next occurrence: later today, or
/// tomorrow if today's time has passed.
/// * The morning reminder always repeats daily.
/// * Afternoon, evening and night check-ins happen only while tasks are open.
///   Scheduling them for tomorrow too means unfinished tasks still get nudges
///   on a day the app isn't opened.
List<PlannedReminder> planReminders({
  required DateTime now,
  required int openTasks,
  required List<Reminder> reminders,
}) {
  final plan = <PlannedReminder>[];
  for (final r in reminders.where((r) => r.enabled)) {
    final checkIn = r.slot.isCheckIn;
    if (checkIn && openTasks == 0) continue;
    var at = DateTime(now.year, now.month, now.day, r.hour, r.minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, r.hour, r.minute);
    }
    plan.add(
      PlannedReminder(
        slot: r.slot,
        at: at,
        title: checkIn ? '${r.slot.label} check-in' : 'Good morning',
        body: !checkIn
            ? 'Take a minute to plan today\'s tasks.'
            : openTasks == 1
            ? 'You still have 1 open task.'
            : 'You still have $openTasks open tasks.',
        repeatDaily: !checkIn,
      ),
    );
  }
  return plan;
}
