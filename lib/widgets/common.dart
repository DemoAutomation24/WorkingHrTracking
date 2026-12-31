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
    final user = context.select<AppState, int?>((s) => s.viewUserId);
    final key = '${widget.from}|${widget.to}|$user|$revision';
    if (key != _loadedFor) {
      _loadedFor = key;
      _future = context
          .read<AppState>()
          .db
          .sessionsBetween(widget.from, widget.to, userId: user);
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
  const SessionTile(this.session, {super.key, this.showUser = false});
  final WorkSession session;
  final bool showUser;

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
        if (showUser) context.read<AppState>().names[s.userId] ?? '',
        if (s.projectId != null)
          context.read<AppState>().projectNames[s.projectId] ?? '',
        if (s.task.isNotEmpty) s.task,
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
      child: Card(
        margin: const EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.all(14),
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

/// Loads anything from the database and reloads after every change.
class Loader<T> extends StatefulWidget {
  const Loader(
      {super.key, this.id = '', required this.load, required this.builder});

  final String id; // change it when the query changes
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  Future<T>? _future;
  String? _loadedFor;

  @override
  Widget build(BuildContext context) {
    final revision = context.select<AppState, int>((s) => s.revision);
    final key = '${widget.id}|$revision';
    if (key != _loadedFor) {
      _loadedFor = key;
      _future = widget.load();
    }
    return FutureBuilder<T>(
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

/// A form in a dialog. [onSave] returns an error message, or null to close.
Future<void> showForm(
  BuildContext context, {
  required String title,
  required List<Widget> Function(StateSetter) fields,
  required Future<String?> Function() onSave,
}) async {
  String? error;
  var saving = false;
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ...fields(setState),
            if (error != null)
              Text(error!,
                  style: TextStyle(color: Theme.of(c).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    setState(() => saving = true);
                    final result = await onSave();
                    if (!c.mounted) return;
                    if (result == null) {
                      Navigator.pop(c);
                    } else {
                      setState(() {
                        error = result;
                        saving = false;
                      });
                    }
                  },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// Text input used inside [showForm].
Widget field(String label, String initial, ValueChanged<String> onChanged,
        {bool number = false, String? hint}) =>
    TextFormField(
      initialValue: initial,
      onChanged: onChanged,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(labelText: label, helperText: hint),
    );
