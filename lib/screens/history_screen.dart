import 'package:material_ui/material_ui.dart';

import '../services/report_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'session_editor.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _move(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final last = DateTime(_month.year, _month.month + 1, 0);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add',
        onPressed: () => openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Add entry'),
      ),
      body: Column(
        children: [
          PeriodBar(
            label: '${monthName(_month.month)} ${_month.year}',
            onPrevious: () => _move(-1),
            onNext: () => _move(1),
          ),
          Expanded(
            child: SessionsBuilder(
              from: dayKey(_month),
              to: dayKey(last),
              builder: (context, sessions) {
                if (sessions.isEmpty) {
                  return const Center(child: Text('No entries this month.'));
                }
                final days = groupByDay(sessions).reversed.toList();
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: days.length,
                  itemBuilder: (context, i) {
                    final day = days[i];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text(
                            '${prettyDate(parseDayKey(day.date))}  •  '
                            '${hm(day.totalSeconds)}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        for (final s in day.sessions) SessionTile(s),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
