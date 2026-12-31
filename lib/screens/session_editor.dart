import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/work_session.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Add (session == null) or edit an entry.
Future<void> openEditor(BuildContext context, {WorkSession? session}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SessionEditor(session: session)));

class SessionEditor extends StatefulWidget {
  const SessionEditor({super.key, this.session});
  final WorkSession? session;
  @override
  State<SessionEditor> createState() => _SessionEditorState();
}

class _SessionEditorState extends State<SessionEditor> {
  late DateTime _login;
  late DateTime _logout;
  late bool _running;
  late final TextEditingController _notes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.session;
    final now = DateTime.now();
    final minute = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    _login = s?.login ?? minute.subtract(const Duration(hours: 1));
    _logout = s?.logout ?? minute;
    _running = s != null && s.isOpen;
    _notes = TextEditingController(text: s?.notes ?? '');
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDate(DateTime current) async {
    final first = DateTime(2000);
    final last = DateTime.now();
    final initial = current.isAfter(last)
        ? last
        : current.isBefore(first)
            ? first
            : current;
    final d = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: last);
    if (d == null) return null;
    return DateTime(
        d.year, d.month, d.day, current.hour, current.minute, current.second);
  }

  Future<DateTime?> _pickTime(DateTime current) async {
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (t == null) return null;
    return DateTime(
        current.year, current.month, current.day, t.hour, t.minute);
  }

  Future<void> _changeLoginDate() async {
    final picked = await _pickDate(_login);
    if (picked == null || !mounted) return;
    setState(() {
      // Keep the same day gap between login and logout.
      final gap = DateTime.utc(_logout.year, _logout.month, _logout.day)
          .difference(DateTime.utc(_login.year, _login.month, _login.day))
          .inDays;
      _login = picked;
      _logout = DateTime(picked.year, picked.month, picked.day + gap,
          _logout.hour, _logout.minute, _logout.second);
    });
  }

  Future<void> _changeLogoutTime() async {
    var picked = await _pickTime(_logout);
    if (picked == null || !mounted) return;
    // 22:00 -> 06:00 on the same date means a night shift ending next day.
    if (!picked.isAfter(_login) && dayKey(picked) == dayKey(_login)) {
      picked = DateTime(picked.year, picked.month, picked.day + 1,
          picked.hour, picked.minute);
    }
    setState(() => _logout = picked!);
  }

  Future<void> _save() async {
    if (_saving) return;
    final state = context.read<AppState>();
    final old = widget.session;
    if (!_running && _logout.difference(_login).inHours >= 16) {
      final ok = await confirm(context, 'Very long session',
          'This entry is ${hm(_logout.difference(_login).inSeconds)}.', 'Save');
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    final error = await state.saveSession(WorkSession(
      id: old?.id,
      // An unchanged login keeps its original date, even after a time-zone move.
      date: old != null && old.login == _login ? old.date : dayKey(_login),
      login: _login,
      logout: _running ? null : _logout,
      notes: _notes.text.trim(),
    ));
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
      showMessage(context, error);
    }
  }

  Widget _row(String label, DateTime value, VoidCallback onDate,
          VoidCallback onTime) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: onDate,
                  icon: const Icon(Icons.calendar_today),
                  label: Text(prettyDate(value))),
              OutlinedButton.icon(
                  onPressed: onTime,
                  icon: const Icon(Icons.access_time),
                  label: Text(clock(value))),
            ]),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.session == null ? 'Add entry' : 'Edit entry')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _row('Login', _login, _changeLoginDate, () async {
            final t = await _pickTime(_login);
            if (t != null && mounted) setState(() => _login = t);
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Still working (no logout yet)'),
            value: _running,
            onChanged: (v) => setState(() => _running = v),
          ),
          if (!_running)
            _row('Logout', _logout, () async {
              final d = await _pickDate(_logout);
              if (d != null && mounted) setState(() => _logout = d);
            }, _changeLogoutTime),
          TextField(
            controller: _notes,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Notes (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
