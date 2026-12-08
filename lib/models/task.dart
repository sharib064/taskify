/// A single to-do item planned for a given day.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.date,
    this.done = false,
    this.completedAt,
  });

  final String id;
  final String title;

  /// The day the task was planned for (midnight, local time).
  final DateTime date;
  final bool done;

  /// When the task was ticked off. Null while open, and for tasks finished
  /// before this was recorded.
  final DateTime? completedAt;

  /// The day the task was finished, assuming its planned day if unknown.
  DateTime? get completedDay => done ? dayOf(completedAt ?? date) : null;

  /// Whether today's list shows it: open tasks from any day, plus tasks
  /// planned or finished today. Older finished tasks are history only.
  bool isOnListFor(DateTime today) =>
      !done || date == today || completedDay == today;

  /// Ticks the task off at [now], or reopens it.
  Task toggled(DateTime now) => Task(
    id: id,
    title: title,
    date: date,
    done: !done,
    completedAt: done ? null : now,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'date': dateKey(date),
    'done': done,
    if (completedAt case final at?) 'completedAt': at.toIso8601String(),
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
  );
}

/// Midnight of the day [time] falls on.
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// `yyyy-MM-dd` for [day], parsed back by [DateTime.parse] as local midnight.
String dateKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
