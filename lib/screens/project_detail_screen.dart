import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/app_user.dart';
import '../models/project.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/project_widgets.dart';
import 'link_time_screen.dart';
import 'projects_screen.dart';

/// Add or edit one costed line.
Future<void> editTask(BuildContext context, int projectId,
    [ProjectTask? task]) {
  final state = context.read<AppState>();
  var expense = task?.isExpense ?? false;
  var name = task?.name ?? '';
  var userId = task?.userId;
  var hours = task == null || task.isExpense ? '' : hoursText(task.minutes);
  var rate = task == null || task.isExpense ? '' : amountText(task.ratePaise);
  var amount = task?.fixedPaise == null ? '' : amountText(task!.fixedPaise!);
  var date = task == null ? DateTime.now() : parseDayKey(task.date);
  var rateVersion = 0; // rebuilds the rate box after picking an employee

  return showForm(
    context,
    title: task == null ? 'Add line' : 'Edit line',
    fields: (setState) {
      final cost = expense
          ? parseRupees(amount) ?? 0
          : ((parseHours(hours) ?? 0) * (parseRupees(rate) ?? 0) / 60).round();
      return [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Labour')),
            ButtonSegment(value: true, label: Text('Material / other')),
          ],
          selected: {expense},
          onSelectionChanged: (s) => setState(() => expense = s.first),
        ),
        field(expense ? 'Item' : 'Task', name, (v) => name = v,
            hint: expense ? 'e.g. Cables' : 'e.g. Wiring'),
        if (!expense) ...[
          DropdownButton<int>(
            isExpanded: true,
            hint: Text(task != null && task.userName.isNotEmpty
                ? task.userName
                : 'Assign employee'),
            value: state.users.any((u) => u.id == userId) ? userId : null,
            items: [
              for (final u in state.users)
                DropdownMenuItem(value: u.id, child: Text(u.name)),
            ],
            onChanged: (v) => setState(() {
              userId = v;
              final AppUser u = state.users.firstWhere((u) => u.id == v);
              if (u.ratePaise > 0) {
                rate = amountText(u.ratePaise);
                rateVersion++;
              }
            }),
          ),
          field('Hours worked', hours, (v) => setState(() => hours = v),
              number: true, hint: 'e.g. 16 or 1.5'),
          KeyedSubtree(
            key: ValueKey(rateVersion),
            child: field(
                'Rate per hour (₹)', rate, (v) => setState(() => rate = v),
                number: true),
          ),
        ] else
          field('Amount (₹)', amount, (v) => setState(() => amount = v),
              number: true),
        TextButton.icon(
          icon: const Icon(Icons.calendar_today),
          label: Text(prettyDate(date)),
          onPressed: () async {
            final d = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100));
            if (d != null) setState(() => date = d);
          },
        ),
        Text('Cost: ${rupees(cost)}',
            style: Theme.of(context).textTheme.titleMedium),
      ];
    },
    onSave: () async {
      final minutes = expense ? 0 : parseHours(hours);
      final paise = parseRupees(expense ? amount : rate);
      if (minutes == null) return 'Enter valid hours.';
      if (paise == null) return 'Enter a valid amount.';
      final match = state.users.where((u) => u.id == userId);
      return state.change(() => state.db.saveTask(ProjectTask(
          id: task?.id,
          projectId: projectId,
          name: name.trim(),
          userId: expense ? null : userId,
          userName: expense
              ? ''
              : match.isNotEmpty
                  ? match.first.name
                  : task?.userName ?? '',
          date: dayKey(date),
          minutes: minutes,
          ratePaise: expense ? 0 : paise,
          fixedPaise: expense ? paise : null)));
    },
  );
}

class ProjectDetailScreen extends StatelessWidget {
  const ProjectDetailScreen(this.projectId, {super.key});
  final int projectId;

  Future<void> _menu(
      BuildContext context, String action, ProjectData data) async {
    final state = context.read<AppState>();
    final p = data.project;
    switch (action) {
      case 'edit':
        await editProject(context, p);
      case 'copy':
        var name = '${p.name} copy';
        await showForm(
          context,
          title: 'Duplicate project',
          fields: (_) => [field('New project name', name, (v) => name = v)],
          onSave: () => state.change(() => state.db
              .duplicateProject(p.id!, name, dayKey(DateTime.now()))),
        );
      case 'csv':
        try {
          final saved = await FileService.saveText(
              'project_${p.id}.csv', projectCsv([data]),
              mimeType: 'text/csv', bom: true);
          if (saved && context.mounted) showMessage(context, 'CSV saved.');
        } catch (e) {
          if (context.mounted) showMessage(context, 'Export failed: $e');
        }
      case 'delete':
        final ok = await confirm(context, 'Delete ${p.name}?',
            'Its lines are erased. Logged hours stay in salary but leave the project.', 'Delete');
        if (!ok || !context.mounted) return;
        Navigator.pop(context);
        await state.change(() => state.db.deleteProject(p.id!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return Loader<List<ProjectData>>(
      load: () => state.db.projects(),
      builder: (context, projects) {
        final match = projects.where((p) => p.project.id == projectId);
        if (match.isEmpty) return const Scaffold();
        final data = match.first;
        final p = data.project;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final over = data.overBudgetPaise;
        final profit = data.profitPaise;
        final byPerson = <String, (int, int)>{};
        for (final e in data.labour) {
          final (seconds, cost) = byPerson[e.who] ?? (0, 0);
          byPerson[e.who] = (seconds + e.seconds, cost + e.costPaise);
        }
        Widget line(String label, String value, {bool bad = false}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label),
                  Text(value,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: bad ? colors.error : null)),
                ],
              ),
            );
        return Scaffold(
          appBar: AppBar(
            title: Text(p.name),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, v, data),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit project')),
                  PopupMenuItem(value: 'copy', child: Text('Duplicate')),
                  PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => editTask(context, projectId),
            icon: const Icon(Icons.add),
            label: const Text('Add line'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(p.budgetPaise == 0
                              ? 'Total project cost'
                              : data.costPaise > p.budgetPaise
                                  ? 'Cost over estimate'
                                  : 'Cost remaining'),
                          HealthChip(data.health),
                        ],
                      ),
                      Text(
                          rupees(p.budgetPaise == 0
                              ? data.costPaise
                              : (p.budgetPaise - data.costPaise).abs()),
                          style: theme.textTheme.displaySmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      EstimateBar(data),
                      const Divider(height: 24),
                      line('Labour', rupees(data.labourPaise)),
                      line('Material / other', rupees(data.expensePaise)),
                      if (p.budgetPaise > 0)
                        line('Estimated cost', rupees(p.budgetPaise)),
                      if (over != null)
                        line(
                            over > 0 ? 'Over estimated cost' : 'Under estimate',
                            rupees(over.abs()),
                            bad: over > 0),
                      if (data.extraSeconds > 0) ...[
                        line('Extra hours', hm(data.extraSeconds), bad: true),
                        line('Cost of extra hours',
                            rupees(data.extraCostPaise),
                            bad: true),
                      ],
                      if (profit != null) ...[
                        line('Quoted to client', rupees(p.quotePaise)),
                        line(profit >= 0 ? 'Profit' : 'LOSS',
                            rupees(profit.abs()),
                            bad: profit < 0),
                      ],
                    ],
                  ),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.playlist_add),
                label: const Text('Add earlier logins'),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => LinkTimeScreen(p))),
              ),
              if (byPerson.isNotEmpty)
                const ListTile(title: Text('By employee')),
              for (final e in byPerson.entries)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(e.key.isEmpty ? 'Unassigned' : e.key),
                  subtitle: Text(hm(e.value.$1)),
                  trailing: Text(rupees(e.value.$2)),
                ),
              if (data.logged.isNotEmpty)
                const ListTile(title: Text('From Login / Logout')),
              for (final e in data.logged.reversed)
                ListTile(
                  leading: Icon(e.running ? Icons.play_circle : Icons.login),
                  title: Text(
                      '${e.task.isEmpty ? 'General' : e.task} (${e.who})'),
                  subtitle: Text('${prettyDate(parseDayKey(e.date))}  •  '
                      '${hm(e.seconds)}${e.running ? ', running' : ''}'),
                  trailing: Text(rupees(e.costPaise)),
                ),
              if (data.tasks.isNotEmpty)
                const ListTile(
                  title: Text('Added by hand'),
                  subtitle: Text(
                      'Do not repeat hours already logged with Login.'),
                ),
              for (final t in data.tasks)
                ListTile(
                  title: Text(
                      t.userName.isEmpty ? t.name : '${t.name} (${t.userName})'),
                  subtitle: Text(t.isExpense
                      ? 'Material / other'
                      : '${hoursText(t.minutes)} h × ${rupees(t.ratePaise)}/h'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(rupees(t.costPaise)),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await confirm(context, 'Delete this line?',
                            'This cannot be undone.', 'Delete');
                        if (ok) {
                          await state
                              .change(() => state.db.deleteTask(t.id!));
                        }
                      },
                    ),
                  ]),
                  onTap: () => editTask(context, projectId, t),
                ),
            ],
          ),
        );
      },
    );
  }
}
