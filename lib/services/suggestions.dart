import '../models/task.dart';

/// Lower-cased, trimmed title, used to treat "Buy milk " and "buy milk" as one.
String titleKey(String title) => title.trim().toLowerCase();

/// Ranks the titles of past tasks so they can be offered again: the ones used
/// most often come first, then the most recent.
class TitleSuggester {
  TitleSuggester(Iterable<Task> history) {
    final byKey = <String, _Seen>{};
    for (final t in history) {
      final key = titleKey(t.title);
      if (key.isEmpty) continue;
      final seen = byKey.putIfAbsent(key, () => _Seen(t.title, t.date));
      seen.count++;
      // Show the spelling from the newest use.
      if (t.date.isAfter(seen.latest)) {
        seen
          ..latest = t.date
          ..title = t.title;
      }
    }
    _ranked = byKey.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.count.compareTo(a.value.count);
        if (byCount != 0) return byCount;
        final byRecency = b.value.latest.compareTo(a.value.latest);
        // The key breaks ties, since List.sort isn't stable.
        return byRecency != 0 ? byRecency : a.key.compareTo(b.key);
      });
  }

  late final List<MapEntry<String, _Seen>> _ranked;

  /// Up to [limit] titles, skipping any whose [titleKey] is in [exclude].
  /// With a non-empty [query], only titles containing it, those starting with
  /// it first.
  List<String> suggest({
    Set<String> exclude = const {},
    String query = '',
    int limit = 8,
  }) {
    final q = titleKey(query);
    final matches = [
      for (final e in _ranked)
        if (!exclude.contains(e.key) && e.key != q && e.key.contains(q)) e,
    ];
    // Prefix matches first, each group keeping its ranking.
    final ordered = [
      ...matches.where((e) => e.key.startsWith(q)),
      ...matches.where((e) => !e.key.startsWith(q)),
    ];
    return [for (final e in ordered.take(limit)) e.value.title];
  }
}

class _Seen {
  _Seen(this.title, this.latest);

  String title;
  DateTime latest;
  int count = 0;
}
