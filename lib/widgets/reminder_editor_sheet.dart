import 'package:material_ui/material_ui.dart';

import '../models/reminder.dart';
import '../theme.dart';

/// What the user chose in the reminder editor.
class ReminderEdit {
  const ReminderEdit.save(Reminder this.reminder) : delete = false;
  const ReminderEdit.delete() : reminder = null, delete = true;

  final Reminder? reminder;
  final bool delete;
}

/// Opens a sheet to create a custom reminder, or edit [existing] one.
/// A new reminder gets [newId]. Null if dismissed.
Future<ReminderEdit?> showReminderEditor(
  BuildContext context, {
  Reminder? existing,
  required int newId,
}) => showModalBottomSheet<ReminderEdit>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ReminderEditor(existing: existing, newId: newId),
);

class _ReminderEditor extends StatefulWidget {
  const _ReminderEditor({required this.existing, required this.newId});

  final Reminder? existing;
  final int newId;

  @override
  State<_ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<_ReminderEditor> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late TimeOfDay _time = switch (widget.existing) {
    final r? => TimeOfDay(hour: r.hour, minute: r.minute),
    // A new reminder starts at the next full hour.
    null => TimeOfDay(hour: (DateTime.now().hour + 1) % 24, minute: 0),
  };
  late bool _onlyWhenOpen = widget.existing?.onlyWhenOpen ?? true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Reminder time',
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _save() {
    final base =
        widget.existing ??
        Reminder.custom(
          id: widget.newId,
          hour: _time.hour,
          minute: _time.minute,
        );
    Navigator.of(context).pop(
      ReminderEdit.save(
        base.copyWith(
          name: _name.text.trim(),
          hour: _time.hour,
          minute: _time.minute,
          enabled: true,
          onlyWhenOpen: _onlyWhenOpen,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(AppTheme.radius);
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Edit reminder' : 'New reminder',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 30,
              decoration: InputDecoration(
                hintText: 'Name (optional), e.g. After lunch',
                counterText: '',
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                prefixIcon: const Icon(Icons.label_outline_rounded),
                border: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: colors.surfaceContainerHighest,
              borderRadius: radius,
              child: InkWell(
                onTap: _pickTime,
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_rounded, color: colors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _time.format(context),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'Change',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('When tasks are open')),
                ButtonSegment(value: false, label: Text('Every day')),
              ],
              selected: {_onlyWhenOpen},
              showSelectedIcon: false,
              onSelectionChanged: (s) =>
                  setState(() => _onlyWhenOpen = s.single),
            ),
            const SizedBox(height: 8),
            Text(
              _onlyWhenOpen
                  ? 'Reminds you only while you still have tasks open.'
                  : 'Reminds you at this time every day, even if nothing is '
                        'open.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(borderRadius: radius),
              ),
              child: Text(editing ? 'Save' : 'Add reminder'),
            ),
            if (editing)
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pop(const ReminderEdit.delete()),
                style: TextButton.styleFrom(foregroundColor: colors.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete reminder'),
              ),
          ],
        ),
      ),
    );
  }
}
