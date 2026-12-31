import 'package:material_ui/material_ui.dart';

import '../utils/format.dart';
import 'common.dart';

enum Period { day, month, year }

/// A chosen day, month or year.
class Selection {
  Selection(this.kind, this.date);
  final Period kind;
  final DateTime date;

  DateTime get _start => switch (kind) {
        Period.day => date,
        Period.month => DateTime(date.year, date.month),
        Period.year => DateTime(date.year),
      };
  DateTime get _end => switch (kind) {
        Period.day => date,
        Period.month => DateTime(date.year, date.month + 1, 0),
        Period.year => DateTime(date.year, 12, 31),
      };
  String get from => dayKey(_start);
  String get to => dayKey(_end);
  String get label => switch (kind) {
        Period.day => prettyDate(date),
        Period.month => '${monthName(date.month)} ${date.year}',
        Period.year => '${date.year}',
      };

  Selection move(int by) => Selection(
      kind,
      switch (kind) {
        Period.day => DateTime(date.year, date.month, date.day + by),
        Period.month => DateTime(date.year, date.month + by),
        Period.year => DateTime(date.year + by),
      });
}

/// Daily / Monthly / Yearly switch plus a tappable date, month or year.
class PeriodSelector extends StatelessWidget {
  const PeriodSelector(
      {super.key, required this.value, required this.onChanged});
  final Selection value;
  final ValueChanged<Selection> onChanged;

  Future<void> _pick(BuildContext context) async {
    final DateTime? picked;
    if (value.kind == Period.day) {
      picked = await showDatePicker(
          context: context,
          initialDate: value.date,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100));
    } else {
      picked = await showDialog<DateTime>(
          context: context,
          builder: (_) => _MonthYearDialog(value.date, value.kind));
    }
    if (picked != null) onChanged(Selection(value.kind, picked));
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        SegmentedButton<Period>(
          segments: const [
            ButtonSegment(value: Period.day, label: Text('Daily')),
            ButtonSegment(value: Period.month, label: Text('Monthly')),
            ButtonSegment(value: Period.year, label: Text('Yearly')),
          ],
          selected: {value.kind},
          onSelectionChanged: (s) =>
              onChanged(Selection(s.first, value.date)),
        ),
        PeriodBar(
          label: value.label,
          onPrevious: () => onChanged(value.move(-1)),
          onNext: () => onChanged(value.move(1)),
          onPick: () => _pick(context),
        ),
      ]);
}

class _MonthYearDialog extends StatefulWidget {
  const _MonthYearDialog(this.initial, this.kind);
  final DateTime initial;
  final Period kind;
  @override
  State<_MonthYearDialog> createState() => _MonthYearDialogState();
}

class _MonthYearDialogState extends State<_MonthYearDialog> {
  late int _year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    final months = widget.kind == Period.month;
    final thisYear = DateTime.now().year;
    return AlertDialog(
      title: Text(months ? 'Choose month' : 'Choose year'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (months)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                  onPressed: () => setState(() => _year--),
                  icon: const Icon(Icons.chevron_left)),
              Text('$_year'),
              IconButton(
                  onPressed: () => setState(() => _year++),
                  icon: const Icon(Icons.chevron_right)),
            ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (months)
              for (var m = 1; m <= 12; m++)
                ChoiceChip(
                  label: Text(monthShort(m)),
                  selected: _year == widget.initial.year &&
                      m == widget.initial.month,
                  onSelected: (_) =>
                      Navigator.pop(context, DateTime(_year, m)),
                )
            else
              for (var y = thisYear - 10; y <= thisYear + 1; y++)
                ChoiceChip(
                  label: Text('$y'),
                  selected: y == widget.initial.year,
                  onSelected: (_) => Navigator.pop(context, DateTime(y)),
                ),
          ]),
        ]),
      ),
    );
  }
}
