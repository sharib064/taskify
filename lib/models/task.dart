/// A single to-do item planned for a given day.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.date,
    this.done = false,
    this.completedAt,
    this.settled = false,
  });

  final String id;
  final String title;

  /// The day the task was planned for (midnight, local time).
  final DateTime date;
  final bool done;

  /// When the task was ticked off. Null while open, and for tasks finished
  /// before this was recorded.
  final DateTime? completedAt;

  /// True once the user has dealt with this task after its day passed
  /// unfinished: added again to a later day, or skipped. A settled task is no
  /// longer offered as a leftover but stays in the history as not done.
  final bool settled;

  /// The day the task was finished, assuming its planned day if unknown.
  DateTime? get completedDay => done ? dayOf(completedAt ?? date) : null;

  /// Whether today's list shows it: tasks planned or finished today. Older
  /// tasks are history, or leftovers the user may choose to add again.
  bool isOnListFor(DateTime today) => date == today || completedDay == today;

  /// An unfinished task from an earlier day the user hasn't dealt with yet.
  bool isLeftover(DateTime today) => !done && !settled && date.isBefore(today);

  /// Ticks the task off at [now], or reopens it.
  Task toggled(DateTime now) => Task(
    id: id,
    title: title,
    date: date,
    done: !done,
    completedAt: done ? null : now,
    settled: settled,
  );

  /// This task marked as dealt with.
  Task asSettled() => Task(
    id: id,
    title: title,
    date: date,
    done: done,
    completedAt: completedAt,
    settled: true,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'date': dateKey(date),
    'done': done,
    if (completedAt case final at?) 'completedAt': at.toIso8601String(),
    if (settled) 'settled': true,
  };

  factory Task.fromJson(Map<String, Object?> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String,
    date: DateTime.parse(json['date'] as String),
    done: json['done'] as bool? ?? false,
    completedAt: switch (json['completedAt']) {
      final String at => DateTime.tryParse(at),
      _ => null,
    },
    settled: json['settled'] as bool? ?? false,
  );
}

/// [title] trimmed, with its first letter upper-cased: "call mom" becomes
/// "Call mom". The rest is left as the user wrote it.
String tidyTitle(String title) {
  final t = title.trim();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Midnight of the day [time] falls on.
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// `yyyy-MM-dd` for [day], parsed back by [DateTime.parse] as local midnight.
String dateKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
