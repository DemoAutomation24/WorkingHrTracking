import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/work_session.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../services/report_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';
import '../widgets/user_bar.dart';
import 'project_report.dart';
import 'salary_report.dart';
import 'summary_report.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _report = 'summary';
  Selection _selection = Selection(Period.month, DateTime.now());
  DateTime get _date => _selection.date;

  Future<void> _export(String name, String csv) async {
    try {
      final saved = await FileService.saveText(name, csv,
          mimeType: 'text/csv', bom: true);
      if (saved && mounted) showMessage(context, 'Saved $name');
    } catch (e) {
      if (mounted) showMessage(context, 'Export failed: $e');
    }
  }

  /// One row per user, shown when "All users" is selected.
  List<Widget> _perUser(List<WorkSession> sessions) {
    final state = context.read<AppState>();
    if (!state.allUsers) return const [];
    return [
      const ListTile(title: Text('Hours by employee')),
      for (final e in byUser(sessions).entries)
        ListTile(
          leading: const Icon(Icons.person),
          title: Text(state.names[e.key] ?? ''),
          subtitle: Text('${e.value.workingDays} working day(s)'),
          trailing: Text(hm(e.value.totalSeconds)),
          onTap: () => state.selectUser(e.key),
        ),
      const Divider(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final (value, text) in const [
              ('summary', 'Summary'),
              ('work', 'Work'),
              ('salary', 'Salary'),
              ('projects', 'Projects'),
            ])
              ChoiceChip(
                label: Text(text),
                selected: _report == value,
                onSelected: (_) => setState(() => _report = value),
              ),
          ],
        ),
        if (_report == 'work' || _report == 'salary')
          const UserBar(includeAll: true),
        PeriodSelector(
          value: _selection,
          onChanged: (v) => setState(() => _selection = v),
        ),
        Expanded(
          child: _report == 'summary'
              ? SummaryReport(_selection)
              : _report == 'salary'
              ? SalaryReport(_selection)
              : _report == 'projects'
                  ? ProjectReport(_selection)
                  : SessionsBuilder(
            from: _selection.from,
            to: _selection.to,
            builder: (context, sessions) => ListView(
              padding: const EdgeInsets.all(12),
              children: switch (_selection.kind) {
                Period.day => _daily(sessions),
                Period.month => _monthly(sessions),
                Period.year => _yearly(sessions),
              },
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _daily(List<WorkSession> sessions) {
    final report = PeriodSummary(sessions);
    return [
      Row(children: [
        StatCard('Total worked', hm(report.totalSeconds)),
        StatCard('Intervals', '${sessions.length}'),
      ]),
      if (sessions.any((s) => s.isOpen))
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('The running session is not included in the total.'),
        ),
      ..._perUser(sessions),
      for (final s in sessions)
        SessionTile(s, showUser: context.read<AppState>().allUsers),
    ];
  }

  List<Widget> _monthly(List<WorkSession> sessions) {
    final everyone = context.read<AppState>().allUsers;
    final report = PeriodSummary(sessions);
    return [
      Row(children: [
        StatCard('Grand total', hm(report.totalSeconds)),
        StatCard('Working days', '${report.workingDays}'),
        if (!everyone)
          StatCard('Daily average', hm(report.averageSeconds)),
      ]),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.download),
        label: const Text('Export CSV'),
        onPressed: sessions.isEmpty
            ? null
            : () => _export(
                'work_hours_${_date.year}_${two(_date.month)}.csv',
                monthlyCsv(_date.year, _date.month, sessions,
                    context.read<AppState>().names)),
      ),
      ..._perUser(sessions),
      for (final d in report.days)
        ListTile(
          title: Text(prettyDate(parseDayKey(d.date))),
          subtitle: Text('${d.sessions.length} session(s)'
              '${d.hasOpen ? ', 1 running' : ''}'),
          trailing: Text(hm(d.totalSeconds)),
          onTap: () => setState(() =>
              _selection = Selection(Period.day, parseDayKey(d.date))),
        ),
    ];
  }

  List<Widget> _yearly(List<WorkSession> sessions) {
    final months = monthsOfYear(sessions);
    final all = PeriodSummary(sessions);
    return [
      Row(children: [
        StatCard('Grand total', hm(all.totalSeconds)),
        StatCard('Working days', '${all.workingDays}'),
      ]),
      const SizedBox(height: 16),
      SizedBox(height: 240, child: _YearChart(months)),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.download),
        label: const Text('Export CSV'),
        onPressed: sessions.isEmpty
            ? null
            : () => _export('work_hours_${_date.year}.csv',
                yearlyCsv(_date.year, sessions,
                context.read<AppState>().names)),
      ),
      ..._perUser(sessions),
      for (var i = 0; i < 12; i++)
        ListTile(
          title: Text(monthName(i + 1)),
          subtitle: Text('${months[i].workingDays} working day(s)'),
          trailing: Text(hm(months[i].totalSeconds)),
          onTap: () => setState(() => _selection =
              Selection(Period.month, DateTime(_date.year, i + 1))),
        ),
    ];
  }
}

class _YearChart extends StatelessWidget {
  const _YearChart(this.months);
  final List<PeriodSummary> months;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelSmall!;
    return BarChart(
      BarChartData(
        minY: 0,
        borderData: FlBorderData(show: false),
        gridData: const FlGridData(drawVerticalLine: false),
        barGroups: [
          for (var i = 0; i < 12; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: months[i].totalSeconds / 3600,
                color: colors.primary,
                width: 14,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ]),
        ],
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, meta) =>
                  Text('${v.round()}h', style: label),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(monthName(v.toInt() + 1)[0], style: label),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => colors.inverseSurface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
              '${monthShort(group.x + 1)}\n'
              '${hm(months[group.x].totalSeconds)}',
              label.copyWith(color: colors.onInverseSurface),
            ),
          ),
        ),
      ),
    );
  }
}
