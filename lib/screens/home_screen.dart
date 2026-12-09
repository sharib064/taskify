import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../models/reminder.dart';
import '../models/task.dart';
import '../services/reminder_plan.dart';
import '../services/reminder_service.dart';
import '../services/suggestions.dart';
import '../services/task_store.dart';
import '../theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/leftover_sheet.dart';
import 'insights_screen.dart';
import 'reminders_screen.dart';

/// Today's task list.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.reminderService,
    this.clock = DateTime.now,
  });

  final TaskStore store;
  final ReminderService reminderService;

  /// Source of the current time; replaced in tests.
  final DateTime Function() clock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _uuid = Uuid();

  /// Every saved task, history included.
  List<Task> _all = [];
  late List<Reminder> _reminders = widget.store.loadReminders();
  bool _loading = true;
  late final AppLifecycleListener _lifecycle;
  Timer? _midnight;

  /// Today's list: open tasks plus those planned or finished today.
  List<Task> get _tasks {
    final today = dayOf(widget.clock());
    return _all.where((t) => t.isOnListFor(today)).toList();
  }

  /// Open tasks on today's list. Leftovers from earlier days don't count until
  /// the user adds them, so they don't trigger check-in reminders.
  int get _openCount => _tasks.where((t) => !t.done).length;

  /// Unfinished tasks from earlier days that the user hasn't dealt with.
  List<Task> get _leftovers {
    final today = dayOf(widget.clock());
    return _all.where((t) => t.isLeftover(today)).toList();
  }

  @override
  void initState() {
    super.initState();
    // Coming back to the app may be on a new day: reload and reschedule.
    _lifecycle = AppLifecycleListener(onResume: _load);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _askForNotifications());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _midnight?.cancel();
    super.dispose();
  }

  /// Reloads just after midnight, in case the app stays open into a new day.
  void _scheduleMidnightReload() {
    _midnight?.cancel();
    final now = widget.clock();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 1);
    _midnight = Timer(next.difference(now), _load);
  }

  Future<void> _askForNotifications() async {
    if (widget.store.askedForNotifications) return;
    await widget.store.markAskedForNotifications();
    await widget.reminderService.requestPermission();
  }

  Future<void> _load() async {
    final tasks = widget.store.loadTasks();
    if (!mounted) return;
    setState(() {
      _all = tasks;
      _loading = false;
    });
    _scheduleMidnightReload();
    await _syncReminders();
  }

  Future<void> _syncReminders() =>
      widget.reminderService.sync(openTasks: _openCount, reminders: _reminders);

  Future<void> _setTasks(List<Task> tasks) async {
    setState(() => _all = tasks);
    await widget.store.saveTasks(tasks);
    await _syncReminders();
  }

  void _add(String title) => _setTasks([
    ..._all,
    Task(id: _uuid.v4(), title: tidyTitle(title), date: dayOf(widget.clock())),
  ]);

  /// Adds a fresh copy of each of [picked] to today (unless today's list
  /// already has that title) and marks the originals as dealt with. The
  /// originals stay in the history as not done.
  void _addLeftovers(List<Task> picked) {
    final today = dayOf(widget.clock());
    final onList = {for (final t in _tasks) titleKey(t.title)};
    final ids = {for (final t in picked) t.id};
    _setTasks([
      for (final t in _all) ids.contains(t.id) ? t.asSettled() : t,
      for (final t in picked)
        if (onList.add(titleKey(t.title)))
          Task(id: _uuid.v4(), title: tidyTitle(t.title), date: today),
    ]);
  }

  void _skipLeftovers(List<Task> picked) {
    final ids = {for (final t in picked) t.id};
    _setTasks([for (final t in _all) ids.contains(t.id) ? t.asSettled() : t]);
  }

  void _reviewLeftovers() => showLeftoverSheet(
    context,
    tasks: _leftovers,
    onAdd: _addLeftovers,
    onSkip: _skipLeftovers,
  );

  void _toggle(Task task) => _setTasks([
    for (final t in _all) t.id == task.id ? t.toggled(widget.clock()) : t,
  ]);

  void _delete(Task task) {
    final index = _all.indexWhere((t) => t.id == task.id);
    _setTasks([..._all]..removeAt(index));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Deleted "${task.title}"'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                _setTasks([..._all]..insert(index.clamp(0, _all.length), task)),
          ),
        ),
      );
  }

  void _openReminders() => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => RemindersScreen(
            reminders: _reminders,
            reminderService: widget.reminderService,
            onChanged: (reminders) {
              _reminders = reminders;
              widget.store.saveReminders(reminders);
              _syncReminders();
            },
          ),
        ),
      )
      // Reminder times feed the "next nudge" line on the progress card.
      .then((_) {
        if (mounted) setState(() {});
      });

  void _openInsights() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => InsightsScreen(tasks: _all, clock: widget.clock),
    ),
  );

  void _openAddSheet({bool listenNow = false}) => showAddTaskSheet(
    context,
    onAdd: _add,
    listenNow: listenNow,
    suggester: TitleSuggester(_all),
    // Already planned for today, or waiting in the leftovers banner.
    exclude: {
      for (final t in _tasks) titleKey(t.title),
      for (final t in _leftovers) titleKey(t.title),
    },
  );

  /// "Next nudge at 6:00 PM", or why there is none.
  String _nudgeLabel(DateTime now) {
    if (_openCount == 0) return 'No more nudges today';
    final checkIns = planReminders(
      now: now,
      openTasks: _openCount,
      reminders: _reminders,
    ).where((p) => p.isCheckIn).map((p) => p.at).toList()..sort();
    if (checkIns.isEmpty) return 'Check-in reminders are off';
    final next = checkIns.first;
    final time = TimeOfDay.fromDateTime(next).format(context);
    return dayOf(next) == dayOf(now)
        ? 'Next nudge at $time'
        : 'Next nudge tomorrow at $time';
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final today = dayOf(now);
    final tasks = _tasks;
    final leftovers = _leftovers;
    final open = tasks.where((t) => !t.done).toList();
    final done = tasks.where((t) => t.done).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _Header(
                      now: now,
                      onInsights: _openInsights,
                      onReminders: _openReminders,
                    ),
                  ),
                  if (leftovers.isNotEmpty)
                    SliverToBoxAdapter(
                      child: _LeftoverBanner(
                        tasks: leftovers,
                        onAddAll: () => _addLeftovers(leftovers),
                        onReview: _reviewLeftovers,
                      ),
                    ),
                  if (tasks.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(
                        onType: _openAddSheet,
                        onSpeak: () => _openAddSheet(listenNow: true),
                      ),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: _ProgressCard(
                        done: done.length,
                        total: tasks.length,
                        nudge: _nudgeLabel(now),
                      ),
                    ),
                    if (open.isNotEmpty) ...[
                      _SectionHeader(title: 'To do', count: open.length),
                      _TaskList(
                        tasks: open,
                        today: today,
                        onToggle: _toggle,
                        onDelete: _delete,
                      ),
                    ],
                    if (done.isNotEmpty) ...[
                      _SectionHeader(title: 'Done', count: done.length),
                      _TaskList(
                        tasks: done,
                        today: today,
                        onToggle: _toggle,
                        onDelete: _delete,
                      ),
                    ],
                    const SliverToBoxAdapter(child: SizedBox(height: 120)),
                  ],
                ],
              ),
      ),
      // The empty state has its own buttons.
      floatingActionButton: _loading || tasks.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton(
                  heroTag: 'speak',
                  onPressed: () => _openAddSheet(listenNow: true),
                  tooltip: 'Add a task by voice',
                  elevation: 2,
                  child: const Icon(Icons.mic_rounded),
                ),
                const SizedBox(width: 12),
                FloatingActionButton.extended(
                  heroTag: 'add',
                  onPressed: _openAddSheet,
                  elevation: 2,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add task'),
                ),
              ],
            ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.now,
    required this.onInsights,
    required this.onReminders,
  });

  final DateTime now;
  final VoidCallback onInsights;
  final VoidCallback onReminders;

  String get _greeting => now.hour < 12
      ? 'Good morning'
      : now.hour < 17
      ? 'Good afternoon'
      : 'Good evening';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE, d MMMM').format(now).toUpperCase(),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _greeting,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            onPressed: onInsights,
            tooltip: 'Progress',
            iconSize: 26,
            style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
            icon: const Icon(Icons.insights_rounded),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: onReminders,
            tooltip: 'Reminders',
            iconSize: 26,
            style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
        ],
      ),
    );
  }
}

/// Offers to bring unfinished tasks from earlier days into today.
class _LeftoverBanner extends StatelessWidget {
  const _LeftoverBanner({
    required this.tasks,
    required this.onAddAll,
    required this.onReview,
  });

  final List<Task> tasks;
  final VoidCallback onAddAll;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = tasks.length;
    final preview = tasks.take(2).map((t) => t.title).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      count == 1
                          ? '1 unfinished task from earlier'
                          : '$count unfinished tasks from earlier',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(34, 2, 8, 0),
                child: Text(
                  count > 2 ? '$preview and ${count - 2} more' : preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSecondaryContainer,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onReview,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onSecondaryContainer,
                    ),
                    child: const Text('Choose'),
                  ),
                  TextButton(
                    onPressed: onAddAll,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onSecondaryContainer,
                    ),
                    child: Text(count == 1 ? 'Add to today' : 'Add all'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.done,
    required this.total,
    required this.nudge,
  });

  final int done;
  final int total;
  final String nudge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allDone = done == total;
    final progress = done / total; // Only shown when there are tasks.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primary,
              Color.lerp(colors.primary, colors.tertiary, 0.7)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        allDone
                            ? 'All done for today 🎉'
                            : '$done of $total done',
                        key: ValueKey('$done/$total'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          allDone
                              ? Icons.notifications_paused_rounded
                              : Icons.notifications_active_rounded,
                          size: 16,
                          color: colors.onPrimary.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            nudge,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onPrimary.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox.square(
                dimension: 72,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: progress),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: value,
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        color: colors.onPrimary,
                        backgroundColor: colors.onPrimary.withValues(
                          alpha: 0.2,
                        ),
                      ),
                      Center(
                        child: Text(
                          '${(value * 100).round()}%',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        child: Row(
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({
    required this.tasks,
    required this.today,
    required this.onToggle,
    required this.onDelete,
  });

  final List<Task> tasks;
  final DateTime today;
  final ValueChanged<Task> onToggle;
  final ValueChanged<Task> onDelete;

  @override
  Widget build(BuildContext context) => SliverList.list(
    children: [
      for (final task in tasks)
        _TaskCard(
          key: ValueKey(task.id),
          task: task,
          today: today,
          onToggle: () => onToggle(task),
          onDelete: () => onDelete(task),
        ),
    ],
  );
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    super.key,
    required this.task,
    required this.today,
    required this.onToggle,
    required this.onDelete,
  });

  final Task task;
  final DateTime today;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final carriedOver = task.date.isBefore(today);
    final radius = BorderRadius.circular(AppTheme.radius);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Dismissible(
        key: ValueKey('dismiss-${task.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onDelete(),
        background: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.errorContainer,
            borderRadius: radius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'Delete',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.delete_rounded, color: colors.onErrorContainer),
              ],
            ),
          ),
        ),
        child: Material(
          color: task.done
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHigh,
          borderRadius: radius,
          child: InkWell(
            onTap: onToggle,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Row(
                children: [
                  _RoundCheck(checked: task.done),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: theme.textTheme.bodyLarge!.copyWith(
                            fontWeight: FontWeight.w500,
                            color: task.done
                                ? colors.onSurfaceVariant
                                : colors.onSurface,
                            decoration: task.done
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            decorationColor: colors.onSurfaceVariant,
                          ),
                          child: Text(task.title),
                        ),
                        if (carriedOver) ...[
                          const SizedBox(height: 6),
                          _Chip(
                            icon: Icons.history_rounded,
                            label: 'From ${_dayLabel(task.date)}',
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Compares calendar days, not durations, so DST changes can't skew it.
  String _dayLabel(DateTime date) =>
      date == DateTime(today.year, today.month, today.day - 1)
      ? 'yesterday'
      : DateFormat('EEE d MMM').format(date);
}

/// A round, animated check mark.
class _RoundCheck extends StatelessWidget {
  const _RoundCheck({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      checked: checked,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: checked ? colors.primary : Colors.transparent,
          border: Border.all(
            color: checked ? colors.primary : colors.outline,
            width: 2,
          ),
        ),
        child: AnimatedScale(
          scale: checked ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: Icon(Icons.check_rounded, size: 18, color: colors.onPrimary),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: colors.onSecondaryContainer),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSecondaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onType, required this.onSpeak});

  final VoidCallback onType;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.slotColor(ReminderSlot.morning),
                  AppTheme.slotColor(ReminderSlot.afternoon),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.slotColor(ReminderSlot.afternoon)
                      .withValues(alpha: 0.3),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: const Icon(
              Icons.wb_sunny_rounded,
              size: 64,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Plan your day',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Add today\'s tasks by typing or speaking. '
            'Taskify will nudge you later if any are still open.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onType,
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Type a task'),
              ),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                onPressed: onSpeak,
                icon: const Icon(Icons.mic_rounded),
                label: const Text('Speak tasks'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
