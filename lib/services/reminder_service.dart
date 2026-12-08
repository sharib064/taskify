import 'dart:io' show Platform;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
// The 10-year database is much smaller than latest_all and covers every
// date a reminder can be scheduled for.
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/reminder.dart';
import 'reminder_plan.dart';

/// Schedules the daily reminder notifications.
///
/// Only Android and iOS are supported; elsewhere every call does nothing.
class ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// The end of the sync queue; each sync waits for the one before it.
  Future<void> _lastSync = Future.value();

  /// The newest sync request not yet applied.
  ({int openTasks, List<Reminder> reminders})? _wanted;

  /// What is scheduled now, to skip syncs that would change nothing.
  List<Object>? _scheduledKey;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'daily_reminders',
      'Daily reminders',
      channelDescription: 'Morning planning and open-task check-ins',
      importance: Importance.high,
      priority: Priority.high,
      // Single-colour icon; Android masks coloured ones to a white blob.
      icon: 'ic_stat_taskify',
      color: Color(0xFF00796B),
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> init() async {
    if (!isSupported) return;
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(await _localLocation());
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_taskify'),
          // Permission is asked for later, from the home screen.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Taskify: notifications unavailable: $e');
    }
  }

  /// The device's time zone. If its name can't be read or isn't known, falls
  /// back to any zone with the device's current UTC offset, so reminders still
  /// fire at the right local time.
  static Future<tz.Location> _localLocation() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      return tz.getLocation(zone.identifier);
    } catch (e) {
      debugPrint('Taskify: unknown time zone, matching by offset: $e');
      final offset = DateTime.now().timeZoneOffset;
      final nowUtc = DateTime.now().millisecondsSinceEpoch;
      for (final location in tz.timeZoneDatabase.locations.values) {
        if (location.timeZone(nowUtc).offset == offset) return location;
      }
      return tz.UTC;
    }
  }

  /// Whether the user has allowed notifications. Null if unknown.
  Future<bool?> notificationsAllowed() async {
    if (!_ready) return null;
    final android = _android;
    if (android != null) return android.areNotificationsEnabled();
    return (await _ios?.checkPermissions())?.isEnabled;
  }

  /// Shows the system prompt for notification permission.
  Future<void> requestPermission() async {
    if (!_ready) return;
    await _android?.requestNotificationsPermission();
    await _ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Makes the scheduled reminders match [planReminders] for the number of
  /// [openTasks] right now.
  ///
  /// Syncs run one at a time and only the newest request is applied, so quick
  /// changes collapse into one. Nothing is rescheduled if the plan is the same
  /// as the one already scheduled.
  Future<void> sync({
    required int openTasks,
    required List<Reminder> reminders,
  }) {
    if (!_ready) return Future.value();
    _wanted = (openTasks: openTasks, reminders: reminders);
    return _lastSync = _lastSync.then((_) => _applyWanted()).catchError((
      Object e,
    ) {
      // Caught on the chain so one failure never blocks later syncs.
      debugPrint('Taskify: could not schedule reminders: $e');
    });
  }

  Future<void> _applyWanted() async {
    final wanted = _wanted;
    _wanted = null;
    // Null when an earlier queued step already applied the newest request.
    if (wanted == null) return;
    final plan = planReminders(
      now: DateTime.now(),
      openTasks: wanted.openTasks,
      reminders: wanted.reminders,
    );
    final key = [
      for (final p in plan) (p.slot, p.at, p.title, p.body, p.repeatDaily),
    ];
    if (listEquals(key, _scheduledKey)) return;
    _scheduledKey = null; // Unknown until this run finishes.
    await _plugin.cancelAll();
    for (final p in plan) {
      await _plugin.zonedSchedule(
        id: p.slot.notificationId,
        scheduledDate: tz.TZDateTime(
          tz.local,
          p.at.year,
          p.at.month,
          p.at.day,
          p.at.hour,
          p.at.minute,
        ),
        notificationDetails: _details,
        // Inexact alarms need no special permission; a few minutes' drift
        // is fine for reminders.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: p.title,
        body: p.body,
        matchDateTimeComponents: p.repeatDaily ? DateTimeComponents.time : null,
      );
    }
    _scheduledKey = key;
  }
}
