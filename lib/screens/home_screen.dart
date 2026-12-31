import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/project_widgets.dart';
import '../widgets/punch_sheet.dart';
import '../widgets/user_bar.dart';
import 'session_editor.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    // Elapsed time is always "now - stored login time", so it never drifts.
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      final state = context.read<AppState>();
      final newDay =
          state.active == null && state.shiftDate != dayKey(DateTime.now());
      // Once a minute, refresh the running project's totals.
      final minute = state.active?.projectId != null && t.tick % 60 == 0;
      if (!state.busy && (newDay || minute)) state.load();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _start({required bool switching}) async {
    final state = context.read<AppState>();
    final userId = state.userId;
    var choice = (projectId: null as int?, task: '');
    if (switching || state.projects.any((p) => !p.project.completed)) {
      final picked = await pickWork(
          context, state.projects, switching ? 'Switch to' : 'Start work on');
      // Give up if dismissed, or if someone else was selected meanwhile.
      if (picked == null || !mounted || state.userId != userId) return;
      choice = picked;
    }
    final error = switching
        ? await state.switchTask(choice.projectId, choice.task)
        : await state.punchIn(choice.projectId, choice.task);
    if (error != null && mounted) showMessage(context, error);
  }

  Future<void> _stop() async {
    final error = await context.read<AppState>().punchOut();
    if (error != null && mounted) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final active = state.active;
    final now = DateTime.now();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final elapsed = active?.elapsedSeconds(now) ?? 0;
    final shift = parseDayKey(state.shiftDate);
    int totalFor(String prefix) => state.yearSessions
        .where((s) => s.date.startsWith(prefix))
        .fold<int>(0, (sum, s) => sum + s.elapsedSeconds(now));

    final working = active != null;
    final onColor = working ? Colors.white : colors.onSurface;
    final matches =
        state.projects.where((p) => p.project.id == active?.projectId);
    final project = matches.isEmpty ? null : matches.first;
    final what = [
      if (project != null) project.project.name,
      if (active != null && active.task.isNotEmpty) active.task,
    ].join('  •  ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        const UserBar(),
        const SizedBox(height: 12),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: working ? null : colors.surfaceContainerHigh,
            gradient: working
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3949AB), Color(0xFF00796B)])
                : null,
          ),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.circle,
                  size: 10,
                  color: working ? const Color(0xFF69F0AE) : colors.outline),
              const SizedBox(width: 8),
              Text(working ? 'Working' : 'Logged out',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(color: onColor)),
            ]),
            const SizedBox(height: 8),
            FittedBox(
              child: Text(hms(elapsed),
                  style: theme.textTheme.displayLarge?.copyWith(
                      color: onColor,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: 8),
            Text(
                active != null
                    ? '${what.isEmpty ? 'General work' : what}\n'
                        'Since ${clock(active.login)}'
                    : 'Tap Login to start',
                textAlign: TextAlign.center,
                style: TextStyle(color: onColor)),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                backgroundColor: working ? colors.error : null,
                foregroundColor: working ? colors.onError : null,
              ),
              onPressed: state.busy
                  ? null
                  : working
                      ? _stop
                      : () => _start(switching: false),
              icon: Icon(working ? Icons.stop : Icons.play_arrow),
              label: Text(working ? 'Logout' : 'Login'),
            ),
          ),
          if (working) ...[
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(64)),
                onPressed:
                    state.busy ? null : () => _start(switching: true),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Switch task'),
              ),
            ),
          ],
        ]),
        if (project != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(project.project.name,
                            style: theme.textTheme.titleMedium)),
                    HealthChip(project.health),
                  ]),
                  const SizedBox(height: 10),
                  EstimateBar(project),
                ],
              ),
            ),
          ),
        if (working && elapsed > 16 * 3600)
          Card(
            color: colors.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.warning_amber),
              title: const Text('Forgot to log out?'),
              subtitle: const Text('Tap to set the correct logout time.'),
              onTap: () => openEditor(context, session: active),
            ),
          ),
        const SizedBox(height: 8),
        Row(children: [
          StatCard(state.shiftDate == dayKey(now) ? 'Today' : 'Shift day',
              hm(totalFor(state.shiftDate))),
          StatCard(monthName(shift.month),
              hm(totalFor(state.shiftDate.substring(0, 7)))),
          StatCard('${shift.year}',
              hm(totalFor(state.shiftDate.substring(0, 4)))),
        ]),
        const SizedBox(height: 16),
        Text(prettyDate(shift), style: theme.textTheme.titleMedium),
        if (state.shiftSessions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('No sessions yet.', textAlign: TextAlign.center),
          ),
        for (final s in state.shiftSessions) Card(child: SessionTile(s)),
      ],
    );
  }
}
