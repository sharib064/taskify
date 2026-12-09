import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../services/suggestions.dart';
import '../theme.dart';

/// Opens a bottom sheet for adding tasks by typing or speaking.
///
/// The sheet stays open after each task so several can be added in a row.
/// With [listenNow] it starts listening straight away.
///
/// Past task titles from [suggester] are offered as one-tap chips, except those
/// whose [titleKey] is in [exclude] (already planned).
Future<void> showAddTaskSheet(
  BuildContext context, {
  required ValueChanged<String> onAdd,
  required TitleSuggester suggester,
  Set<String> exclude = const {},
  bool listenNow = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => AddTaskSheet(
    onAdd: onAdd,
    suggester: suggester,
    exclude: exclude,
    listenNow: listenNow,
  ),
);

class AddTaskSheet extends StatefulWidget {
  const AddTaskSheet({
    super.key,
    required this.onAdd,
    required this.suggester,
    this.exclude = const {},
    this.listenNow = false,
  });

  final ValueChanged<String> onAdd;
  final TitleSuggester suggester;
  final Set<String> exclude;
  final bool listenNow;

  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  bool _listening = false;

  /// Bumped per listen session and per submit, so stale results are dropped.
  int _session = 0;
  int _added = 0;

  /// Titles added while this sheet is open, so they stop being suggested.
  final _addedKeys = <String>{};
  String? _voiceError;

  @override
  void initState() {
    super.initState();
    if (widget.listenNow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleListening());
    } else {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _speech.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    // SpeechToText is a shared singleton, and initialize() only stores its
    // callbacks the first time it succeeds, so point them at this sheet on
    // every open.
    _speech
      ..statusListener = _onStatus
      ..errorListener = _onError;
    // Asks for microphone permission the first time.
    final available = await _speech.initialize(
      onStatus: _onStatus,
      onError: _onError,
    );
    if (!mounted) return;
    if (!available) {
      setState(
        () => _voiceError =
            'Voice input isn\'t available. Check microphone permission.',
      );
      return;
    }
    setState(() {
      _listening = true;
      _voiceError = null;
    });
    final session = ++_session;
    await _speech.listen(
      onResult: (result) {
        // Ignore late results from a session ended by adding the task.
        if (!mounted || session != _session) return;
        _controller.value = TextEditingValue(
          text: result.recognizedWords,
          selection: TextSelection.collapsed(
            offset: result.recognizedWords.length,
          ),
        );
      },
      listenOptions: SpeechListenOptions(
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
      ),
    );
  }

  void _onStatus(String status) {
    if (!mounted) return;
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      setState(() => _listening = false);
    }
  }

  void _onError(SpeechRecognitionError error) {
    if (!mounted) return;
    setState(() {
      _listening = false;
      _voiceError = 'Didn\'t catch that. Tap the mic to try again.';
    });
  }

  void _submit() => _commit(_controller.text.trim());

  /// Adds [title] as a task and gets the sheet ready for the next one.
  void _commit(String title) {
    if (title.isEmpty) return;
    _session++;
    if (_listening) {
      // cancel() rather than stop(): a final result must not refill the field.
      _speech.cancel();
      _listening = false;
    }
    widget.onAdd(title);
    _addedKeys.add(titleKey(title));
    _controller.clear();
    setState(() => _added++);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(AppTheme.radius);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'New task',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            layoutBuilder: (current, previous) => Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [...previous, ?current],
            ),
            child: Text(
              _listening
                  ? 'Listening… say your task'
                  : _added == 0
                  ? 'Type it or tap the mic and say it'
                  : '$_added added. Add another, or swipe down when done.',
              key: ValueKey('$_listening$_added'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: _listening ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            focusNode: _focus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            maxLength: 120,
            style: theme.textTheme.titleMedium,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'e.g. Call the bank',
              counterText: '',
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              prefixIcon: const Icon(Icons.edit_note_rounded),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide(color: colors.primary, width: 2),
              ),
            ),
          ),
          if (_voiceError != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: colors.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _voiceError!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ),
              ],
            ),
          ],
          // Re-ranks as the user types, so it doubles as autocomplete.
          ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final titles = widget.suggester.suggest(
                exclude: {...widget.exclude, ..._addedKeys},
                query: _controller.text,
              );
              if (titles.isEmpty) return const SizedBox.shrink();
              return _Suggestions(titles: titles, onPick: _commit);
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _MicButton(listening: _listening, onPressed: _toggleListening),
              const SizedBox(width: 16),
              Expanded(
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => FilledButton.icon(
                    onPressed: _controller.text.trim().isEmpty ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      shape: RoundedRectangleBorder(borderRadius: radius),
                      textStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add task'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A scrolling row of past task titles; tapping one adds it.
class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.titles, required this.onPick});

  final List<String> titles;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'From your past tasks',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final title in titles) ...[
                  ActionChip(
                    avatar: const Icon(Icons.history_rounded, size: 18),
                    label: Text(title),
                    onPressed: () => onPick(title),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Round mic button that pulses while listening.
class _MicButton extends StatefulWidget {
  const _MicButton({required this.listening, required this.onPressed});

  final bool listening;
  final VoidCallback onPressed;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.listening) _pulse.repeat();
  }

  @override
  void didUpdateWidget(_MicButton old) {
    super.didUpdateWidget(old);
    if (widget.listening && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.listening && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = widget.listening;
    const size = 64.0;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (active)
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => Transform.scale(
                scale: 1 + _pulse.value * 0.6,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.error.withValues(
                      alpha: 0.35 * (1 - _pulse.value),
                    ),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? colors.error : colors.secondaryContainer,
            ),
            child: IconButton(
              onPressed: widget.onPressed,
              tooltip: active ? 'Stop listening' : 'Speak a task',
              iconSize: 30,
              color: active ? colors.onError : colors.onSecondaryContainer,
              icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
            ),
          ),
        ],
      ),
    );
  }
}
