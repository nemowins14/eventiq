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
  String? category; // null shows every category

  bool matches(Json event) {
    return (category == null || event['category'] == category) &&
        '${event['title']} ${event['category']}'.toLowerCase().contains(search.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<Json>>(
      name: 'events',
      load: () => EventApi.instance.getList('/events'),
      builder: (events, reload) {
        final categories = {for (final event in events) event['category'] as String}.toList()
          ..sort();
        if (!categories.contains(category)) category = null;
        final found = events.where(matches).toList();
        final everything = search.isEmpty && category == null;

        Future<void> open(Json event) async {
          await openPage(context, EventDetailsPage(event));
          reload();
        }

        return [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: Semantics(
              header: true,
              child: Text("What's on", style: bigTitle.copyWith(fontSize: 32, color: navy)),
            ),
          ),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search by title or category',
              prefixIcon: Icon(Icons.search_outlined),
            ),
            onChanged: (text) => setState(() => search = text),
          ),
          const SizedBox(height: 12),
          if (categories.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  for (final name in [null, ...categories])
                    ChoiceChip(
                      label: Text(name ?? 'All'),
                      selected: category == name,
                      showCheckmark: false,
                      selectedColor: navy,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: category == name ? navy : line),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: category == name ? Colors.white : navy,
                      ),
                      onSelected: (_) => setState(() => category = name),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (found.isEmpty) const EmptyNote('No events found.', icon: Icons.search_off_outlined),
          for (var i = 0; i < found.length; i++)
            if (i == 0 && everything)
              FeaturedEvent(found[i], onTap: () => open(found[i]))
            else
              EventCard(found[i], quiet: true, onTap: () => open(found[i])),
        ];
      },
    );
  }
}

/// Open areas, for example for a bazaar, have no seats and no limit.
bool isOpenArea(Json event) => event['capacity'] == 0;

/// How many seats are left, in words.
String seatsText(Json event) => isOpenArea(event)
    ? 'Open area, no seat limit  •  ${event['registered']} registered'
    : event['places_left'] == 0
    ? 'Full, waiting list open'
    : '${event['places_left']} of ${event['capacity']} seats left';

/// The soonest event, shown large at the top of Discover.
class FeaturedEvent extends StatelessWidget {
  final Json event;
  final VoidCallback onTap;
  const FeaturedEvent(this.event, {required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    const soft = TextStyle(fontSize: 15, height: 1.45, color: Colors.white);
    return NavyPanel(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DateBlock(event['starts_at'], color: Colors.white, textColor: navy),
              const Spacer(),
              CategoryIcon(event['category'], onNavy: true),
            ],
          ),
          const SizedBox(height: 32),
          Text(event['title'], style: bigTitle.copyWith(fontSize: 30, color: Colors.white)),
          const SizedBox(height: 8),
          Text('${event['category']}  •  ${event['organization_name']}', style: soft),
          Text(
            '${dateText(event['starts_at'])}  •  ${event['venue_name']}',
            style: soft.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          if (!isOpenArea(event)) ...[ProgressLine(seatsTaken(event)), const SizedBox(height: 8)],
          Text(seatsText(event), style: soft),
        ],
      ),
    );
  }
}

/// How full an event is, from 0 to 1.
double seatsTaken(Json event) => 1 - (event['places_left'] as int) / (event['capacity'] as int);

class EventCard extends StatelessWidget {
  final Json event;
  final VoidCallback onTap;
  final bool quiet; // on Discover every event is published, so the label says nothing
  const EventCard(this.event, {required this.onTap, this.quiet = false, super.key});

  @override
  Widget build(BuildContext context) {
    final full = event['places_left'] == 0;
    return PressCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DateBlock(event['starts_at'], color: skyTint, textColor: navy),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event['title'], style: cardTitle),
                  const SizedBox(height: 4),
                  Text(
                    '${dateText(event['starts_at'])}  •  ${event['venue_name']}',
                    style: quietText.copyWith(color: ink, fontWeight: FontWeight.w600),
                  ),
                  Text('${event['category']}  •  ${event['organization_name']}', style: quietText),
                  const SizedBox(height: 12),
                  if (!isOpenArea(event)) ...[
                    ProgressLine(seatsTaken(event)),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    seatsText(event),
                    style: full ? quietText.copyWith(color: danger) : quietText,
                  ),
                  if (!quiet) ...[const SizedBox(height: 8), StatusLabel(event['status'])],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture for the category, because events have no photos. Decoration only.
class CategoryIcon extends StatelessWidget {
  final String category;
  final bool onNavy;
  const CategoryIcon(this.category, {this.onNavy = false, super.key});

  @override
  Widget build(BuildContext context) {
    final name = category.toLowerCase();
    final icon = switch (name) {
      _ when name.contains('workshop') => Icons.handyman_outlined,
      _ when name.contains('seminar') || name.contains('talk') => Icons.mic_none_outlined,
      _ when name.contains('bazaar') => Icons.storefront_outlined,
      _ when name.contains('career') => Icons.work_outline,
      _ when name.contains('club') || name.contains('social') => Icons.groups_outlined,
      _ when name.contains('compet') => Icons.emoji_events_outlined,
      _ when name.contains('exhibition') => Icons.palette_outlined,
      _ when name.contains('cultur') => Icons.theater_comedy_outlined,
      _ when name.contains('sport') => Icons.sports_soccer_outlined,
      _ when name.contains('volunteer') => Icons.volunteer_activism_outlined,
      _ => Icons.event_outlined,
    };
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: onNavy ? sky : navy,
          borderRadius: BorderRadius.circular(corner),
        ),
        child: Icon(icon, size: 28, color: onNavy ? navy : sky),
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

  /// The register button, or what to show when it would not work.
  List<Widget> registrationPart(BuildContext context, Json event, Future<void> Function() reload) {
    final mine = event['my_registration'] as Json?;
    if (mine == null) {
      if (event['registration_open'] == false) {
        return const [
          EmptyNote('Registration is closed for this event.', icon: Icons.event_busy_outlined),
        ];
      }
      return [
        ActionButton(
          event['places_left'] == 0 ? 'Join waiting list' : 'Register for event',
          onPressed: () => register(reload),
        ),
      ];
    }
    final waiting = mine['status'] == 'waitlist';
    final checkedIn = mine['checked_in_at'] != null;
    return [
      Panel(
        child: Tile(
          leading: IconTile(waiting ? Icons.hourglass_empty_outlined : Icons.check_circle_outline),
          title: Text(
            waiting
                ? 'You are on the waiting list'
                : checkedIn
                ? 'You checked in'
                : 'You are registered',
          ),
          subtitle: Text(
            waiting
                ? 'You will get a notification if a seat is free.'
                : 'Your ticket is in My tickets.',
          ),
        ),
      ),
      if (!waiting && !checkedIn && event['status'] == 'published')
        FilledButton.icon(
          onPressed: () => showTicket(context, mine),
          icon: const Icon(Icons.qr_code_outlined),
          label: const Text('Show QR ticket'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: header('Event details'),
      body: DataView<Json>(
        load: () async => await EventApi.instance.get('/events/${event['id']}'),
        builder: (event, reload) => [
          NavyPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DateBlock(event['starts_at'], color: Colors.white, textColor: navy),
                    const Spacer(),
                    CategoryIcon(event['category'], onNavy: true),
                  ],
                ),
                const SizedBox(height: 32),
                Text(event['title'], style: bigTitle.copyWith(fontSize: 30, color: Colors.white)),
                const SizedBox(height: 8),
                Text(
                  '${event['category']}  •  ${event['organization_name']}',
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                ),
              ],
            ),
          ),
          Panel.rows([
            InfoLine(
              Icons.schedule_outlined,
              timeText(event['starts_at'], event['ends_at']),
              dateText(event['starts_at']).split(',').first,
            ),
            InfoLine(Icons.place_outlined, 'Where', event['venue_name']),
            if (isOpenArea(event))
              const InfoLine(
                Icons.qr_code_outlined,
                'Register at any time until it ends, then show your QR ticket.',
                'Open area, no seat limit',
              )
            else
              Column(
                children: [
                  InfoLine(
                    Icons.event_seat_outlined,
                    'Seats left',
                    '${event['places_left']} of ${event['capacity']}',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: ProgressLine(seatsTaken(event)),
                  ),
                ],
              ),
          ]),
          ...registrationPart(context, event, reload),
          const Heading('About this event'),
          Text(event['description'], style: const TextStyle(fontSize: 16, height: 1.55)),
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
    return Tile(leading: IconTile(icon), title: Text(value), subtitle: Text(label));
  }
}

// ---------------------------------------------------------------- My tickets

class TicketsPage extends StatelessWidget {
  const TicketsPage({super.key});

  Future<void> cancel(BuildContext context, Json ticket, Future<void> Function() reload) async {
    final sure = await confirm(
      context,
      'Cancel registration?',
      'Your ticket will stop working, and someone else may get your seat.',
      'Cancel registration',
    );
    if (!sure) return;
    await attempt(
      () => EventApi.instance.post('/registrations/${ticket['id']}/cancel'),
      'Your registration was cancelled',
    );
    await reload();
  }

  /// Cancelled, closed or already finished.
  bool isOver(Json ticket) {
    final end = ticket['ends_at'] as String?;
    return ticket['status'] == 'cancelled' ||
        ticket['event_status'] != 'published' ||
        (end != null && DateTime.parse(end).isBefore(DateTime.now()));
  }

  /// Upcoming tickets with the soonest first, then older ones with the latest first.
  List<Widget> sortedTickets(
    BuildContext context,
    List<Json> tickets,
    Future<void> Function() reload,
  ) {
    int byStart(Json a, Json b) => (a['starts_at'] as String).compareTo(b['starts_at']);
    final upcoming = tickets.where((ticket) => !isOver(ticket)).toList()..sort(byStart);
    final older = tickets.where(isOver).toList()..sort((a, b) => byStart(b, a));
    return [
      if (upcoming.isEmpty)
        const EmptyNote('No upcoming events.', icon: Icons.confirmation_num_outlined),
      for (final ticket in upcoming) ticketCard(context, ticket, reload),
      if (older.isNotEmpty) const Heading('Past and cancelled'),
      for (final ticket in older) ticketCard(context, ticket, reload),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<Json>>(
      name: 'tickets',
      load: () => EventApi.instance.getList('/registrations/me'),
      builder: (tickets, reload) => [
        const Heading('My tickets'),
        if (tickets.isEmpty)
          const EmptyNote(
            'Register for an event to get your first ticket.',
            icon: Icons.confirmation_num_outlined,
          )
        else
          ...sortedTickets(context, tickets, reload),
      ],
    );
  }

  Widget ticketCard(BuildContext context, Json ticket, Future<void> Function() reload) {
    final checkedIn = ticket['checked_in_at'] != null;
    final open = ticket['event_status'] == 'published';
    final actions = [
      if (ticket['status'] == 'confirmed' && !checkedIn && open)
        FilledButton.icon(
          onPressed: () => showTicket(context, ticket),
          icon: const Icon(Icons.qr_code_outlined),
          label: const Text('Show QR ticket'),
        ),
      if (ticket['status'] != 'cancelled' && !checkedIn && open)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: danger),
          onPressed: () => cancel(context, ticket, reload),
          child: const Text('Cancel'),
        ),
      if (checkedIn && ticket['feedback_given'] == true)
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, color: success),
            SizedBox(width: 8),
            Flexible(child: Text('Feedback sent', style: rowTitle)),
          ],
        )
      else if (checkedIn)
        FilledButton.icon(
          onPressed: () async {
            await showFeedbackDialog(context, ticket);
            await reload();
          },
          icon: const Icon(Icons.star_outline),
          label: const Text('Checked in. Give feedback'),
        ),
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateBlock(
                      ticket['starts_at'],
                      color: isOver(ticket) ? line : navy,
                      textColor: isOver(ticket) ? ink : Colors.white,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ticket['event_title'], style: cardTitle),
                          const SizedBox(height: 4),
                          Text(
                            '${dateText(ticket['starts_at'])}\n${ticket['venue_name']}',
                            style: quietText,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (ticket['status'] != 'confirmed' || ticket['event_status'] != 'published') ...[
                  const SizedBox(height: 16),
                  StatusLabel(
                    ticket['event_status'] == 'completed' ? 'completed' : ticket['status'],
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 24, child: CustomPaint(painter: TearLinePainter())),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: OverflowBar(
                spacing: 8,
                overflowSpacing: 8,
                alignment: MainAxisAlignment.spaceBetween,
                children: actions,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The dashed line and the two round cuts that make a card look like a paper ticket.
class TearLinePainter extends CustomPainter {
  const TearLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final cut = Paint()..color = mist;
    canvas.drawCircle(Offset(0, middle), middle, cut);
    canvas.drawCircle(Offset(size.width, middle), middle, cut);
    final dash = Paint()
      ..color = const Color(0xFFB9C1DD)
      ..strokeWidth = 1.5;
    for (var x = 24.0; x < size.width - 24; x += 12) {
      canvas.drawLine(Offset(x, middle), Offset(x + 6, middle), dash);
    }
  }

  @override
  bool shouldRepaint(TearLinePainter oldDelegate) => false;
}

/// The QR code contains only the random ticket code, never personal data.
void showTicket(BuildContext context, Json ticket) {
  showDialog(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16), // a large code also on a small phone
      title: Text(ticket['event_title'], textAlign: TextAlign.center),
      content: SizedBox(
        width: 260,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 236,
              height: 236,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: sky, width: 3),
              ),
              child: QrImageView(
                data: ticket['ticket_code'],
                size: 206,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Show this code to the event team.',
              textAlign: TextAlign.center,
              style: rowTitle,
            ),
            const SizedBox(height: 8),
            SelectableText(
              ticket['ticket_code'],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: slate),
            ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(dialog), child: const Text('Done'))],
    ),
  );
}

Future<void> showFeedbackDialog(BuildContext context, Json ticket) {
  var rating = 0; // no stars until the person chooses
  var comment = '';
  return showDialog(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (_, refresh) => AlertDialog(
        scrollable: true,
        title: const Text('How was the event?', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(corner)),
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      tooltip: '$star stars',
                      onPressed: () => refresh(() => rating = star),
                      icon: AnimatedScale(
                        scale: star <= rating ? 1.2 : 0.95,
                        duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
                        ),
                        child: Icon(star <= rating ? Icons.star : Icons.star_border, color: orange),
                      ),
                    ),
                ],
              ),
            ),
            if (rating == 0) ...[const SizedBox(height: 8), const Text('Tap a star to rate.')],
            const SizedBox(height: 16),
            const Text('The organizers see your rating and comment without your name.'),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(labelText: 'Comment (optional)'),
              onChanged: (text) => comment = text,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close')),
          FilledButton(
            onPressed: rating == 0
                ? null
                : () async {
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
      appBar: header('Notifications'),
      body: DataView<List<Json>>(
        load: load,
        builder: (notes, _) => [
          if (notes.isEmpty)
            const EmptyNote('No notifications yet.', icon: Icons.notifications_none_outlined),
          for (final note in notes)
            Panel(
              color: note['seen'] ? Colors.white : skyTint,
              child: Tile(
                leading: note['seen']
                    ? const IconTile(Icons.notifications_none_outlined)
                    : const CircleAvatar(
                        radius: 22,
                        backgroundColor: sky,
                        foregroundColor: navy,
                        child: Icon(Icons.notifications_active_outlined),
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
      padding: pagePadding(context),
      children: [
        NavyPanel(
          child: Column(
            children: [
              Avatar(user['name'], size: 88),
              const SizedBox(height: 16),
              Text(
                user['name'],
                textAlign: TextAlign.center,
                style: bigTitle.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                capitalized(user['role']),
                style: const TextStyle(fontSize: 15, color: Colors.white),
              ),
            ],
          ),
        ),
        Panel.rows([InfoLine(Icons.mail_outline, 'E-mail', user['email'])]),
        const SizedBox(height: 8),
        if (!isOnlineVersion)
          OutlinedButton.icon(
            onPressed: () => showServerDialog(context),
            icon: const Icon(Icons.settings_ethernet_outlined),
            label: const Text('Backend address'),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => changePassword(context),
          icon: const Icon(Icons.lock_outline),
          label: const Text('Change password'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout_outlined),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}
