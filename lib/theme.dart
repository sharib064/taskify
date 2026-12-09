import 'package:material_ui/material_ui.dart';

import 'models/reminder.dart';

/// Taskify's colours and shared styling.
abstract final class AppTheme {
  static const seed = Color(0xFF0F766E); // Deep teal.

  static ThemeData of(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      // The default primaryContainer reads as a loud mint beside the tonal
      // header buttons; match those instead.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
      ),
    );
  }

  /// Corner radius used by cards, fields and buttons.
  static const radius = 20.0;

  /// Accent colour for each reminder slot, from sunrise to night.
  static Color slotColor(ReminderSlot slot) => switch (slot) {
    ReminderSlot.morning => const Color(0xFFF59E0B),
    ReminderSlot.afternoon => const Color(0xFFF97316),
    ReminderSlot.evening => const Color(0xFF6366F1),
    ReminderSlot.night => const Color(0xFF8B5CF6),
  };

  static IconData slotIcon(ReminderSlot slot) => switch (slot) {
    ReminderSlot.morning => Icons.wb_twilight_rounded,
    ReminderSlot.afternoon => Icons.wb_sunny_rounded,
    ReminderSlot.evening => Icons.nights_stay_rounded,
    ReminderSlot.night => Icons.bedtime_rounded,
  };

  /// Accent for any reminder: its slot's colour, or the app teal if custom.
  static Color reminderColor(Reminder r) =>
      r.slot == null ? seed : slotColor(r.slot!);

  static IconData reminderIcon(Reminder r) =>
      r.slot == null ? Icons.alarm_rounded : slotIcon(r.slot!);
}
