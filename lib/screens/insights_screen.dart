import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../services/insights.dart';
import '../theme.dart';

/// Progress over past days, months and years, with a filterable task list.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.tasks,
    this.clock = DateTime.now,
  });

  /// Every saved task, history included.
  final List<Task> tasks;

  /// Source of the current time; replaced in tests.
  final DateTime Function() clock;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late final DateTime _today = dayOf(widget.clock());
  InsightPeriod _period = InsightPeriod.month;
  late DateTime _anchor = _today;
  TaskFilter _filter = TaskFilter.all;
  String _query = '';

  /// Whether the next period would start after today.
  bool get _atLatest => _period.rangeOf(_anchor).$2.isAfter(_today);

  void _go(InsightPeriod period, DateTime anchor) => setState(() {
    _period = period;
    _anchor = anchor.isAfter(_today) ? _today : anchor;
  });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2000),
      lastDate: _today,
      helpText: 'Jump to a date',
    );
    if (picked != null) _go(_period, picked);
  }

  String get _periodLabel => switch (_period) {
    InsightPeriod.day when _anchor == _today => 'Today',
    InsightPeriod.day when _anchor == InsightPeriod.day.shift(_today, -1) =>
      'Yesterday',
    InsightPeriod.day => DateFormat('EEE, d MMM y').format(_anchor),
    InsightPeriod.month => DateFormat('MMMM y').format(_anchor),
    InsightPeriod.year => DateFormat('y').format(_anchor),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inPeriod = tasksIn(widget.tasks, _period, _anchor);
    final summary = tally(inPeriod, _today);
    final buckets = bucketsFor(inPeriod, _period, _anchor, _today);
    final query = _query.trim().toLowerCase();
    final shown = inPeriod
        .where(
          (t) =>
              _filter.matches(t, _today) &&
              (query.isEmpty || t.title.toLowerCase().contains(query)),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Progress',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverList.list(
              children: [
                SegmentedButton<InsightPeriod>(
                  segments: [
                    for (final p in InsightPeriod.values)
                      ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {_period},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => _go(s.single, _anchor),
                ),
                const SizedBox(height: 8),
                _PeriodNavigator(
                  label: _periodLabel,
                  onPrevious: () => _go(_period, _period.shift(_anchor, -1)),
                  onNext: _atLatest
                      ? null
                      : () => _go(_period, _period.shift(_anchor, 1)),
                  onPick: _pickDate,
                ),
                const SizedBox(height: 8),
                _SummaryCard(tally: summary),
                if (buckets.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _ChartCard(
                    period: _period,
                    buckets: buckets,
                    today: _today,
                    onOpen: (start) => _go(_period.finer!, start),
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search tasks',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in TaskFilter.values) ...[
                        ChoiceChip(
                          label: Text(
                            '${f.label} '
                            '${inPeriod.where((t) => f.matches(t, _today)).length}',
                          ),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          if (shown.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  inPeriod.isEmpty
                      ? 'Nothing was planned for this ${_period.label.toLowerCase()}.'
                      : 'No tasks match.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              sliver: SliverList.list(
                children: [
                  for (final t in shown)
                    _HistoryTile(
                      task: t,
                      today: _today,
                      showDate: _period != InsightPeriod.day,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PeriodNavigator extends StatelessWidget {
  const _PeriodNavigator({
    required this.label,
    required this.onPrevious,
    required this.onNext,
    required this.onPick,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          onPressed: onPrevious,
          tooltip: 'Previous',
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.calendar_today_rounded, size: 18),
            label: Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: onNext,
          tooltip: 'Next',
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.tally});

  final Tally tally;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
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
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 76,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: tally.rate),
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
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tally.planned == 0
                            ? 'No tasks planned'
                            : '${tally.done} of ${tally.planned} done',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Completion rate',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onPrimary.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _Stat(value: tally.planned, label: 'Planned'),
                _Stat(value: tally.done, label: 'Done'),
                _Stat(value: tally.open, label: 'Not done'),
                _Stat(value: tally.carriedOver, label: 'Carried over'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onPrimary = theme.colorScheme.onPrimary;
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: theme.textTheme.titleLarge?.copyWith(
              color: onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: onPrimary.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.period,
    required this.buckets,
    required this.today,
    required this.onOpen,
  });

  final InsightPeriod period;
  final List<Bucket> buckets;
  final DateTime today;

  /// Opens the day or month a bar stands for.
  final ValueChanged<DateTime> onOpen;

  static const _barArea = 120.0;

  String _axisLabel(Bucket b, int i) => switch (period) {
    InsightPeriod.month => i == 0 || (i + 1) % 5 == 0 ? '${b.start.day}' : '',
    _ => DateFormat('MMMMM').format(b.start),
  };

  String _barName(Bucket b) => switch (period) {
    InsightPeriod.month => DateFormat('d MMM').format(b.start),
    _ => DateFormat('MMMM').format(b.start),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final most = buckets.fold(
      0,
      (m, b) => b.tally.planned > m ? b.tally.planned : m,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  period == InsightPeriod.month ? 'Each day' : 'Each month',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _Legend(color: colors.primary, label: 'Done'),
              const SizedBox(width: 12),
              _Legend(
                color: colors.primary.withValues(alpha: 0.2),
                label: 'Planned',
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: _barArea + 20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, b) in buckets.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      label:
                          '${_barName(b)}: ${b.tally.done} of '
                          '${b.tally.planned} done',
                      excludeSemantics: true,
                      child: InkWell(
                        onTap: b.start.isAfter(today)
                            ? null
                            : () => onOpen(b.start),
                        borderRadius: BorderRadius.circular(6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _Bar(
                              planned: most == 0
                                  ? 0
                                  : b.tally.planned / most * _barArea,
                              done: most == 0
                                  ? 0
                                  : b.tally.done / most * _barArea,
                              color: colors.primary,
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 16,
                              child: Text(
                                _axisLabel(b, i),
                                maxLines: 1,
                                overflow: TextOverflow.visible,
                                softWrap: false,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a bar to see that '
            '${period == InsightPeriod.month ? 'day' : 'month'}.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// A planned bar with the done part filled in from the bottom.
class _Bar extends StatelessWidget {
  const _Bar({required this.planned, required this.done, required this.color});

  final double planned;
  final double done;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(4);
    return FractionallySizedBox(
      widthFactor: 0.62,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: 1),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => Container(
          // An empty day still shows a stub so the axis reads evenly.
          height: planned == 0 ? 3 : planned * t,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(
            color: color.withValues(alpha: planned == 0 ? 0.08 : 0.2),
            borderRadius: radius,
          ),
          child: Container(
            height: done * t,
            decoration: BoxDecoration(color: color, borderRadius: radius),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.task,
    required this.today,
    required this.showDate,
  });

  final Task task;
  final DateTime today;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final notes = [
      if (showDate) DateFormat('EEE d MMM').format(task.date),
      if (task.completedDay case final day? when day.isAfter(task.date))
        'Done ${DateFormat('d MMM').format(day)}'
      else if (!task.done && task.date.isBefore(today))
        // Settled: added to a later day or skipped, so no longer pending.
        task.settled ? 'Not finished' : 'Still open',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: task.done
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                task.done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: task.done ? colors.primary : colors.outline,
                semanticLabel: task.done ? 'Done' : 'Not done',
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (notes.isNotEmpty)
                      Text(
                        notes.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
