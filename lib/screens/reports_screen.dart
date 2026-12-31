import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/work_session.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../services/report_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

enum ReportKind { day, month, year }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportKind _kind = ReportKind.month;
  DateTime _date = DateTime.now();

  void _move(int by) => setState(() {
        _date = switch (_kind) {
          ReportKind.day =>
            DateTime(_date.year, _date.month, _date.day + by),
          ReportKind.month => DateTime(_date.year, _date.month + by),
          ReportKind.year => DateTime(_date.year + by),
        };
      });

  Future<void> _pickDay() async {
    final first = DateTime(2000);
    final last = DateTime(2100);
    final d = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: first,
        lastDate: last);
    if (d != null && mounted) setState(() => _date = d);
  }

  Future<void> _export(String name, String csv) async {
    try {
      final saved = await FileService.saveText(name, csv,
          mimeType: 'text/csv', bom: true);
      if (saved && mounted) showMessage(context, 'Saved $name');
    } catch (e) {
      if (mounted) showMessage(context, 'Export failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final y = _date.year;
    final m = _date.month;
    final (from, to, label) = switch (_kind) {
      ReportKind.day => (dayKey(_date), dayKey(_date), prettyDate(_date)),
      ReportKind.month => (
          dayKey(DateTime(y, m)),
          dayKey(DateTime(y, m + 1, 0)),
          '${monthName(m)} $y'
        ),
      ReportKind.year => ('$y-01-01', '$y-12-31', '$y'),
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SegmentedButton<ReportKind>(
            segments: const [
              ButtonSegment(value: ReportKind.day, label: Text('Daily')),
              ButtonSegment(value: ReportKind.month, label: Text('Monthly')),
              ButtonSegment(value: ReportKind.year, label: Text('Yearly')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
        ),
        PeriodBar(
          label: label,
          onPrevious: () => _move(-1),
          onNext: () => _move(1),
          onPick: _kind == ReportKind.day ? _pickDay : null,
        ),
        Expanded(
          child: SessionsBuilder(
            from: from,
            to: to,
            builder: (context, sessions) => ListView(
              padding: const EdgeInsets.all(12),
              children: switch (_kind) {
                ReportKind.day => _daily(sessions),
                ReportKind.month => _monthly(sessions),
                ReportKind.year => _yearly(sessions),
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
      for (final s in sessions) SessionTile(s),
    ];
  }

  List<Widget> _monthly(List<WorkSession> sessions) {
    final report = PeriodSummary(sessions);
    return [
      Row(children: [
        StatCard('Grand total', hm(report.totalSeconds)),
        StatCard('Working days', '${report.workingDays}'),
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
                monthlyCsv(_date.year, _date.month, sessions)),
      ),
      for (final d in report.days)
        ListTile(
          title: Text(prettyDate(parseDayKey(d.date))),
          subtitle: Text('${d.sessions.length} session(s)'
              '${d.hasOpen ? ', 1 running' : ''}'),
          trailing: Text(hm(d.totalSeconds)),
          onTap: () => setState(() {
            _date = parseDayKey(d.date);
            _kind = ReportKind.day;
          }),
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
                yearlyCsv(_date.year, sessions)),
      ),
      for (var i = 0; i < 12; i++)
        ListTile(
          title: Text(monthName(i + 1)),
          subtitle: Text('${months[i].workingDays} working day(s)'),
          trailing: Text(hm(months[i].totalSeconds)),
          onTap: () => setState(() {
            _date = DateTime(_date.year, i + 1);
            _kind = ReportKind.month;
          }),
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
