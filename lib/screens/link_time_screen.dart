import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/project.dart';
import '../models/work_session.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

/// Moves earlier logins that have no project into [project], many at once.
class LinkTimeScreen extends StatefulWidget {
  const LinkTimeScreen(this.project, {super.key});
  final Project project;
  @override
  State<LinkTimeScreen> createState() => _LinkTimeScreenState();
}

class _LinkTimeScreenState extends State<LinkTimeScreen> {
  final _selected = <int>{};

  Future<void> _link() async {
    final state = context.read<AppState>();
    final error = await state.change(
        () => state.db.linkSessions(_selected.toList(), widget.project.id!));
    if (!mounted) return;
    if (error != null) {
      showMessage(context, error);
    } else {
      showMessage(context, 'Added to ${widget.project.name}.');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return Loader<List<WorkSession>>(
      load: () async => (await state.db.allSessions())
          .where((s) => s.projectId == null)
          .toList()
          .reversed
          .toList(),
      builder: (context, list) {
        final now = DateTime.now();
        final chosen = list.where((s) => _selected.contains(s.id));
        final seconds =
            chosen.fold<int>(0, (sum, s) => sum + s.elapsedSeconds(now));
        return Scaffold(
          appBar: AppBar(
            title: const Text('Add earlier logins'),
            actions: [
              if (list.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == list.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(list.map((s) => s.id!));
                    }
                  }),
                  child: const Text('Select all'),
                ),
            ],
          ),
          body: list.isEmpty
              ? const Center(child: Text('Every login already has a project.'))
              : ListView(
                  children: [
                    for (final s in list)
                      CheckboxListTile(
                        value: _selected.contains(s.id),
                        onChanged: (v) => setState(() => v == true
                            ? _selected.add(s.id!)
                            : _selected.remove(s.id)),
                        title: Text('${state.names[s.userId] ?? ''}  •  '
                            '${hm(s.elapsedSeconds(now))}'),
                        subtitle: Text([
                          prettyDate(s.login),
                          clock(s.login),
                          if (s.task.isNotEmpty) s.task,
                          s.ratePaise == 0
                              ? 'no pay rate'
                              : '${rupees(s.ratePaise)}/h',
                        ].join('  •  ')),
                      ),
                  ],
                ),
          bottomNavigationBar: list.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton(
                      onPressed:
                          _selected.isEmpty || seconds < 0 ? null : _link,
                      child: Text(_selected.isEmpty
                          ? 'Select entries'
                          : 'Add ${hm(seconds)} to ${widget.project.name}'),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
