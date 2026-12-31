import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/report_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';
import '../widgets/user_bar.dart';
import 'session_editor.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Selection _selection = Selection(Period.month, DateTime.now());

  @override
  Widget build(BuildContext context) {
    final allUsers = context.select<AppState, bool>((s) => s.allUsers);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add',
        onPressed: () => openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Add entry'),
      ),
      body: Column(
        children: [
          const UserBar(includeAll: true),
          PeriodSelector(
            value: _selection,
            onChanged: (v) => setState(() => _selection = v),
          ),
          Expanded(
            child: SessionsBuilder(
              from: _selection.from,
              to: _selection.to,
              builder: (context, sessions) {
                final days = groupByDay(sessions).reversed.toList();
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: days.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      final total = PeriodSummary(sessions);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [
                          StatCard('Total hours', hm(total.totalSeconds)),
                          StatCard('Days worked', '${total.workingDays}'),
                        ]),
                      );
                    }
                    final day = days[i - 1];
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
                        for (final s in day.sessions)
                          SessionTile(s, showUser: allUsers),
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
