import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../state/app_state.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});

  Future<void> _edit(BuildContext context, [AppUser? user]) {
    final state = context.read<AppState>();
    var name = user?.name ?? '';
    var rate = user == null ? '' : amountText(user.ratePaise);
    var applyToPast = false;
    return showForm(
      context,
      title: user == null ? 'Add employee' : 'Edit employee',
      fields: (setState) => [
        field('Name', name, (v) => name = v),
        field('Hourly pay rate (₹)', rate, (v) => rate = v, number: true),
        if (user != null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Also apply this rate to past entries'),
            value: applyToPast,
            onChanged: (v) => setState(() => applyToPast = v ?? false),
          ),
      ],
      onSave: () async {
        final paise = parseRupees(rate);
        if (paise == null) return 'Enter a valid rate.';
        return user == null
            ? state.addUser(name, paise)
            : state.updateUser(user.id, name, paise,
                applyToPast: applyToPast);
      },
    );
  }

  Future<void> _delete(BuildContext context, AppUser user) async {
    final state = context.read<AppState>();
    final ok = await confirm(
        context,
        'Delete ${user.name}?',
        'Their hours and salary entries are erased. Project costs are kept. '
            'This cannot be undone.',
        'Delete');
    if (!ok) return;
    final error = await state.deleteUser(user.id);
    if (error != null && context.mounted) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final users = context.watch<AppState>().users;
    return Scaffold(
      appBar: AppBar(title: const Text('Employees')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Add employee'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          for (final u in users)
            ListTile(
              leading: const Icon(Icons.person),
              title: Text(u.name),
              subtitle: Text(u.ratePaise == 0
                  ? 'No pay rate set'
                  : '${rupees(u.ratePaise)} per hour'),
              onTap: () => _edit(context, u),
              trailing: IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed:
                    users.length > 1 ? () => _delete(context, u) : null,
              ),
            ),
        ],
      ),
    );
  }
}
