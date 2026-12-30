// Screens for administrators: approvals, accounts, venues and organizations.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/styles.dart';
import 'organizer.dart';
import 'student.dart';
import 'team.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  Future<List<dynamic>> load() {
    return Future.wait<dynamic>([
      EventApi.instance.getList('/events/mine'),
      EventApi.instance.getList('/venues'),
      EventApi.instance.getList('/organizations'),
      EventApi.instance.get('/admin/example-events'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<dynamic>>(
      name: 'admin',
      load: load,
      builder: (data, reload) {
        final events = data[0] as List<Json>, venues = data[1] as List<Json>;
        final organizations = data[2] as List<Json>;
        final int examples = data[3]['events'];
        final pending = events.where((event) => event['status'] == 'pending').toList();

        /// Send a request, show the result and load the page again.
        Future<void> run(String path, String success, [Json? body]) async {
          await attempt(() => EventApi.instance.post(path, body), success);
          await reload();
        }

        return [
          PressCard(
            onTap: () => openPage(context, const AccountsPage()),
            child: const Tile(
              leading: IconTile(Icons.manage_accounts_outlined),
              title: Text('Accounts'),
              subtitle: Text('See all e-mails, set a new password or block people'),
              trailing: Icon(Icons.chevron_right_outlined),
            ),
          ),
          PressCard(
            onTap: () => openPage(context, TeamAccountsPage(organizations)),
            child: const Tile(
              leading: IconTile(Icons.group_add_outlined),
              title: Text('Team accounts'),
              subtitle: Text('Create ready accounts for every organization'),
              trailing: Icon(Icons.chevron_right_outlined),
            ),
          ),
          const Heading('Event approval queue'),
          if (pending.isEmpty)
            const EmptyNote('No events are waiting for approval.', icon: Icons.task_alt_outlined),
          for (final event in pending)
            Panel(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Tile(
                      leading: CategoryIcon(event['category']),
                      title: Text(event['title'], style: cardTitle),
                      subtitle: Text(
                        '${event['organization_name']}\n'
                        '${dateText(event['starts_at'])}  •  ${event['venue_name']}  •  '
                        '${venueSize(event)}',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: OverflowBar(
                        alignment: MainAxisAlignment.end,
                        spacing: 8,
                        overflowSpacing: 8,
                        children: [
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: danger),
                            onPressed: () =>
                                run('/admin/events/${event['id']}/reject', 'Event rejected'),
                            icon: const Icon(Icons.close_outlined),
                            label: const Text('Reject'),
                          ),
                          FilledButton.icon(
                            onPressed: () =>
                                run('/admin/events/${event['id']}/approve', 'Event approved'),
                            icon: const Icon(Icons.check_outlined),
                            label: const Text('Approve'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Heading(
            'Venues',
            onAdd: () async {
              final values = await askTexts(context, 'New venue', [
                'Name',
                'Building',
                'Seats (0 for an open area)',
              ]);
              if (values == null) return;
              final capacity = int.tryParse(values[2]);
              if (capacity == null) {
                return showMessage('Enter the seats as a number', error: true);
              }
              await run('/admin/venues', 'Venue added', {
                'name': values[0],
                'building': values[1],
                'capacity': capacity,
              });
            },
          ),
          if (venues.isNotEmpty)
            Panel.rows([
              for (final venue in venues)
                Tile(
                  leading: const IconTile(Icons.place_outlined),
                  title: Text(venue['name']),
                  subtitle: venue['building'] == '' ? null : Text(venue['building']),
                  trailing: Text(venue['capacity'] == 0 ? 'No limit' : venueSize(venue)),
                ),
            ]),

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
          const SmallNote('Tap an organization to manage its team.'),
          if (organizations.isNotEmpty)
            Panel.rows([
              for (final organization in organizations)
                Tile(
                  leading: const IconTile(Icons.groups_outlined),
                  title: Text(organization['name']),
                  subtitle: Text(organization['description']),
                  trailing: const Icon(Icons.chevron_right_outlined),
                  onTap: () => openPage(context, TeamPage(organization)),
                ),
            ]),

          const Heading('Example events'),
          SmallNote(
            examples == 0
                ? 'Adds example events with invented visitors, so Insights has data to show in a '
                      'demonstration. You can remove them again.'
                : '$examples example events with invented visitors are included in Insights. '
                      'Remove them before real use.',
          ),
          OutlinedButton.icon(
            onPressed: () async {
              if (examples == 0) return run('/admin/example-events', 'Example events added');
              final sure = await confirm(
                context,
                'Remove example events?',
                'The $examples example events and their invented visitors are deleted. '
                    'Real events and accounts stay.',
                'Remove',
              );
              if (sure) await run('/admin/example-events/remove', 'Example events removed');
            },
            icon: Icon(examples == 0 ? Icons.add_outlined : Icons.delete_outline),
            label: Text(examples == 0 ? 'Add example events' : 'Remove example events'),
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

  Future<void> setPassword(Json user) async {
    final values = await askTexts(context, user['name'], [
      'New password (8+ characters)',
    ], hidePasswords: false);
    if (values == null) return;
    await attempt(
      () =>
          EventApi.instance.post('/admin/users/${user['id']}/password', {'password': values.first}),
      'New password saved. Give it to ${user['name']}.',
    );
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
      appBar: header('Accounts'),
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
                prefixIcon: Icon(Icons.search_outlined),
              ),
              onChanged: (text) => setState(() => search = text.toLowerCase()),
            ),
            const SizedBox(height: 8),
            SmallNote('${found.length} of ${users.length} accounts'),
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
    return Panel(
      child: Tile(
        leading: Avatar(user['name']),
        title: Text(user['email']),
        subtitle: Text('${user['name']}\n${clubs.isEmpty ? role : clubs.join('\n')}'),
        trailing: user['role'] == 'admin'
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (user['blocked']) const Flexible(child: StatusLabel('blocked')),
                  PopupMenuButton<VoidCallback>(
                    tooltip: 'Change account',
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: () => setPassword(user),
                        child: const Text('Set new password'),
                      ),
                      PopupMenuItem(
                        value: () => setBlocked(user, !user['blocked'], reload),
                        child: Text(
                          user['blocked'] ? 'Unblock' : 'Block',
                          style: TextStyle(color: user['blocked'] ? null : danger),
                        ),
                      ),
                      for (final club in user['clubs'])
                        PopupMenuItem(
                          value: () => removeAccess(user, club, reload),
                          child: Text(
                            'Remove access to ${club['name']}',
                            style: const TextStyle(color: danger),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Team accounts

/// Creates a main organizer, an organizer and two ticket checkers for every organization.
class TeamAccountsPage extends StatefulWidget {
  final List<Json> organizations;
  const TeamAccountsPage(this.organizations, {super.key});

  @override
  State<TeamAccountsPage> createState() => _TeamAccountsPageState();
}

class _TeamAccountsPageState extends State<TeamAccountsPage> {
  String ending = '';
  bool busy = false;
  int done = 0;
  final teams = <Json>[]; // the answers of the server with new accounts
  final skipped = <String>[];

  Future<void> create() async {
    setState(() {
      busy = true;
      done = 0;
      skipped.clear();
    });
    await attempt(() async {
      // One request for each organization, because the free server is slow.
      for (final club in widget.organizations) {
        final result = await EventApi.instance.post('/organizations/${club['id']}/team-accounts', {
          'ending': ending,
        });
        if (!mounted) return;
        setState(() {
          done++;
          if (result['created'].isNotEmpty) teams.add(result);
          skipped.addAll(List<String>.from(result['skipped']));
        });
      }
      if (teams.isEmpty) showMessage('Every organization already has its accounts');
    });
    if (mounted) setState(() => busy = false);
  }

  String get list => [
    for (final team in teams)
      [
        '${team['organization']} (password: ${team['password']})',
        for (final person in team['created'])
          '${accessNames[person['access']]}: ${person['email']}',
      ].join('\n'),
  ].join('\n\n');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: header('Team accounts'),
      body: ListView(
        padding: pagePadding(context),
        children: [
          const SmallNote(
            'Every organization gets a main organizer, an organizer and two ticket checkers. '
            'For Careem the e-mails are careem_main@gmail.com, careem_organize@gmail.com, '
            'careem1@gmail.com and careem2@gmail.com. Accounts that already exist are not changed.',
          ),
          const SizedBox(height: 16),
          TextField(
            enabled: !busy,
            decoration: InputDecoration(
              labelText: 'End of the passwords (4+ characters)',
              helperText: 'The password of Careem will be careem$ending',
              helperMaxLines: 3,
            ),
            onChanged: (text) => setState(() => ending = text.trim()),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy || ending.length < 4 ? null : create,
            icon: const Icon(Icons.group_add_outlined),
            label: Text(
              busy ? 'Creating: $done of ${widget.organizations.length}' : 'Create accounts',
            ),
          ),
          if (teams.isNotEmpty) ...[
            const Heading('New accounts'),
            const SmallNote(
              'Copy this list now. The passwords are not shown again, but you can set a new one '
              'in Accounts.',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: list));
                showMessage('Copied');
              },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy the list'),
            ),
            const SizedBox(height: 16),
            for (final team in teams)
              Panel(
                child: Tile(
                  leading: const IconTile(Icons.groups_outlined),
                  title: Text(team['organization']),
                  subtitle: Text(
                    [
                      'Password: ${team['password']}',
                      for (final person in team['created'])
                        '${accessNames[person['access']]}: ${person['email']}',
                    ].join('\n'),
                  ),
                ),
              ),
          ],
          if (skipped.isNotEmpty) ...[
            const SizedBox(height: 8),
            SmallNote('Already in use and not changed: ${skipped.join(', ')}'),
          ],
        ],
      ),
    );
  }
}
