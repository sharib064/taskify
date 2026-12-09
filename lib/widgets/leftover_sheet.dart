import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../theme.dart';

/// Lets the user pick which unfinished tasks from earlier days to add to today
/// ([onAdd]) or drop from the leftovers list ([onSkip]). Both get the chosen
/// tasks.
Future<void> showLeftoverSheet(
  BuildContext context, {
  required List<Task> tasks,
  required ValueChanged<List<Task>> onAdd,
  required ValueChanged<List<Task>> onSkip,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _LeftoverSheet(tasks: tasks, onAdd: onAdd, onSkip: onSkip),
);

class _LeftoverSheet extends StatefulWidget {
  const _LeftoverSheet({
    required this.tasks,
    required this.onAdd,
    required this.onSkip,
  });

  final List<Task> tasks;
  final ValueChanged<List<Task>> onAdd;
  final ValueChanged<List<Task>> onSkip;

  @override
  State<_LeftoverSheet> createState() => _LeftoverSheetState();
}

class _LeftoverSheetState extends State<_LeftoverSheet> {
  /// Ids of the ticked tasks; all of them to begin with.
  late final Set<String> _picked = {for (final t in widget.tasks) t.id};

  List<Task> get _chosen => [
    for (final t in widget.tasks)
      if (_picked.contains(t.id)) t,
  ];

  void _finish(ValueChanged<List<Task>> action) {
    action(_chosen);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(AppTheme.radius);
    final count = _picked.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Unfinished from earlier',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pick what to add to today. Skipped tasks stay in your history.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final t in widget.tasks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Material(
                      color: colors.surfaceContainerHigh,
                      borderRadius: radius,
                      child: CheckboxListTile(
                        value: _picked.contains(t.id),
                        onChanged: (on) => setState(
                          () => on == true
                              ? _picked.add(t.id)
                              : _picked.remove(t.id),
                        ),
                        shape: RoundedRectangleBorder(borderRadius: radius),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(t.title),
                        subtitle: Text(
                          'From ${DateFormat('EEE d MMM').format(t.date)}',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: count == 0 ? null : () => _finish(widget.onAdd),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(borderRadius: radius),
            ),
            icon: const Icon(Icons.playlist_add_rounded),
            label: Text(count == 1 ? 'Add 1 to today' : 'Add $count to today'),
          ),
          TextButton(
            onPressed: count == 0 ? null : () => _finish(widget.onSkip),
            child: const Text('Skip these'),
          ),
        ],
      ),
    );
  }
}
