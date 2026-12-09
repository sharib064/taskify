import 'package:material_ui/material_ui.dart';

import '../models/reminder.dart';
import '../services/reminder_service.dart';
import '../theme.dart';
import '../widgets/reminder_editor_sheet.dart';

/// Lets the user switch each reminder on or off and pick its time.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({
    super.key,
    required this.reminders,
    required this.reminderService,
    required this.onChanged,
  });

  final List<Reminder> reminders;
  final ReminderService reminderService;
  final ValueChanged<List<Reminder>> onChanged;

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  late final List<Reminder> _reminders = List.of(widget.reminders);

  /// False when the user has turned notifications off for the app.
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    _checkPermission();
  }

  Future<void> _checkPermission() async {
    final allowed = await widget.reminderService.notificationsAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _allowNotifications() async {
    await widget.reminderService.requestPermission();
    await _checkPermission();
  }

  void _update(int index, Reminder reminder) {
    setState(() => _reminders[index] = reminder);
    _publish();
  }

  void _publish() => widget.onChanged(List.unmodifiable(_reminders));

  /// Built-in reminders change just their time; custom ones open the editor.
  Future<void> _open(int index) async {
    final r = _reminders[index];
    if (r.isCustom) return _edit(index);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: r.hour, minute: r.minute),
      helpText: '${r.label} reminder',
    );
    if (picked == null || !mounted) return;
    _update(
      index,
      r.copyWith(hour: picked.hour, minute: picked.minute, enabled: true),
    );
  }

  Future<void> _edit(int index) async {
    final result = await showReminderEditor(
      context,
      existing: _reminders[index],
      newId: 0,
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.delete) {
        _reminders.removeAt(index);
      } else {
        _reminders[index] = result.reminder!;
      }
    });
    _publish();
  }

  Future<void> _add() async {
    final result = await showReminderEditor(
      context,
      newId: Reminder.nextCustomId(_reminders),
    );
    final reminder = result?.reminder;
    if (reminder == null || !mounted) return;
    setState(() => _reminders.add(reminder));
    _publish();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Reminders',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
            child: Text(
              'Taskify reminds you to plan each morning, then checks in '
              'later only while you still have tasks open.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
          if (_allowed == false) ...[
            _PermissionBanner(onAllow: _allowNotifications),
            const SizedBox(height: 12),
          ],
          for (final (i, r) in _reminders.indexed) ...[
            _ReminderCard(
              key: ValueKey(r.id),
              reminder: r,
              onTap: () => _open(i),
              onToggle: (on) => _update(i, r.copyWith(enabled: on)),
            ),
            const SizedBox(height: 12),
          ],
          if (_reminders.where((r) => r.isCustom).length < Reminder.maxCustom)
            OutlinedButton.icon(
              onPressed: _add,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
              ),
              icon: const Icon(Icons.add_alarm_rounded),
              label: const Text('Add custom reminder'),
            ),
        ],
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    super.key,
    required this.reminder,
    required this.onTap,
    required this.onToggle,
  });

  final Reminder reminder;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final r = reminder;
    final accent = AppTheme.reminderColor(r);
    final radius = BorderRadius.circular(AppTheme.radius);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: r.enabled ? 1 : 0.55,
      child: Material(
        color: colors.surfaceContainerHigh,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(AppTheme.reminderIcon(r), color: accent),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        TimeOfDay(
                          hour: r.hour,
                          minute: r.minute,
                        ).format(context),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        r.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(value: r.enabled, onChanged: onToggle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.notifications_off_rounded,
              color: colors.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notifications are off',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Reminders can\'t reach you. If nothing happens when you '
                    'tap Allow, turn them on in your phone\'s app settings.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onAllow, child: const Text('Allow')),
          ],
        ),
      ),
    );
  }
}
