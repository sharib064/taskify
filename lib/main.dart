import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'services/reminder_service.dart';
import 'services/task_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final reminders = ReminderService();
  // Independent, so load them side by side.
  final (prefs, _) = await (
    SharedPreferences.getInstance(),
    reminders.init(),
  ).wait;
  runApp(TaskifyApp(store: TaskStore(prefs), reminderService: reminders));
}

class TaskifyApp extends StatelessWidget {
  const TaskifyApp({
    super.key,
    required this.store,
    required this.reminderService,
  });

  final TaskStore store;
  final ReminderService reminderService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Taskify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(Brightness.light),
      darkTheme: AppTheme.of(Brightness.dark),
      home: HomeScreen(store: store, reminderService: reminderService),
    );
  }
}
