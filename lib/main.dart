import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/database_helper.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_sheet.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(DatabaseHelper())..load(),
      child: const WorkHoursApp(),
    ),
  );
}

class WorkHoursApp extends StatelessWidget {
  const WorkHoursApp({super.key});

  ThemeData _theme(Brightness brightness) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00696D), brightness: brightness),
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Work Hours',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: context.select<AppState, ThemeMode>((s) => s.themeMode),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<AppState>().load();
  }

  @override
  Widget build(BuildContext context) {
    final (loading, error) = context
        .select<AppState, (bool, String?)>((s) => (s.loading, s.loadError));

    return Scaffold(
      appBar: AppBar(
        title: Text(const ['Work Hours', 'History', 'Projects', 'Reports'][_tab]),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Theme and backup',
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Could not open the database.\n$error'),
                  ),
                )
              : IndexedStack(
                  index: _tab,
                  children: const [
                    HomeScreen(),
                    HistoryScreen(),
                    ProjectsScreen(),
                    ReportsScreen(),
                  ],
                ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.timer_outlined),
              selectedIcon: Icon(Icons.timer),
              label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
              icon: Icon(Icons.work_outline),
              selectedIcon: Icon(Icons.work),
              label: 'Projects'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Reports'),
        ],
      ),
    );
  }
}
