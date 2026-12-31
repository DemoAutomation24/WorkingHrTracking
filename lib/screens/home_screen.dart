import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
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
    // Only repaints. Elapsed time is always "now - stored login time", so a
    // killed or sleeping app never drifts.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = context.read<AppState>();
      if (state.active == null &&
          !state.busy &&
          state.shiftDate != dayKey(DateTime.now())) {
        state.load(); // midnight passed while the app was open
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _punch(Future<String?> Function() action) async {
    final error = await action();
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
    int totalFor(String prefix) => state.yearSessions
        .where((s) => s.date.startsWith(prefix))
        .fold<int>(0, (sum, s) => sum + s.elapsedSeconds(now));
    final shift = parseDayKey(state.shiftDate);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const UserBar(),
        const SizedBox(height: 8),
        Card.filled(
          color: active != null
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            child: Column(
              children: [
                Text(active != null ? 'WORKING' : 'LOGGED OUT',
                    style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                FittedBox(
                  child: Text(
                    hms(elapsed),
                    style: theme.textTheme.displayLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                const SizedBox(height: 8),
                Text(active == null
                    ? 'Tap Login to start'
                    : 'Since ${clock(active.login)}, '
                        '${prettyDate(active.login)}'),
              ],
            ),
          ),
        ),
        if (active != null && elapsed > 16 * 3600)
          Card(
            color: colors.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.warning_amber),
              title: const Text('Forgot to log out?'),
              subtitle: const Text('Tap to set the correct logout time.'),
              onTap: () => openEditor(context, session: active),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72)),
                onPressed: active == null && !state.busy
                    ? () => _punch(state.punchIn)
                    : null,
                icon: const Icon(Icons.login),
                label: const Text('Login'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(72),
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                ),
                onPressed: active != null && !state.busy
                    ? () => _punch(state.punchOut)
                    : null,
                icon: const Icon(Icons.logout),
                label: const Text('Logout'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(children: [
          StatCard(state.shiftDate == dayKey(now) ? 'Today' : 'This shift day',
              hm(totalFor(state.shiftDate))),
          StatCard('${monthName(shift.month)} total',
              hm(totalFor(state.shiftDate.substring(0, 7)))),
          StatCard('${shift.year} total',
              hm(totalFor(state.shiftDate.substring(0, 4)))),
        ]),
        const SizedBox(height: 16),
        Text(prettyDate(shift), style: theme.textTheme.titleMedium),
        if (state.shiftSessions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('No sessions yet.'),
          ),
        for (final s in state.shiftSessions) SessionTile(s),
      ],
    );
  }
}
