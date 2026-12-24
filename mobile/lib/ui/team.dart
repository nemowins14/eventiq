// The team of a club: who can create events and who can check tickets.
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/styles.dart';

/// The names of the access levels in the app.
const accessNames = {
  'leader': 'Main organizer',
  'organizer': 'Organizer',
  'scanner': 'Ticket checker',
};

const accessHelp = {
  'leader': 'Everything, and manages the team',
  'organizer': 'Creates events and checks tickets',
  'scanner': 'Only checks tickets',
};

/// The clubs of a main organizer. Tap one to manage its team.
class MyTeamsPage extends StatelessWidget {
  const MyTeamsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: header('My team'),
      body: DataView<List<Json>>(
        name: 'clubs',
        load: () => EventApi.instance.getList('/organizations'),
        builder: (clubs, _) => [
          if (clubs.isEmpty)
            const EmptyNote('You are not in a team yet.', icon: Icons.groups_outlined),
          for (final club in clubs) clubCard(context, club),
        ],
      ),
    );
  }

  Widget clubCard(BuildContext context, Json club) {
    final canManage = club['access'] == 'leader' || club['access'] == 'admin';
    final row = Tile(
      leading: const IconTile(Icons.groups_outlined),
      title: Text(club['name']),
      subtitle: Text(
        canManage
            ? 'Add people and choose what they can do'
            : 'Only the main organizer can manage this team',
      ),
      trailing: canManage ? const Icon(Icons.chevron_right_outlined) : null,
    );
    if (!canManage) return Panel(child: row);
    return PressCard(onTap: () => openPage(context, TeamPage(club)), child: row);
  }
}

class TeamPage extends StatelessWidget {
  final Json club;
  const TeamPage(this.club, {super.key});

  String get path => '/organizations/${club['id']}/team';
  bool get isAdmin => EventApi.instance.user?['role'] == 'admin';

  Future<void> save(BuildContext context, Future<void> Function() reload, [Json? person]) async {
    final data = await showDialog<Json>(
      context: context,
      builder: (_) => PersonDialog(isAdmin: isAdmin, person: person),
    );
    if (data == null) return;
    await attempt(() async {
      final result = await EventApi.instance.post(path, data);
      showMessage(
        result['created']
            ? 'Account created. Give ${result['name']} the e-mail and password.'
            : '${result['name']}: ${accessNames[result['access']]}',
      );
    });
    await reload();
  }

  Future<void> remove(BuildContext context, Json person, Future<void> Function() reload) async {
    final sure = await confirm(
      context,
      'Remove ${person['name']}?',
      'This person keeps the account, but can no longer manage ${club['name']}.',
      'Remove',
    );
    if (!sure) return;
    await attempt(() => EventApi.instance.post('$path/${person['id']}/remove'), 'Access removed');
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: header(club['name']),
      body: DataView<List<Json>>(
        load: () => EventApi.instance.getList(path),
        builder: (team, reload) => [
          FilledButton.icon(
            onPressed: () => save(context, reload),
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('Add a person'),
          ),
          const SizedBox(height: 24),
          if (team.isEmpty)
            const EmptyNote('Nobody is in this team yet.', icon: Icons.groups_outlined),
          for (final person in team)
            Panel(
              child: Tile(
                leading: Avatar(person['name']),
                title: Text(person['name']),
                subtitle: Text('${person['email']}\n${accessNames[person['access']]}'),
                // Only an administrator can change a main organizer.
                trailing: person['access'] == 'leader' && !isAdmin
                    ? null
                    : PopupMenuButton<VoidCallback>(
                        tooltip: 'Change access',
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: () => save(context, reload, person),
                            child: const Text('Change access'),
                          ),
                          PopupMenuItem(
                            value: () => remove(context, person, reload),
                            child: const Text('Remove from team', style: TextStyle(color: danger)),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Add a person, or change the access of someone who is already in the team.
class PersonDialog extends StatefulWidget {
  final bool isAdmin;
  final Json? person;
  const PersonDialog({required this.isAdmin, this.person, super.key});

  @override
  State<PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<PersonDialog> {
  late String access = widget.person?['access'] ?? 'scanner';
  late String email = widget.person?['email'] ?? '';
  String name = '';
  String password = '';

  Widget field(String label, void Function(String text) onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        decoration: InputDecoration(labelText: label),
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.person == null;
    return AlertDialog(
      title: Text(isNew ? 'Add a person' : widget.person!['name']),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isNew) ...[
              const Text(
                'If the e-mail already has an account, you can leave name and password empty.',
                style: quietText,
              ),
              const SizedBox(height: 16),
              field('E-mail', (text) => email = text.trim()),
              field('Name', (text) => name = text.trim()),
              field('First password (8+ characters)', (text) => password = text),
            ],
            RadioGroup<String>(
              groupValue: access,
              onChanged: (value) => setState(() => access = value!),
              child: Column(
                children: [
                  for (final option in accessNames.keys)
                    if (option != 'leader' || widget.isAdmin)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: option,
                        title: Text(accessNames[option]!, style: rowTitle),
                        subtitle: Text(accessHelp[option]!, style: quietText),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            'email': email,
            'name': name,
            'password': password,
            'access': access,
          }),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
