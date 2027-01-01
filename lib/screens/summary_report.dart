import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../services/file_service.dart';
import '../services/pdf_service.dart';
import '../services/summary_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';
import '../widgets/project_widgets.dart';

class SummaryReport extends StatelessWidget {
  const SummaryReport(this.selection, {super.key});
  final Selection selection;

  Future<Summary> _load(AppState state) async => buildSummary(
        selection: selection,
        allSessions: await state.db.allSessions(),
        allAdjustments: await state.db
            .adjustmentsBetween('0000-01-01', '9999-12-31'),
        allProjects: await state.db.projects(),
        names: state.names,
        overtime: await state.db.overtime(),
      );

  Future<void> _pdf(BuildContext context, Summary s) async {
    final state = context.read<AppState>();
    try {
      final bytes = await summaryPdf(
          s, selection.label, state.names, state.projectNames);
      final saved = await FileService.saveBytes(
          'report_${selection.from}_to_${selection.to}.pdf', bytes,
          mimeType: 'application/pdf');
      if (saved && context.mounted) showMessage(context, 'PDF saved.');
    } catch (e) {
      if (context.mounted) showMessage(context, 'PDF failed: $e');
    }
  }

  String _change(Summary s) {
    if (s.previousSeconds == 0) return 'Hours worked';
    final pct =
        ((s.seconds - s.previousSeconds) * 100 / s.previousSeconds).round();
    return 'Hours (${pct >= 0 ? '+' : ''}$pct% vs previous)';
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    Widget title(String text) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(text, style: theme.textTheme.titleMedium),
        );

    return Loader<Summary>(
      id: '${selection.from}|${selection.to}',
      load: () => _load(state),
      builder: (context, s) {
        final most = s.employees.isEmpty ? 0 : s.employees.first.seconds;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(children: [
              StatCard(_change(s), hm(s.seconds)),
              StatCard('Salary earned', rupees(s.earnedPaise)),
            ]),
            Row(children: [
              StatCard('Project cost', rupees(s.projectCostPaise)),
              StatCard('Paid and advances', rupees(s.paidPaise)),
            ]),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Download PDF report'),
              onPressed: () => _pdf(context, s),
            ),
            if (s.unlinkedSeconds > 0)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_off),
                  title: Text('${hm(s.unlinkedSeconds)} without a project'),
                  subtitle: const Text(
                      'Open a project and tap "Add earlier logins".'),
                ),
              ),
            if (s.bars.isNotEmpty) ...[
              title(selection.kind == Period.month
                  ? 'Hours per day'
                  : 'Hours per month'),
              SizedBox(height: 180, child: _Bars(s.bars)),
            ],
            title('Employees'),
            if (s.employees.isEmpty) const Text('No work in these dates.'),
            for (final e in s.employees)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(e.name,
                                style: theme.textTheme.titleSmall)),
                        Text('${hm(e.seconds)}  •  ${e.days} day(s)'),
                      ]),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(99),
                          value: most == 0 ? 0.0 : e.seconds / most),
                      const SizedBox(height: 8),
                      Text('Earned ${rupees(e.earnedPaise)}  •  '
                          'Balance ${rupees(e.balancePaise)}'),
                    ],
                  ),
                ),
              ),
            title('Projects'),
            if (s.projects.isEmpty) const Text('No projects yet.'),
            for (final p in s.projects)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(p.whole.project.name,
                                style: theme.textTheme.titleSmall)),
                        HealthChip(p.whole.health),
                      ]),
                      Text('In these dates: ${hm(p.seconds)}, '
                          '${rupees(p.costPaise)}'),
                      const SizedBox(height: 8),
                      EstimateBar(p.whole),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars(this.bars);
  final List<(String, int)> bars;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelSmall!;
    final daily = bars.length > 12;
    return BarChart(BarChartData(
      minY: 0,
      borderData: FlBorderData(show: false),
      gridData: const FlGridData(drawVerticalLine: false),
      barGroups: [
        for (var i = 0; i < bars.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
                toY: bars[i].$2 / 3600,
                color: colors.primary,
                width: daily ? 6 : 14),
          ]),
      ],
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              getTitlesWidget: (v, meta) =>
                  Text('${v.round()}h', style: label)),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            getTitlesWidget: (v, meta) {
              final i = v.toInt();
              // Every fifth day, so labels do not collide.
              if (daily && i % 5 != 0) return const SizedBox.shrink();
              return Text(daily ? bars[i].$1 : bars[i].$1[0], style: label);
            },
          ),
        ),
      ),
    ));
  }
}
