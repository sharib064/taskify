import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reminder.dart';
import '../models/task.dart';

/// Saves tasks and reminder settings on the device.
class TaskStore {
  TaskStore(this._prefs);

  static const _tasksKey = 'tasks.v1';
  static const _remindersKey = 'reminders.v1';
  static const _askedNotificationsKey = 'askedNotifications.v1';

  final SharedPreferences _prefs;

  /// Every task ever saved, finished ones included, so past days can be
  /// reviewed. Today's list filters with [Task.isOnListFor].
  List<Task> loadTasks() => _readJsonList(_tasksKey, Task.fromJson);

  Future<void> saveTasks(List<Task> tasks) =>
      _writeJsonList(_tasksKey, [for (final t in tasks) t.toJson()]);

  /// Reminder settings: the four built-in ones (defaults if never saved),
  /// then any custom ones in the order they were added.
  List<Reminder> loadReminders() {
    final saved = _readJsonList(
      _remindersKey,
      Reminder.fromJson,
    ).nonNulls.toList();
    final bySlot = {
      for (final r in saved)
        if (r.slot != null) r.slot!: r,
    };
    final seenIds = <int>{};
    return [
      for (final slot in ReminderSlot.values)
        bySlot[slot] ?? Reminder.byDefault(slot),
      // A repeated id would make two reminders replace each other.
      for (final r in saved)
        if (r.isCustom && seenIds.add(r.id)) r,
    ];
  }

  Future<void> saveReminders(List<Reminder> reminders) =>
      _writeJsonList(_remindersKey, [for (final r in reminders) r.toJson()]);

  /// Decodes the JSON list stored at [key]; empty if missing or corrupt.
  List<T> _readJsonList<T>(
    String key,
    T Function(Map<String, Object?> json) fromJson,
  ) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return [
        for (final item in jsonDecode(raw) as List)
          fromJson((item as Map).cast<String, Object?>()),
      ];
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  Future<void> _writeJsonList(String key, List<Object?> items) =>
      _prefs.setString(key, jsonEncode(items));

  bool get askedForNotifications =>
      _prefs.getBool(_askedNotificationsKey) ?? false;

  Future<void> markAskedForNotifications() =>
      _prefs.setBool(_askedNotificationsKey, true);
}
