/// The four built-in daily reminders.
///
/// [morning] nudges the user to plan the day. The others only fire while
/// tasks are still open.
enum ReminderSlot {
  morning('Morning', 'Plan your tasks for the day', 8),
  afternoon('Afternoon', 'Check in on open tasks', 13),
  evening('Evening', 'Check in on open tasks', 18),
  night('Night', 'Last call for today\'s tasks', 21);

  const ReminderSlot(this.label, this.description, this.defaultHour);

  final String label;
  final String description;
  final int defaultHour;

  /// Notification id used for this slot.
  int get notificationId => index + 1;

  /// Check-ins fire only while tasks are open; the morning plan-your-day
  /// reminder always fires.
  bool get isCheckIn => this != morning;
}

/// A daily reminder: one of the four built-in [ReminderSlot]s, or a custom one
/// the user added at a time of their choosing.
class Reminder {
  const Reminder({
    required this.id,
    this.slot,
    this.name = '',
    required this.hour,
    required this.minute,
    this.enabled = true,
    this.onlyWhenOpen = true,
  });

  Reminder.byDefault(ReminderSlot slot)
    : this(
        id: slot.notificationId,
        slot: slot,
        hour: slot.defaultHour,
        minute: 0,
      );

  /// A new custom reminder.
  const Reminder.custom({
    required this.id,
    this.name = '',
    required this.hour,
    required this.minute,
    this.onlyWhenOpen = true,
  }) : slot = null,
       enabled = true;

  /// Custom reminders get ids from here up; built-ins use 1 to 4.
  static const firstCustomId = 100;

  /// How many custom reminders can exist, to keep the alarm list sensible.
  static const maxCustom = 8;

  /// The notification id; stable for the life of the reminder.
  final int id;

  /// The built-in slot, or null for a custom reminder.
  final ReminderSlot? slot;

  /// The user's name for a custom reminder; may be empty.
  final String name;
  final int hour;
  final int minute;
  final bool enabled;

  /// For a custom reminder: stay quiet unless tasks are open. Built-in slots
  /// follow their own rule.
  final bool onlyWhenOpen;

  bool get isCustom => slot == null;

  String get label => switch ((slot, name.trim())) {
    (final s?, _) => s.label,
    (_, final n) when n.isNotEmpty => n,
    _ => 'Reminder',
  };

  String get description => slot?.description ?? _customDescription;

  String get _customDescription =>
      onlyWhenOpen ? 'Only when tasks are open' : 'Every day';

  /// Whether it fires only while tasks are open.
  bool get isCheckIn => slot?.isCheckIn ?? onlyWhenOpen;

  Reminder copyWith({
    String? name,
    int? hour,
    int? minute,
    bool? enabled,
    bool? onlyWhenOpen,
  }) => Reminder(
    id: id,
    slot: slot,
    name: name ?? this.name,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    enabled: enabled ?? this.enabled,
    onlyWhenOpen: onlyWhenOpen ?? this.onlyWhenOpen,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    if (slot case final s?) 'slot': s.name,
    if (isCustom) ...{'name': name, 'onlyWhenOpen': onlyWhenOpen},
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
  };

  /// Null if the data is unusable.
  static Reminder? fromJson(Map<String, Object?> json) {
    final slot = ReminderSlot.values.asNameMap()[json['slot']];
    final hour = json['hour'] as int?;
    final minute = json['minute'] as int? ?? 0;
    final enabled = json['enabled'] as bool? ?? true;
    if (slot != null) {
      return Reminder(
        id: slot.notificationId,
        slot: slot,
        hour: hour ?? slot.defaultHour,
        minute: minute,
        enabled: enabled,
      );
    }
    final id = json['id'] as int?;
    // A custom reminder needs its own id and time.
    if (json['slot'] != null || id == null || id < firstCustomId) return null;
    if (hour == null) return null;
    return Reminder(
      id: id,
      name: json['name'] as String? ?? '',
      hour: hour,
      minute: minute,
      enabled: enabled,
      onlyWhenOpen: json['onlyWhenOpen'] as bool? ?? true,
    );
  }

  /// The four built-in reminders, in slot order.
  static List<Reminder> defaults() =>
      ReminderSlot.values.map(Reminder.byDefault).toList();

  /// The next free id for a custom reminder among [existing].
  static int nextCustomId(Iterable<Reminder> existing) =>
      existing.fold(firstCustomId, (next, r) => r.id >= next ? r.id + 1 : next);
}
