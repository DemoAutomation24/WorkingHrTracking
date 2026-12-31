import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/work_session.dart';
import '../screens/session_editor.dart';
import '../state/app_state.dart';
import '../utils/format.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(BuildContext context, String title, String body,
    String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

/// Loads a date range and reloads whenever the data changes.
class SessionsBuilder extends StatefulWidget {
  const SessionsBuilder(
      {super.key, required this.from, required this.to, required this.builder});

  final String from;
  final String to;
  final Widget Function(BuildContext, List<WorkSession>) builder;

  @override
  State<SessionsBuilder> createState() => _SessionsBuilderState();
}

class _SessionsBuilderState extends State<SessionsBuilder> {
  Future<List<WorkSession>>? _future;
  String? _loadedFor;

  @override
  Widget build(BuildContext context) {
    final revision = context.select<AppState, int>((s) => s.revision);
    final key = '${widget.from}|${widget.to}|$revision';
    if (key != _loadedFor) {
      _loadedFor = key;
      _future =
          context.read<AppState>().db.sessionsBetween(widget.from, widget.to);
    }
    return FutureBuilder<List<WorkSession>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Could not load: ${snap.error}'));
        }
        final data = snap.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return widget.builder(context, data);
      },
    );
  }
}

/// "<  December 2026  >"
class PeriodBar extends StatelessWidget {
  const PeriodBar(
      {super.key,
      required this.label,
      required this.onPrevious,
      required this.onNext,
      this.onPick});

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(
              tooltip: 'Previous',
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left)),
          Expanded(
              child: onPick == null
                  ? Text(label, textAlign: TextAlign.center)
                  : TextButton(onPressed: onPick, child: Text(label))),
          IconButton(
              tooltip: 'Next',
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right)),
        ],
      );
}

class SessionTile extends StatelessWidget {
  const SessionTile(this.session, {super.key});
  final WorkSession session;

  Future<void> _delete(BuildContext context) async {
    final state = context.read<AppState>();
    final ok = await confirm(context, 'Delete this entry?',
        'This cannot be undone.', 'Delete');
    if (!ok || !context.mounted) return;
    final error = await state.deleteSession(session.id!);
    if (error != null && context.mounted) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final end = s.logout == null
        ? 'running'
        : '${clock(s.logout!)}${s.crossesMidnight ? ' (next day)' : ''}';
    return ListTile(
      leading: Icon(s.isOpen ? Icons.play_circle : Icons.schedule),
      title: Text('${clock(s.login)} - $end'),
      subtitle: Text([
        s.isOpen ? 'In progress' : hm(s.durationSeconds!),
        if (s.notes.isNotEmpty) s.notes,
      ].join('  •  ')),
      onTap: () => openEditor(context, session: s),
      trailing: IconButton(
        tooltip: 'Delete',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(context),
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Card.filled(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            FittedBox(child: Text(value, style: text.titleLarge)),
            const SizedBox(height: 4),
            Text(label, style: text.labelMedium, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}
