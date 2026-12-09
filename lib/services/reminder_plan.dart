import '../models/reminder.dart';

/// One notification to schedule.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.isCheckIn,
    this.repeatDaily = false,
  });

  /// The notification id, from [Reminder.id].
  final int id;

  /// Local wall-clock time of the first delivery.
  final DateTime at;
  final String title;
  final String body;

  /// Whether it only exists while tasks are open.
  final bool isCheckIn;
  final bool repeatDaily;
}

/// Works out which reminders to schedule, given the time [now] and the number
/// of [openTasks].
///
/// Each enabled reminder is scheduled at its next occurrence: later today, or
/// tomorrow if today's time has passed.
/// * Reminders that always fire (the morning one, and custom ones set to every
///   day) repeat daily.
/// * Check-ins (afternoon, evening, night, and custom ones set to "only when
///   tasks are open") are planned only while tasks are open. Scheduling them
///   for tomorrow too means unfinished tasks still get nudges on a day the app
///   isn't opened.
List<PlannedReminder> planReminders({
  required DateTime now,
  required int openTasks,
  required List<Reminder> reminders,
}) {
  final plan = <PlannedReminder>[];
  for (final r in reminders.where((r) => r.enabled)) {
    final checkIn = r.isCheckIn;
    if (checkIn && openTasks == 0) continue;
    var at = DateTime(now.year, now.month, now.day, r.hour, r.minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, r.hour, r.minute);
    }
    plan.add(
      PlannedReminder(
        id: r.id,
        at: at,
        title: _title(r),
        body: !checkIn
            ? 'Take a minute to plan today\'s tasks.'
            : openTasks == 1
            ? 'You still have 1 open task.'
            : 'You still have $openTasks open tasks.',
        isCheckIn: checkIn,
        repeatDaily: !checkIn,
      ),
    );
  }
  return plan;
}

String _title(Reminder r) {
  if (r.isCustom) {
    // A name the user chose is shown as is.
    if (r.name.trim().isNotEmpty) return r.name.trim();
    return r.isCheckIn ? 'Task check-in' : 'Reminder';
  }
  return r.isCheckIn ? '${r.label} check-in' : 'Good morning';
}
