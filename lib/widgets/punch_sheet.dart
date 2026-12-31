import 'package:material_ui/material_ui.dart';

import '../models/project.dart';

typedef WorkChoice = ({int? projectId, String task});

/// Asks what the employee is about to work on. Null if dismissed.
Future<WorkChoice?> pickWork(
    BuildContext context, List<ProjectData> projects, String title) {
  return showModalBottomSheet<WorkChoice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _PunchSheet(
        projects.where((p) => !p.project.completed).toList(), title),
  );
}

class _PunchSheet extends StatefulWidget {
  const _PunchSheet(this.projects, this.title);
  final List<ProjectData> projects;
  final String title;
  @override
  State<_PunchSheet> createState() => _PunchSheetState();
}

class _PunchSheetState extends State<_PunchSheet> {
  int? _projectId;
  final _task = TextEditingController();

  @override
  void dispose() {
    _task.dispose();
    super.dispose();
  }

  List<String> get _suggestions {
    final match = widget.projects.where((p) => p.project.id == _projectId);
    if (match.isEmpty) return const [];
    return {
      for (final e in match.first.labour)
        if (e.task.isNotEmpty) e.task
    }.take(8).toList();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(
                  label: const Text('General (no project)'),
                  selected: _projectId == null,
                  onSelected: (_) => setState(() => _projectId = null),
                ),
                for (final p in widget.projects)
                  ChoiceChip(
                    label: Text(p.project.name),
                    selected: _projectId == p.project.id,
                    onSelected: (_) =>
                        setState(() => _projectId = p.project.id),
                  ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _task,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Task (e.g. SCADA, Wiring)',
                    border: OutlineInputBorder()),
              ),
              if (_suggestions.isNotEmpty)
                Wrap(spacing: 8, children: [
                  for (final s in _suggestions)
                    ActionChip(
                        label: Text(s), onPressed: () => _task.text = s),
                ]),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start'),
                onPressed: () => Navigator.pop<WorkChoice>(context,
                    (projectId: _projectId, task: _task.text.trim())),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
