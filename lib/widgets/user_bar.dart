import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../screens/users_screen.dart';
import '../state/app_state.dart';

const _everyone = -1;

/// User drop-down. [includeAll] adds "All users" for History and Reports.
class UserBar extends StatelessWidget {
  const UserBar({super.key, this.includeAll = false});
  final bool includeAll;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        CircleAvatar(
          child: state.allUsers && includeAll
              ? const Icon(Icons.groups)
              : Text(String.fromCharCode(
                      (state.names[state.userId] ?? '?').runes.first)
                  .toUpperCase()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButton<int>(
            isExpanded: true,
            value: includeAll && state.allUsers ? _everyone : state.userId,
            items: [
              if (includeAll)
                const DropdownMenuItem(
                    value: _everyone, child: Text('All employees')),
              for (final u in state.users)
                DropdownMenuItem(value: u.id, child: Text(u.name)),
            ],
            onChanged: state.busy
                ? null
                : (v) => state.selectUser(v == _everyone ? null : v),
          ),
        ),
        IconButton(
          tooltip: 'Manage employees',
          icon: const Icon(Icons.manage_accounts_outlined),
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const UsersScreen())),
        ),
      ]),
    );
  }
}
