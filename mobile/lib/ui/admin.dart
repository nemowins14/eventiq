// Screens for administrators: approvals, accounts, venues and organizations.
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/styles.dart';
import 'team.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  Future<List<List<Json>>> load() {
    return Future.wait([
      EventApi.instance.getList('/events/mine'),
      EventApi.instance.getList('/venues'),
      EventApi.instance.getList('/organizations'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<List<Json>>>(
      name: 'admin',
      load: load,
      builder: (data, reload) {
        final [events, venues, organizations] = data;
        final pending = events.where((event) => event['status'] == 'pending').toList();

        /// Send a request, show the result and load the page again.
        Future<void> run(String path, String success, [Json? body]) async {
          await attempt(() => EventApi.instance.post(path, body), success);
          await reload();
        }

        return [
          Card(
            child: ListTile(
              leading: const Icon(Icons.manage_accounts_outlined, color: ocean),
              title: const Text('Accounts'),
              subtitle: const Text('See all e-mails, block people or remove access'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, const AccountsPage()),
            ),
          ),
          const Heading('Event approval queue'),
          if (pending.isEmpty) const EmptyNote('No events are waiting for approval.'),
          for (final event in pending)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    ListTile(
                      title: Text(event['title']),
                      subtitle: Text(
                        '${event['organization_name']}\n'
                        '${dateText(event['starts_at'])}  •  ${event['venue_name']}  •  '
                        '${event['capacity']} seats',
                      ),
                    ),
                    OverflowBar(
                      alignment: MainAxisAlignment.end,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () =>
                              run('/admin/events/${event['id']}/reject', 'Event rejected'),
                          child: const Text('Reject'),
                        ),
                        FilledButton(
                          onPressed: () =>
                              run('/admin/events/${event['id']}/approve', 'Event approved'),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          Heading(
            'Venues',
            onAdd: () async {
              final values = await askTexts(context, 'New venue', ['Name', 'Building', 'Capacity']);
              if (values == null) return;
              final capacity = int.tryParse(values[2]);
              if (capacity == null) {
                return showMessage('Enter the capacity as a number', error: true);
              }
              await run('/admin/venues', 'Venue added', {
                'name': values[0],
                'building': values[1],
                'capacity': capacity,
              });
            },
          ),
          for (final venue in venues)
            ListTile(
              title: Text(venue['name']),
              subtitle: Text(venue['building']),
              trailing: Text('${venue['capacity']} seats'),
            ),

          Heading(
            'Organizations',
            onAdd: () async {
              final values = await askTexts(context, 'New organization', ['Name', 'Description']);
              if (values == null) return;
              await run('/admin/organizations', 'Organization added', {
                'name': values[0],
                'description': values[1],
              });
            },
          ),
          const Text('Tap an organization to manage its team.', style: TextStyle(color: muted)),
          for (final organization in organizations)
            ListTile(
              title: Text(organization['name']),
              subtitle: Text(organization['description']),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, TeamPage(organization)),
            ),
        ];
      },
    );
  }
}

// ---------------------------------------------------------------- Accounts

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  String search = '';

  Future<void> setBlocked(Json user, bool blocked, Future<void> Function() reload) async {
    if (blocked) {
      final sure = await confirm(
        context,
        'Block ${user['name']}?',
        'This person is logged out now and cannot log in until you unblock the account.',
        'Block',
      );
      if (!sure) return;
    }
    await attempt(
      () => EventApi.instance.patch('/admin/users/${user['id']}', {'blocked': blocked}),
      blocked ? 'Account blocked' : 'Account unblocked',
    );
    await reload();
  }

  Future<void> removeAccess(Json user, Json club, Future<void> Function() reload) async {
    await attempt(
      () => EventApi.instance.post('/organizations/${club['id']}/team/${user['id']}/remove'),
      'Access to ${club['name']} removed',
    );
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      body: DataView<List<Json>>(
        name: 'accounts',
        load: () => EventApi.instance.getList('/admin/users'),
        builder: (users, reload) {
          final found = users
              .where((user) => '${user['email']} ${user['name']}'.toLowerCase().contains(search))
              .toList();
          return [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search by e-mail or name',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (text) => setState(() => search = text.toLowerCase()),
            ),
            EmptyNote('${found.length} of ${users.length} accounts'),
            for (final user in found) accountCard(user, reload),
          ];
        },
      ),
    );
  }

  Widget accountCard(Json user, Future<void> Function() reload) {
    final clubs = [
      for (final club in user['clubs']) '${accessNames[club['access']]} in ${club['name']}',
    ];
    final role = user['role'] == 'admin' ? 'Administrator' : 'Student';
    return Card(
      child: ListTile(
        title: Text(user['email']),
        subtitle: Text('${user['name']}\n${clubs.isEmpty ? role : clubs.join('\n')}'),
        trailing: user['role'] == 'admin'
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (user['blocked']) const StatusLabel('blocked'),
                  PopupMenuButton<VoidCallback>(
                    tooltip: 'Change account',
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: () => setBlocked(user, !user['blocked'], reload),
                        child: Text(user['blocked'] ? 'Unblock' : 'Block'),
                      ),
                      for (final club in user['clubs'])
                        PopupMenuItem(
                          value: () => removeAccess(user, club, reload),
                          child: Text('Remove access to ${club['name']}'),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
