import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/project.dart';
import '../state/app_state.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import 'project_detail_screen.dart';

Future<void> editProject(BuildContext context, [Project? p]) {
  final state = context.read<AppState>();
  var name = p?.name ?? '';
  var client = p?.client ?? '';
  var budget = p == null || p.budgetPaise == 0 ? '' : amountText(p.budgetPaise);
  var completed = p?.completed ?? false;
  return showForm(
    context,
    title: p == null ? 'New project' : 'Edit project',
    fields: (setState) => [
      field('Project name', name, (v) => name = v),
      field('Client (optional)', client, (v) => client = v),
      field('Budget (₹, optional)', budget, (v) => budget = v, number: true),
      if (p != null)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Completed'),
          value: completed,
          onChanged: (v) => setState(() => completed = v),
        ),
    ],
    onSave: () async {
      final paise = parseRupees(budget);
      if (paise == null) return 'Enter a valid budget.';
      return state.change(() => state.db.saveProject(Project(
          id: p?.id,
          name: name,
          client: client.trim(),
          budgetPaise: paise,
          completed: completed)));
    },
  );
}

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppState>().db;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'project',
        onPressed: () => editProject(context),
        icon: const Icon(Icons.add),
        label: const Text('New project'),
      ),
      body: Loader<List<ProjectData>>(
        load: db.projects,
        builder: (context, projects) {
          if (projects.isEmpty) {
            return const Center(child: Text('No projects yet.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            children: [
              for (final p in projects)
                Card(
                  child: ListTile(
                    leading: Icon(p.project.completed
                        ? Icons.check_circle
                        : Icons.work_outline),
                    title: Text(p.project.name),
                    subtitle: Text([
                      if (p.project.client.isNotEmpty) p.project.client,
                      '${p.tasks.length} line(s)',
                      '${hoursText(p.minutes)} h',
                    ].join('  •  ')),
                    trailing: Text(rupees(p.costPaise),
                        style: Theme.of(context).textTheme.titleMedium),
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                ProjectDetailScreen(p.project.id!))),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
