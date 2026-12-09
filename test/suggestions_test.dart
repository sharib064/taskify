import 'package:flutter_test/flutter_test.dart';
import 'package:taskify/models/task.dart';
import 'package:taskify/services/suggestions.dart';

void main() {
  Task t(String title, int day) =>
      Task(id: '$title$day', title: title, date: DateTime(2026, 12, day));

  final history = [
    t('Buy milk', 1),
    t('Gym', 1),
    t('buy milk ', 2),
    t('Call mom', 3),
    t('Gym', 4),
    t('Buy milk', 5),
    t('Buy bread', 6),
    t('  ', 6),
  ];

  test('most used first, then most recent; spelling from the latest use', () {
    final s = TitleSuggester(history);
    expect(s.suggest(), ['Buy milk', 'Gym', 'Buy bread', 'Call mom']);
  });

  test('skips excluded titles, ignoring case and spacing', () {
    final s = TitleSuggester(history);
    expect(s.suggest(exclude: {titleKey(' GYM'), 'buy milk'}), [
      'Buy bread',
      'Call mom',
    ]);
  });

  test('typing filters, with prefix matches first', () {
    final s = TitleSuggester([...history, t('Rebuy filters', 6)]);
    expect(s.suggest(query: 'buy'), ['Buy milk', 'Buy bread', 'Rebuy filters']);
    // An exact match is already typed, so it isn't offered again.
    expect(s.suggest(query: 'gym'), isEmpty);
    expect(s.suggest(query: 'zzz'), isEmpty);
  });

  test('respects the limit', () {
    final s = TitleSuggester(history);
    expect(s.suggest(limit: 2), ['Buy milk', 'Gym']);
  });
}
