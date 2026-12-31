import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/project.dart';
import '../state/app_state.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/project_widgets.dart';
import 'project_detail_screen.dart';

Future<void> editProject(BuildContext context, [Project? p]) {
  final state = context.read<AppState>();
  String money(int v) => v == 0 ? '' : amountText(v);
  var name = p?.name ?? '';
  var client = p?.client ?? '';
  var hours = p == null || p.estMinutes == 0 ? '' : hoursText(p.estMinutes);
  var budget = money(p?.budgetPaise ?? 0);
  var quote = money(p?.quotePaise ?? 0);
  var completed = p?.completed ?? false;
  return showForm(
    context,
    title: p == null ? 'New project' : 'Edit project',
    fields: (setState) => [
      field('Project name', name, (v) => name = v),
      field('Client (optional)', client, (v) => client = v),
      field('Estimated hours', hours, (v) => hours = v,
          number: true, hint: 'Total for everyone together'),
      field('Estimated cost (₹)', budget, (v) => budget = v, number: true),
      field('Price quoted to client (₹)', quote, (v) => quote = v,
          number: true, hint: 'Needed to show profit or loss'),
      if (p != null)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Completed'),
          value: completed,
          onChanged: (v) => setState(() => completed = v),
        ),
    ],
    onSave: () async {
      final minutes = hours.trim().isEmpty ? 0 : parseHours(hours);
      final cost = parseRupees(budget);
      final price = parseRupees(quote);
      if (minutes == null) return 'Enter valid hours.';
      if (cost == null || price == null) return 'Enter valid amounts.';
      return state.change(() => state.db.saveProject(Project(
          id: p?.id,
          name: name,
          client: client.trim(),
          estMinutes: minutes,
          budgetPaise: cost,
          quotePaise: price,
          completed: completed)));
    },
  );
}

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppState>().db;
    final theme = Theme.of(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'project',
        onPressed: () => editProject(context),
        icon: const Icon(Icons.add),
        label: const Text('New project'),
      ),
      body: Loader<List<ProjectData>>(
        load: () => db.projects(),
        builder: (context, projects) {
          if (projects.isEmpty) {
            return const Center(child: Text('No projects yet.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              for (final p in projects)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                ProjectDetailScreen(p.project.id!))),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(p.project.name,
                                    style: theme.textTheme.titleMedium)),
                            if (p.project.completed)
                              const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(Icons.check_circle, size: 18),
                              ),
                            HealthChip(p.health),
                          ]),
                          if (p.project.client.isNotEmpty)
                            Text(p.project.client),
                          const SizedBox(height: 8),
                          Text('Cost so far ${rupees(p.costPaise)}',
                              style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 8),
                          EstimateBar(p),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
