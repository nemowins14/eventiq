// Screens for every user: discover, event details, tickets, notifications, profile.
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/api.dart';
import '../core/styles.dart';
import 'auth.dart';

// ---------------------------------------------------------------- Discover

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  String search = '';

  bool matches(Json event) {
    return '${event['title']} ${event['category']}'.toLowerCase().contains(search.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<Json>>(
      name: 'events',
      load: () => EventApi.instance.getList('/events'),
      builder: (events, reload) {
        final found = events.where(matches).toList();
        return [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search by title or category',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (text) => setState(() => search = text),
          ),
          const SizedBox(height: 24),
          if (found.isEmpty) const EmptyNote('No events found.'),
          for (final event in found)
            EventCard(
              event,
              onTap: () async {
                await openPage(context, EventDetailsPage(event));
                reload();
              },
            ),
        ];
      },
    );
  }
}

class EventCard extends StatelessWidget {
  final Json event;
  final VoidCallback onTap;
  const EventCard(this.event, {required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PressCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CategoryIcon(event['category']),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(event['title'], style: cardTitle),
                        const SizedBox(height: 4),
                        Text(
                          '${event['category']}  •  ${event['organization_name']}',
                          style: quietText,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              detail(Icons.schedule_outlined, dateText(event['starts_at']), strong: true),
              const SizedBox(height: 8),
              detail(
                Icons.place_outlined,
                '${event['venue_name']}  •  '
                '${event['places_left']} of ${event['capacity']} seats left',
              ),
              const SizedBox(height: 16),
              StatusLabel(event['status']),
            ],
          ),
        ),
      ),
    );
  }

  Widget detail(IconData icon, String text, {bool strong = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: navy),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: strong ? quietText.copyWith(color: ink, fontWeight: FontWeight.w600) : quietText,
          ),
        ),
      ],
    );
  }
}

/// A picture for the category, because events have no photos. Decoration only.
class CategoryIcon extends StatelessWidget {
  final String category;
  const CategoryIcon(this.category, {super.key});

  @override
  Widget build(BuildContext context) {
    final name = category.toLowerCase();
    final icon = switch (name) {
      _ when name.contains('workshop') => Icons.handyman_outlined,
      _ when name.contains('seminar') || name.contains('talk') => Icons.mic_none_outlined,
      _ when name.contains('career') => Icons.work_outline,
      _ when name.contains('club') || name.contains('social') => Icons.groups_outlined,
      _ when name.contains('compet') => Icons.emoji_events_outlined,
      _ => Icons.event_outlined,
    };
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(corner)),
        child: Icon(icon, size: 28, color: sky),
      ),
    );
  }
}

// ---------------------------------------------------------------- Event details

class EventDetailsPage extends StatelessWidget {
  final Json event;
  const EventDetailsPage(this.event, {super.key});

  Future<void> register(Future<void> Function() reload) async {
    await attempt(() async {
      final result = await EventApi.instance.post('/events/${event['id']}/register');
      showMessage(
        result['status'] == 'confirmed'
            ? 'You are registered. Your ticket is in My tickets.'
            : 'The event is full. You are on the waiting list.',
      );
    });
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Event details')),
      body: DataView<Json>(
        load: () async => await EventApi.instance.get('/events/${event['id']}'),
        builder: (event, reload) => [
          Text(
            event['title'],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 8),
          InfoLine(Icons.schedule, 'When', dateText(event['starts_at'])),
          InfoLine(Icons.place_outlined, 'Where', event['venue_name']),
          InfoLine(Icons.groups_outlined, 'Organized by', event['organization_name']),
          InfoLine(
            Icons.event_seat_outlined,
            'Seats left',
            '${event['places_left']} of ${event['capacity']}',
          ),
          const Heading('About this event'),
          Text(event['description']),
          const SizedBox(height: 24),
          ActionButton(
            event['places_left'] == 0 ? 'Join waiting list' : 'Register for event',
            onPressed: () => register(reload),
          ),
        ],
      ),
    );
  }
}

class InfoLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const InfoLine(this.icon, this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: ocean),
      title: Text(value),
      subtitle: Text(label),
    );
  }
}

// ---------------------------------------------------------------- My tickets

class TicketsPage extends StatelessWidget {
  const TicketsPage({super.key});

  Future<void> cancel(BuildContext context, Json ticket, Future<void> Function() reload) async {
    final sure = await confirm(
      context,
      'Cancel registration?',
      'Your seat may be given to someone on the waiting list.',
      'Cancel registration',
    );
    if (!sure) return;
    await attempt(
      () => EventApi.instance.post('/registrations/${ticket['id']}/cancel'),
      'Your registration was cancelled',
    );
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<Json>>(
      name: 'tickets',
      load: () => EventApi.instance.getList('/registrations/me'),
      builder: (tickets, reload) => [
        const Heading('My tickets'),
        if (tickets.isEmpty) const EmptyNote('Register for an event to get your first ticket.'),
        for (final ticket in tickets) ticketCard(context, ticket, reload),
      ],
    );
  }

  Widget ticketCard(BuildContext context, Json ticket, Future<void> Function() reload) {
    final checkedIn = ticket['checked_in_at'] != null;
    final open = ticket['event_status'] == 'published';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          ListTile(
            title: Text(ticket['event_title'], style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${dateText(ticket['starts_at'])}\n${ticket['venue_name']}'),
            trailing: StatusLabel(
              ticket['event_status'] == 'completed' ? 'completed' : ticket['status'],
            ),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              if (ticket['status'] == 'confirmed' && !checkedIn && open)
                TextButton.icon(
                  onPressed: () => showTicket(context, ticket),
                  icon: const Icon(Icons.qr_code),
                  label: const Text('Show QR ticket'),
                ),
              if (ticket['status'] != 'cancelled' && !checkedIn && open)
                TextButton(
                  onPressed: () => cancel(context, ticket, reload),
                  child: const Text('Cancel'),
                ),
              if (checkedIn)
                TextButton.icon(
                  onPressed: () => showFeedbackDialog(context, ticket),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Checked in. Give feedback'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The QR code contains only the random ticket code, never personal data.
void showTicket(BuildContext context, Json ticket) {
  showDialog(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(ticket['event_title']),
      content: SizedBox(
        width: 260,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(data: ticket['ticket_code'], size: 230, backgroundColor: Colors.white),
            const SizedBox(height: 8),
            const Text('Show this code at the entrance.'),
            const SizedBox(height: 8),
            SelectableText(ticket['ticket_code'], style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: const Text('Done'))],
    ),
  );
}

void showFeedbackDialog(BuildContext context, Json ticket) {
  var rating = 5;
  var comment = '';
  showDialog(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (_, refresh) => AlertDialog(
        title: const Text('How was the event?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    tooltip: '$star stars',
                    onPressed: () => refresh(() => rating = star),
                    icon: Icon(star <= rating ? Icons.star : Icons.star_border, color: ocean),
                  ),
              ],
            ),
            const Text('The organizers see your rating and comment without your name.'),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(labelText: 'Comment (optional)'),
              onChanged: (text) => comment = text,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close')),
          FilledButton(
            onPressed: () async {
              await attempt(
                () => EventApi.instance.post('/registrations/${ticket['id']}/feedback', {
                  'rating': rating,
                  'comment': comment,
                }),
                'Thank you for your feedback',
              );
              if (dialog.mounted) Navigator.pop(dialog);
            },
            child: const Text('Send'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- Notifications

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  /// Opening this page marks everything as read. New ones stay highlighted this time.
  Future<List<Json>> load() async {
    final notes = await EventApi.instance.getList('/notifications');
    if (notes.any((note) => !note['seen'])) {
      await EventApi.instance.post('/notifications/read-all');
    }
    return notes;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: DataView<List<Json>>(
        load: load,
        builder: (notes, _) => [
          if (notes.isEmpty) const EmptyNote('No notifications yet.'),
          for (final note in notes)
            Card(
              color: note['seen'] ? null : pale,
              child: ListTile(
                leading: Icon(
                  note['seen'] ? Icons.notifications_none : Icons.notifications_active,
                  color: ocean,
                ),
                title: Text(note['title']),
                subtitle: Text('${note['message']}\n${dateText(note['created_at'])}'),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Profile

class ProfilePage extends StatelessWidget {
  final Future<void> Function() onLogout;
  const ProfilePage({required this.onLogout, super.key});

  Future<void> changePassword(BuildContext context) async {
    final values = await askTexts(context, 'Change password', [
      'Current password',
      'New password (8+ characters)',
    ]);
    if (values == null) return;
    await attempt(
      () => EventApi.instance.post('/auth/password', {
        'old_password': values[0],
        'new_password': values[1],
      }),
      'Password changed',
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = EventApi.instance.user!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Heading('My profile'),
        InfoLine(Icons.person_outline, 'Name', user['name']),
        InfoLine(Icons.mail_outline, 'E-mail', user['email']),
        InfoLine(Icons.badge_outlined, 'Role', user['role']),
        const SizedBox(height: 16),
        if (!isOnlineVersion)
          OutlinedButton.icon(
            onPressed: () => showServerDialog(context),
            icon: const Icon(Icons.settings_ethernet),
            label: const Text('Backend address'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => changePassword(context),
          icon: const Icon(Icons.lock_outline),
          label: const Text('Change password'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}
