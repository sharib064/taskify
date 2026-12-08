/// The four daily reminder slots.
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

/// When a slot fires and whether it is switched on.
class Reminder {
  const Reminder({
    required this.slot,
    required this.hour,
    required this.minute,
    this.enabled = true,
  });

  Reminder.byDefault(this.slot)
    : hour = slot.defaultHour,
      minute = 0,
      enabled = true;

  final ReminderSlot slot;
  final int hour;
  final int minute;
  final bool enabled;

  Reminder copyWith({int? hour, int? minute, bool? enabled}) => Reminder(
    slot: slot,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    enabled: enabled ?? this.enabled,
  );

  Map<String, Object?> toJson() => {
    'slot': slot.name,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
  };

  static Reminder? fromJson(Map<String, Object?> json) {
    final slot = ReminderSlot.values.asNameMap()[json['slot']];
    if (slot == null) return null;
    return Reminder(
      slot: slot,
      hour: json['hour'] as int? ?? slot.defaultHour,
      minute: json['minute'] as int? ?? 0,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  /// One reminder per slot, in slot order.
  static List<Reminder> defaults() =>
      ReminderSlot.values.map(Reminder.byDefault).toList();
}
