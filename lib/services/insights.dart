import '../models/task.dart';

/// The span of time the analysis page looks at.
enum InsightPeriod {
  day('Day'),
  month('Month'),
  year('Year');

  const InsightPeriod(this.label);

  final String label;

  /// The first day of the period containing [anchor], and the first day after.
  (DateTime, DateTime) rangeOf(DateTime anchor) => switch (this) {
    day => (dayOf(anchor), DateTime(anchor.year, anchor.month, anchor.day + 1)),
    month => (
      DateTime(anchor.year, anchor.month),
      DateTime(anchor.year, anchor.month + 1),
    ),
    year => (DateTime(anchor.year), DateTime(anchor.year + 1)),
  };

  /// [anchor] moved by [steps] whole periods (negative goes back).
  DateTime shift(DateTime anchor, int steps) => switch (this) {
    day => DateTime(anchor.year, anchor.month, anchor.day + steps),
    month => DateTime(anchor.year, anchor.month + steps),
    year => DateTime(anchor.year + steps),
  };

  /// The period one level finer, used to drill into a chart bar.
  InsightPeriod? get finer => switch (this) {
    day => null,
    month => day,
    year => month,
  };
}

/// Which tasks the analysis list shows.
enum TaskFilter {
  all('All'),
  done('Done'),
  open('Not done'),
  carriedOver('Carried over');

  const TaskFilter(this.label);

  final String label;

  bool matches(Task task, DateTime today) => switch (this) {
    all => true,
    done => task.done,
    open => !task.done,
    carriedOver => wasCarriedOver(task, today),
  };
}

/// Whether [task] slipped past the day it was planned for: finished on a later
/// day, or still open after its day ended.
bool wasCarriedOver(Task task, DateTime today) =>
    task.completedDay?.isAfter(task.date) ?? task.date.isBefore(today);

/// Planned-versus-done counts for a stretch of time.
class Tally {
  const Tally({this.planned = 0, this.done = 0, this.carriedOver = 0});

  final int planned;
  final int done;
  final int carriedOver;

  int get open => planned - done;

  /// Share of planned tasks that are done, from 0 to 1; 0 when none planned.
  double get rate => planned == 0 ? 0 : done / planned;
}

/// One bar of the chart: a day of a month, or a month of a year.
class Bucket {
  const Bucket(this.start, this.tally);

  final DateTime start;
  final Tally tally;
}

/// Tasks planned within [period] around [anchor], newest day first; tasks of
/// the same day keep the order they were added in.
List<Task> tasksIn(List<Task> tasks, InsightPeriod period, DateTime anchor) {
  final (start, end) = period.rangeOf(anchor);
  final picked = tasks.indexed
      .where((e) => !e.$2.date.isBefore(start) && e.$2.date.isBefore(end))
      .toList();
  // List.sort isn't stable, so the original index breaks ties.
  picked.sort((a, b) {
    final byDay = b.$2.date.compareTo(a.$2.date);
    return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
  });
  return [for (final (_, t) in picked) t];
}

Tally tally(Iterable<Task> tasks, DateTime today) {
  var planned = 0, done = 0, carried = 0;
  for (final t in tasks) {
    planned++;
    if (t.done) done++;
    if (wasCarriedOver(t, today)) carried++;
  }
  return Tally(planned: planned, done: done, carriedOver: carried);
}

/// Chart bars for [period]: one per day of a month, or per month of a year.
/// A day has no chart, so it gets none.
List<Bucket> bucketsFor(
  List<Task> periodTasks,
  InsightPeriod period,
  DateTime anchor,
  DateTime today,
) {
  final finer = period.finer;
  if (finer == null) return [];
  final (start, end) = period.rangeOf(anchor);
  final starts = <DateTime>[
    for (var s = start; s.isBefore(end); s = finer.shift(s, 1)) s,
  ];
  int indexOf(DateTime date) => switch (period) {
    InsightPeriod.month => date.day - 1,
    _ => date.month - 1,
  };
  final groups = [for (final _ in starts) <Task>[]];
  for (final t in periodTasks) {
    groups[indexOf(t.date)].add(t);
  }
  return [
    for (final (i, s) in starts.indexed) Bucket(s, tally(groups[i], today)),
  ];
}
