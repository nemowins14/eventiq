// Screen for administrators: approvals, venues, organizations and organizers.
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/styles.dart';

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
          for (final organization in organizations)
            ListTile(
              title: Text(organization['name']),
              subtitle: Text(organization['description']),
            ),

          const Heading('Organizers'),
          OutlinedButton.icon(
            icon: const Icon(Icons.manage_accounts_outlined),
            label: const Text('Assign an organizer'),
            onPressed: () async {
              final organizer = await askOrganizer(context, organizations);
              if (organizer == null) return;
              await run('/admin/organizers', 'Organizer access given', organizer);
            },
          ),
        ];
      },
    );
  }
}

/// Ask for the e-mail of a registered user and the organization to manage.
Future<Json?> askOrganizer(BuildContext context, List<Json> organizations) {
  if (organizations.isEmpty) {
    showMessage('Add an organization first', error: true);
    return Future.value();
  }
  var email = '';
  int organizationId = organizations.first['id'];
  return showDialog<Json>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Assign an organizer'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-mail of a registered user'),
            onChanged: (text) => email = text.trim(),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: organizationId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Organization'),
            items: [
              for (final organization in organizations)
                DropdownMenuItem(value: organization['id'], child: Text(organization['name'])),
            ],
            onChanged: (value) => organizationId = value!,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close')),
        FilledButton(
          onPressed: () =>
              Navigator.pop(dialog, {'email': email, 'organization_id': organizationId}),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
