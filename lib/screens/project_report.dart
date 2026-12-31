import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/project.dart';
import '../models/work_session.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';
import '../widgets/project_widgets.dart';

typedef _Data = ({List<ProjectData> projects, List<WorkSession> sessions});

/// All projects together, or a detailed report of one of them.
class ProjectReport extends StatefulWidget {
  const ProjectReport(this.selection, {super.key});
  final Selection selection;
  @override
  State<ProjectReport> createState() => _ProjectReportState();
}

class _ProjectReportState extends State<ProjectReport> {
  int _projectId = 0; // 0 = all projects
  bool _allDates = false;

  bool _inRange(String date) =>
      _allDates ||
      (date.compareTo(widget.selection.from) >= 0 &&
          date.compareTo(widget.selection.to) <= 0);

  /// The same project with only the chosen dates.
  ProjectData _filter(ProjectData p) => ProjectData(
      p.project,
      p.tasks.where((t) => _inRange(t.date)).toList(),
      p.logged.where((e) => _inRange(e.date)).toList());

  Future<void> _export(List<ProjectData> rows) async {
    final dates = _allDates
        ? 'all_dates'
        : '${widget.selection.from}_to_${widget.selection.to}';
    final which = _projectId == 0 ? 'projects' : 'project_$_projectId';
    try {
      final saved = await FileService.saveText(
          '${which}_$dates.csv', projectCsv(rows),
          mimeType: 'text/csv', bom: true);
      if (saved && mounted) showMessage(context, 'CSV saved.');
    } catch (e) {
      if (mounted) showMessage(context, 'Export failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppState>().db;
    return Loader<_Data>(
      load: () async => (
        projects: await db.projects(),
        sessions: await db.allSessions(),
      ),
      builder: (context, data) {
        final all = data.projects;
        final now = DateTime.now();
        // Time worked in these dates that no project is getting.
        final unlinked = data.sessions
            .where((s) => s.projectId == null && _inRange(s.date))
            .fold<int>(0, (sum, s) => sum + s.elapsedSeconds(now));
        final found = all.where((p) => p.project.id == _projectId);
        final match = found.isEmpty ? null : found.first;
        final rows = match != null
            ? [_filter(match)]
            : all
                .map(_filter)
                .where((p) => p.tasks.isNotEmpty || p.logged.isNotEmpty)
                .toList();
        final hasData =
            rows.any((p) => p.tasks.isNotEmpty || p.logged.isNotEmpty);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            DropdownButton<int>(
              isExpanded: true,
              value: match?.project.id ?? 0,
              items: [
                const DropdownMenuItem(
                    value: 0, child: Text('All projects')),
                for (final p in all)
                  DropdownMenuItem(
                      value: p.project.id!, child: Text(p.project.name)),
              ],
              onChanged: (v) => setState(() => _projectId = v ?? 0),
            ),
            SwitchListTile(
              title: const Text('Whole project (all dates)'),
              subtitle: const Text('Ignores the date chosen above'),
              value: _allDates,
              onChanged: (v) => setState(() => _allDates = v),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Export CSV'),
              onPressed: hasData ? () => _export(rows) : null,
            ),
            if (match == null && unlinked > 0)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_off),
                  title: Text('${hm(unlinked)} not linked to any project'),
                  subtitle: const Text(
                      'Open History, tap the entry and choose its project.'),
                ),
              ),
            if (match == null)
              ..._summary(all, rows)
            else
              ..._detail(match, rows.first),
          ],
        );
      },
    );
  }

  /// Every project is listed, with what remains, even if idle in these dates.
  List<Widget> _summary(List<ProjectData> all, List<ProjectData> rows) {
    final cost = rows.fold(0, (sum, p) => sum + p.costPaise);
    final seconds = rows.fold(0, (sum, p) => sum + p.seconds);
    return [
      Row(children: [
        StatCard('Cost in these dates', rupees(cost)),
        StatCard('Hours in these dates', hm(seconds)),
      ]),
      if (all.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No projects yet. Create one in the Projects tab.',
                textAlign: TextAlign.center)),
      for (final p in all)
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _projectId = p.project.id!),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(p.project.name,
                            style: Theme.of(context).textTheme.titleMedium)),
                    HealthChip(p.health),
                  ]),
                  const SizedBox(height: 4),
                  Text('In these dates: ${hm(_filter(p).seconds)}, '
                      '${rupees(_filter(p).costPaise)}'),
                  const SizedBox(height: 8),
                  EstimateBar(p),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  /// [whole] drives estimate and profit; [part] is the chosen dates.
  List<Widget> _detail(ProjectData whole, ProjectData part) {
    final theme = Theme.of(context);
    final labour = part.labour;
    final profit = whole.profitPaise;

    Map<String, (int, int)> totals(String Function(WorkEntry) key) {
      final map = <String, (int, int)>{};
      for (final e in labour) {
        final (seconds, cost) = map[key(e)] ?? (0, 0);
        map[key(e)] = (seconds + e.seconds, cost + e.costPaise);
      }
      return map;
    }

    List<Widget> section(String title, Map<String, (int, int)> data) => [
          if (data.isNotEmpty)
            ListTile(title: Text(title, style: theme.textTheme.titleMedium)),
          for (final e in data.entries)
            ListTile(
              dense: true,
              title: Text(e.key),
              subtitle: Text(hm(e.value.$1)),
              trailing: Text(rupees(e.value.$2)),
            ),
        ];

    return [
      Row(children: [
        StatCard('Cost', rupees(part.costPaise)),
        StatCard('Hours', hm(part.seconds)),
        StatCard('Material / other', rupees(part.expensePaise)),
      ]),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Project to date'),
                  HealthChip(whole.health),
                ],
              ),
              const SizedBox(height: 8),
              EstimateBar(whole),
              const SizedBox(height: 8),
              Text('Total cost: ${rupees(whole.costPaise)}'),
              if (whole.extraSeconds > 0)
                Text('Extra hours: ${hm(whole.extraSeconds)}, costing '
                    '${rupees(whole.extraCostPaise)}'),
              if (profit != null)
                Text(
                    '${profit >= 0 ? 'Profit' : 'LOSS'}: '
                    '${rupees(profit.abs())}',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            profit < 0 ? theme.colorScheme.error : null)),
            ],
          ),
        ),
      ),
      ...section('By employee',
          totals((e) => e.who.isEmpty ? 'Unassigned' : e.who)),
      ...section(
          'By task', totals((e) => e.task.isEmpty ? 'General' : e.task)),
      ...section(
          widget.selection.kind == Period.year || _allDates
              ? 'By month'
              : 'By date',
          totals((e) {
            final d = parseDayKey(e.date);
            return widget.selection.kind == Period.year || _allDates
                ? '${monthName(d.month)} ${d.year}'
                : prettyDate(d);
          })),
      if (part.expensePaise > 0)
        ListTile(
            title:
                Text('Material / other', style: theme.textTheme.titleMedium)),
      for (final t in part.tasks.where((t) => t.isExpense))
        ListTile(
          dense: true,
          title: Text(t.name),
          subtitle: Text(prettyDate(parseDayKey(t.date))),
          trailing: Text(rupees(t.costPaise)),
        ),
      if (labour.isEmpty && part.expensePaise == 0)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'No work on these dates. Try "Whole project (all dates)".',
                textAlign: TextAlign.center)),
    ];
  }
}
