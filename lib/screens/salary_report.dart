import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/adjustment.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../services/payroll_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/period.dart';

typedef _Data = ({
  Map<int, PaySummary> pay,
  Map<int, PaySummary> allTime,
  List<Adjustment> entries,
});

class SalaryReport extends StatelessWidget {
  const SalaryReport(this.selection, {super.key});
  final Selection selection;

  Future<_Data> _load(AppState state) async {
    const first = '0000-01-01';
    const last = '9999-12-31';
    final db = state.db;
    final user = state.viewUserId;
    final overtime = await db.overtime();
    final entries = await db.adjustmentsBetween(selection.from, selection.to,
        userId: user);
    return (
      pay: payroll(
          await db.sessionsBetween(selection.from, selection.to, userId: user),
          entries,
          overtime),
      allTime: payroll(
          await db.sessionsBetween(first, last, userId: user),
          await db.adjustmentsBetween(first, last, userId: user),
          overtime),
      entries: entries,
    );
  }

  Future<void> _addEntry(BuildContext context) {
    final state = context.read<AppState>();
    var userId = state.userId;
    var type = AdjustmentType.payment;
    var amount = '';
    var note = '';
    var date = DateTime.now();
    return showForm(
      context,
      title: 'Add salary entry',
      fields: (setState) => [
        DropdownButton<int>(
          isExpanded: true,
          value: userId,
          items: [
            for (final u in state.users)
              DropdownMenuItem(value: u.id, child: Text(u.name)),
          ],
          onChanged: (v) => setState(() => userId = v!),
        ),
        DropdownButton<AdjustmentType>(
          isExpanded: true,
          value: type,
          items: [
            for (final t in AdjustmentType.values)
              DropdownMenuItem(value: t, child: Text(t.label)),
          ],
          onChanged: (v) => setState(() => type = v!),
        ),
        field('Amount (₹)', '', (v) => amount = v, number: true),
        field('Note (optional)', '', (v) => note = v),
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
      ],
      onSave: () async {
        final paise = parseRupees(amount);
        if (paise == null) return 'Enter a valid amount.';
        return state.change(() => state.db.addAdjustment(Adjustment(
            userId: userId,
            date: dayKey(date),
            type: type,
            amountPaise: paise,
            note: note.trim())));
      },
    );
  }

  Future<void> _export(BuildContext context, Map<int, PaySummary> pay) async {
    final names = context.read<AppState>().names;
    try {
      final name = 'salary_${selection.from}_to_${selection.to}.csv';
      final saved = await FileService.saveText(
          name, salaryCsv(selection.label, pay, names),
          mimeType: 'text/csv', bom: true);
      if (saved && context.mounted) showMessage(context, 'Saved $name');
    } catch (e) {
      if (context.mounted) showMessage(context, 'Export failed: $e');
    }
  }

  Widget _line(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(value,
                style: bold
                    ? const TextStyle(fontWeight: FontWeight.bold)
                    : null),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Loader<_Data>(
      id: '${selection.from}|${selection.to}|${state.viewUserId}',
      load: () => _load(state),
      builder: (context, data) {
        final names = state.names;
        final total =
            data.pay.values.fold(0, (sum, p) => sum + p.grossPaise);
        final balance =
            data.pay.values.fold(0, (sum, p) => sum + p.balancePaise);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(children: [
              StatCard('Salary earned', rupees(total)),
              StatCard('Balance this period', rupees(balance)),
            ]),
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              FilledButton.icon(
                  onPressed: () => _addEntry(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Advance / payment')),
              OutlinedButton.icon(
                  onPressed: data.pay.isEmpty
                      ? null
                      : () => _export(context, data.pay),
                  icon: const Icon(Icons.download),
                  label: const Text('Export CSV')),
            ]),
            if (data.pay.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Nothing to pay in this period.',
                      textAlign: TextAlign.center)),
            for (final e in data.pay.entries)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(names[e.key] ?? '',
                          style: Theme.of(context).textTheme.titleMedium),
                      _line('Regular hours', hm(e.value.regularSeconds)),
                      if (e.value.overtimeSeconds > 0)
                        _line('Overtime hours', hm(e.value.overtimeSeconds)),
                      _line('Regular pay', rupees(e.value.regularPaise)),
                      if (e.value.overtimePaise > 0)
                        _line('Overtime pay', rupees(e.value.overtimePaise)),
                      for (final t in AdjustmentType.values)
                        if (e.value.adjustment(t) > 0)
                          _line(t.label,
                              rupees(t.sign * e.value.adjustment(t))),
                      const Divider(),
                      _line('Balance this period',
                          rupees(e.value.balancePaise),
                          bold: true),
                      _line('Total outstanding (all time)',
                          rupees(data.allTime[e.key]?.balancePaise ?? 0)),
                      if (e.value.unratedSeconds > 0)
                        Text(
                          '${hm(e.value.unratedSeconds)} have no pay rate. '
                          'Set it under Manage employees.',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error),
                        ),
                    ],
                  ),
                ),
              ),
            if (data.entries.isNotEmpty)
              const ListTile(title: Text('Entries in this period')),
            for (final a in data.entries)
              ListTile(
                title: Text('${a.type.label}: ${rupees(a.amountPaise)}'),
                subtitle: Text([
                  names[a.userId] ?? '',
                  prettyDate(parseDayKey(a.date)),
                  if (a.note.isNotEmpty) a.note,
                ].join('  •  ')),
                trailing: IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await confirm(context, 'Delete this entry?',
                        'This cannot be undone.', 'Delete');
                    if (ok) {
                      await state.change(
                          () => state.db.deleteAdjustment(a.id!));
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
