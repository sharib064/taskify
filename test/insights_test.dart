import 'package:flutter_test/flutter_test.dart';
import 'package:taskify/models/task.dart';
import 'package:taskify/services/insights.dart';

void main() {
  final today = DateTime(2026, 12, 8);

  Task task(String id, DateTime date, {DateTime? doneAt}) {
    final t = Task(id: id, title: id, date: date);
    return doneAt == null ? t : t.toggled(doneAt);
  }

  final tasks = [
    task('nov', DateTime(2026, 11, 30), doneAt: DateTime(2026, 11, 30, 9)),
    task('early', DateTime(2026, 12, 1), doneAt: DateTime(2026, 12, 1, 18)),
    task('late', DateTime(2026, 12, 1), doneAt: DateTime(2026, 12, 3, 8)),
    task('slipped', DateTime(2026, 12, 2)),
    task('today', today),
    task('lastYear', DateTime(2025, 6, 15), doneAt: DateTime(2025, 6, 15)),
  ];

  test('periods cover whole days, months and years', () {
    expect(InsightPeriod.day.rangeOf(DateTime(2026, 12, 31, 22)), (
      DateTime(2026, 12, 31),
      DateTime(2027, 1, 1),
    ));
    expect(InsightPeriod.month.rangeOf(today), (
      DateTime(2026, 12),
      DateTime(2027, 1),
    ));
    expect(
      InsightPeriod.month.shift(DateTime(2026, 1, 31), -1),
      DateTime(2025, 12),
    );
    expect(InsightPeriod.year.shift(today, 1), DateTime(2027));
  });

  test('tallies a month, newest first', () {
    final dec = tasksIn(tasks, InsightPeriod.month, today);
    expect(dec.map((t) => t.id), ['today', 'slipped', 'early', 'late']);

    final t = tally(dec, today);
    expect((t.planned, t.done, t.open, t.carriedOver), (4, 2, 2, 2));
    expect(t.rate, 0.5);
  });

  test('filters split done, open and carried-over tasks', () {
    final dec = tasksIn(tasks, InsightPeriod.month, today);
    List<String> ids(TaskFilter f) => [
      for (final t in dec)
        if (f.matches(t, today)) t.id,
    ];

    expect(ids(TaskFilter.all), hasLength(4));
    expect(ids(TaskFilter.done), ['early', 'late']);
    expect(ids(TaskFilter.open), ['today', 'slipped']);
    // Finished two days late, and still open after its day.
    expect(ids(TaskFilter.carriedOver), ['slipped', 'late']);
  });

  test('a month has a bar per day, a year a bar per month', () {
    final dec = tasksIn(tasks, InsightPeriod.month, today);
    final days = bucketsFor(dec, InsightPeriod.month, today, today);
    expect(days, hasLength(31));
    expect((days[0].tally.planned, days[0].tally.done), (2, 2));
    expect(days[1].tally.open, 1);

    final y = tasksIn(tasks, InsightPeriod.year, today);
    final months = bucketsFor(y, InsightPeriod.year, today, today);
    expect(months, hasLength(12));
    expect(months[10].tally.planned, 1);
    expect(months[11].tally.planned, 4);

    expect(bucketsFor(dec, InsightPeriod.day, today, today), isEmpty);
    expect(
      tasksIn(tasks, InsightPeriod.year, DateTime(2025)).single.id,
      'lastYear',
    );
  });
}
