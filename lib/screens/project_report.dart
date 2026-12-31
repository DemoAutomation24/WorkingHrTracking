import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/project.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';

/// Project costs for lines dated inside the chosen day, month or year.
class ProjectReport extends StatelessWidget {
  const ProjectReport(this.selection, {super.key});
  final Selection selection;

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppState>().db;
    return Loader<List<ProjectData>>(
      load: db.projects,
      builder: (context, all) {
        final from = selection.from;
        final to = selection.to;
        final rows = [
          for (final p in all)
            ProjectData(
                p.project,
                p.tasks
                    .where((t) =>
                        t.date.compareTo(from) >= 0 &&
                        t.date.compareTo(to) <= 0)
                    .toList())
        ].where((p) => p.tasks.isNotEmpty).toList();
        final total = rows.fold(0, (sum, p) => sum + p.costPaise);
        final minutes = rows.fold(0, (sum, p) => sum + p.minutes);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(children: [
              StatCard('Project cost', rupees(total)),
              StatCard('Labour hours', hoursText(minutes)),
              StatCard('Projects', '${rows.length}'),
            ]),
            OutlinedButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Export CSV'),
              onPressed: rows.isEmpty
                  ? null
                  : () async {
                      try {
                        final saved = await FileService.saveText(
                            'projects_${from}_to_$to.csv', projectCsv(rows),
                            mimeType: 'text/csv', bom: true);
                        if (saved && context.mounted) {
                          showMessage(context, 'CSV saved.');
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showMessage(context, 'Export failed: $e');
                        }
                      }
                    },
            ),
            for (final p in rows)
              ListTile(
                title: Text(p.project.name),
                subtitle: Text('${hoursText(p.minutes)} h  •  material '
                    '${rupees(p.expensePaise)}'),
                trailing: Text(rupees(p.costPaise)),
              ),
          ],
        );
      },
    );
  }
}
