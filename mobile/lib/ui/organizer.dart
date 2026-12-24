// Screens for organizers and ticket checkers: events, event form, event management,
// scanner and insights.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/api.dart';
import '../core/styles.dart';
import 'student.dart';
import 'team.dart';

// ---------------------------------------------------------------- Organize

class OrganizerPage extends StatelessWidget {
  const OrganizerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final canOrganize = EventApi.instance.user?['can_organize'] ?? true;
    return DataView<List<Json>>(
      name: 'my events',
      load: () => EventApi.instance.getList('/events/mine'),
      builder: (events, reload) => [
        if (canOrganize)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await openPage(context, const EventFormPage());
                    reload();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('New event'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => openPage(context, const MyTeamsPage()),
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('My team'),
                ),
              ),
            ],
          ),
        Heading(canOrganize ? 'Manage events' : 'Check tickets'),
        if (events.isEmpty) const EmptyNote('No events yet.'),
        for (final event in events)
          EventCard(
            event,
            onTap: () async {
              await openPage(context, ManageEventPage(event['id']));
              reload();
            },
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Create or edit an event

class EventFormPage extends StatefulWidget {
  final Json? event; // null means a new event
  const EventFormPage({this.event, super.key});

  @override
  State<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends State<EventFormPage> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.event?['title']);
  late final description = TextEditingController(text: widget.event?['description']);
  late final category = TextEditingController(text: widget.event?['category'] ?? 'Workshop');
  late final capacity = TextEditingController(text: '${widget.event?['capacity'] ?? 30}');
  int? organizationId;
  int? venueId;
  late DateTime start;
  int minutes = 90;

  bool get isNew => widget.event == null;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    if (event == null) {
      final nextWeek = DateTime.now().add(const Duration(days: 7));
      start = DateTime(nextWeek.year, nextWeek.month, nextWeek.day, 12);
    } else {
      start = DateTime.parse(event['starts_at']).toLocal();
      minutes = DateTime.parse(event['ends_at']).toLocal().difference(start).inMinutes;
      venueId = event['venue_id'];
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    category.dispose();
    capacity.dispose();
    super.dispose();
  }

  Future<List<List<Json>>> loadChoices() async {
    final choices = await Future.wait([
      EventApi.instance.getList('/organizations'),
      EventApi.instance.getList('/venues'),
    ]);
    choices[0].removeWhere((club) => club['access'] == 'scanner'); // only checks tickets
    if (choices[0].isNotEmpty) organizationId ??= choices[0].first['id'];
    return choices;
  }

  Future<void> chooseTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime.now().isBefore(start) ? DateTime.now() : start,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
    if (time == null) return;
    setState(() => start = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final data = {
      'title': title.text,
      'description': description.text,
      'category': category.text,
      'capacity': int.parse(capacity.text),
      'venue_id': venueId,
      // Times are chosen in local time and sent in UTC.
      'starts_at': start.toUtc().toIso8601String(),
      'ends_at': start.add(Duration(minutes: minutes)).toUtc().toIso8601String(),
      if (isNew) 'organization_id': organizationId,
    };
    final success = await attempt(
      () => isNew
          ? EventApi.instance.post('/events', data)
          : EventApi.instance.patch('/events/${widget.event!['id']}', data),
      isNew ? 'Event submitted. An administrator must approve it.' : 'Event updated',
    );
    if (success && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'New event' : 'Edit event')),
      body: Form(
        key: form,
        child: DataView<List<List<Json>>>(
          load: loadChoices,
          builder: (choices, _) {
            final [organizations, venues] = choices;
            if (isNew && organizations.isEmpty) {
              return const [EmptyNote('Ask an administrator to create an organization first.')];
            }
            return [
              field(title, 'Title', (text) => text.length < 4 ? 'Use at least 4 characters' : null),
              field(description, 'Description', (_) => null, lines: 3),
              field(category, 'Category', (text) => text.length < 2 ? 'Enter a category' : null),
              field(
                capacity,
                'Number of seats',
                (text) => (int.tryParse(text) ?? 0) < 1 ? 'Enter a number above 0' : null,
              ),
              if (isNew)
                choice('Organization', organizationId, {
                  for (final row in organizations) row['id'] as int: row['name'],
                }, (value) => organizationId = value),
              choice('Venue', venueId, {
                null: 'No venue yet',
                for (final row in venues)
                  row['id'] as int: '${row['name']} (${row['capacity']} seats)',
              }, (value) => venueId = value),
              choice('Duration', minutes, {
                for (final value in {30, 60, 90, 120, 180, 240, minutes}) value: '$value minutes',
              }, (value) => minutes = value!),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_month, color: ocean),
                  title: Text(dateText(start.toIso8601String())),
                  subtitle: const Text('Start date and time'),
                  trailing: const Icon(Icons.edit),
                  onTap: chooseTime,
                ),
              ),
              const SizedBox(height: 16),
              ActionButton(isNew ? 'Submit event for approval' : 'Save changes', onPressed: submit),
            ];
          },
        ),
      ),
    );
  }

  Widget field(
    TextEditingController controller,
    String label,
    String? Function(String text) check, {
    int lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
        validator: (text) => check(text!.trim()),
      ),
    );
  }

  Widget choice(
    String label,
    int? value,
    Map<int?, String> options,
    void Function(int? value) onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<int?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final option in options.entries)
            DropdownMenuItem(value: option.key, child: Text(option.value)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

// ---------------------------------------------------------------- Manage one event

class ManageEventPage extends StatelessWidget {
  final int eventId;
  const ManageEventPage(this.eventId, {super.key});

  String get path => '/events/$eventId';

  /// Load everything the page needs at the same time.
  /// Ticket checkers get only the first three.
  Future<List<dynamic>> load() async {
    final api = EventApi.instance;
    final basic = Future.wait<dynamic>([
      api.get(path),
      api.get('$path/insights'),
      api.getList('$path/attendees'),
    ]);
    final [event, numbers, attendees] = await basic;
    if (event['access'] == 'scanner') return [event, numbers, attendees, null, null, null];
    final more = await Future.wait<dynamic>([
      api.getList('$path/tasks'),
      api.get('$path/expenses'),
      api.getList('$path/feedback'),
    ]);
    return [event, numbers, attendees, ...more];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Event management')),
      body: DataView<List<dynamic>>(
        name: path,
        load: load,
        builder: (data, reload) {
          final [event, numbers, attendees, tasks, expenses, feedback] = data;
          final canEdit = event['access'] != 'scanner';
          final active = event['status'] == 'pending' || event['status'] == 'published';
          return [
            Text(
              event['title'],
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: ink),
            ),
            const SizedBox(height: 4),
            Text('${dateText(event['starts_at'])}  •  ${event['venue_name']}'),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: StatusLabel(event['status'])),
            const SizedBox(height: 8),
            ...dashboard(numbers),
            if (event['status'] == 'published') ...checkInButtons(context, reload),
            if (canEdit) ...[
              if (event['status'] == 'published') endButton(context, reload),
              ...feedbackList(feedback),
              ...taskList(context, tasks, reload),
              ...expenseList(context, expenses, reload),
            ],
            ...attendeeList(attendees),
            if (canEdit && active) ...eventActions(context, event, reload),
          ];
        },
      ),
    );
  }

  List<Widget> dashboard(Json numbers) {
    return [
      Row(
        children: [
          NumberCard('Registered', numbers['confirmed']),
          NumberCard('Checked in', numbers['checked_in']),
        ],
      ),
      Row(
        children: [
          NumberCard('Waiting', numbers['waitlist']),
          NumberCard('Attendance', '${numbers['attendance_rate']}%'),
        ],
      ),
      EmptyNote('Average rating: ${numbers['average_rating'] ?? 'no feedback yet'}'),
    ];
  }

  // ------------------------------ check-in

  Future<void> checkIn(String code) async {
    await attempt(() async {
      final result = await EventApi.instance.post('/checkin', {
        'event_id': eventId,
        'ticket_code': code,
      });
      showMessage('${result['student_name']} is checked in');
    });
  }

  List<Widget> checkInButtons(BuildContext context, Future<void> Function() reload) {
    return [
      const Heading('Check-in'),
      Row(
        children: [
          if (canScan) ...[
            Expanded(
              child: FilledButton.icon(
                onPressed: () async {
                  await openPage(context, ScanTicketPage(onCode: checkIn));
                  await reload();
                },
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan QR'),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final values = await askTexts(context, 'Enter token', ['Ticket code']);
                if (values == null || values[0].isEmpty) return;
                await checkIn(values[0]);
                await reload();
              },
              icon: const Icon(Icons.keyboard),
              label: const Text('Enter token'),
            ),
          ),
        ],
      ),
    ];
  }

  // ------------------------------ end the event and feedback

  Widget endButton(BuildContext context, Future<void> Function() reload) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OutlinedButton.icon(
        onPressed: () async {
          final sure = await confirm(
            context,
            'End this event?',
            'Registration and check-in will close, and attendees will be asked for feedback. '
                'This cannot be undone.',
            'End event',
          );
          if (!sure) return;
          await attempt(() => EventApi.instance.post('$path/end'), 'The event has ended');
          await reload();
        },
        icon: const Icon(Icons.flag_outlined),
        label: const Text('End event'),
      ),
    );
  }

  List<Widget> feedbackList(List<Json> feedback) {
    return [
      const Heading('Feedback'),
      if (feedback.isEmpty) const EmptyNote('No feedback yet.'),
      for (final item in feedback)
        Card(
          child: ListTile(
            title: Align(alignment: Alignment.centerLeft, child: Stars(item['rating'])),
            subtitle: Text(item['comment'] == '' ? 'No comment' : item['comment']),
            trailing: Text(dateText(item['created_at']).split(',').first),
          ),
        ),
    ];
  }

  // ------------------------------ tasks, expenses and attendees

  List<Widget> taskList(BuildContext context, List<Json> tasks, Future<void> Function() reload) {
    Future<void> add() async {
      final values = await askTexts(context, 'New task', ['Task', 'Assigned to']);
      if (values == null) return;
      await attempt(
        () => EventApi.instance.post('$path/tasks', {'title': values[0], 'assignee': values[1]}),
      );
      await reload();
    }

    return [
      Heading('Tasks', onAdd: add),
      if (tasks.isEmpty) const EmptyNote('No tasks yet.'),
      for (final task in tasks)
        CheckboxListTile(
          title: Text(task['title']),
          subtitle: Text(task['assignee']),
          value: task['done'],
          onChanged: (done) async {
            await attempt(() => EventApi.instance.patch('/tasks/${task['id']}', {'done': done}));
            await reload();
          },
        ),
    ];
  }

  List<Widget> expenseList(BuildContext context, Json expenses, Future<void> Function() reload) {
    Future<void> add() async {
      final values = await askTexts(context, 'New expense', ['Description', 'Amount in JOD']);
      if (values == null) return;
      final amount = double.tryParse(values[1]);
      if (amount == null) return showMessage('Enter the amount as a number', error: true);
      await attempt(
        () => EventApi.instance.post('$path/expenses', {'title': values[0], 'amount': amount}),
      );
      await reload();
    }

    return [
      Heading('Expenses', onAdd: add),
      for (final item in expenses['items'])
        ListTile(title: Text(item['title']), trailing: Text('${item['amount']} JOD')),
      EmptyNote('Total: ${expenses['total']} JOD'),
    ];
  }

  List<Widget> attendeeList(List<Json> attendees) {
    return [
      const Heading('Attendees'),
      if (attendees.isEmpty) const EmptyNote('Nobody has registered yet.'),
      for (final person in attendees)
        ListTile(
          title: Text(person['student_name']),
          subtitle: Text(person['checked_in_at'] == null ? 'Not checked in' : 'Checked in'),
          trailing: StatusLabel(person['status']),
        ),
    ];
  }

  // ------------------------------ edit and cancel

  List<Widget> eventActions(BuildContext context, Json event, Future<void> Function() reload) {
    return [
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: () async {
          await openPage(context, EventFormPage(event: event));
          await reload();
        },
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Edit event'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          final sure = await confirm(
            context,
            'Cancel this event?',
            'All registrations will be cancelled. This cannot be undone.',
            'Cancel event',
          );
          if (!sure) return;
          await attempt(() => EventApi.instance.post('$path/cancel'), 'Event cancelled');
          await reload();
        },
        icon: const Icon(Icons.cancel_outlined),
        label: const Text('Cancel event'),
      ),
    ];
  }
}

// ---------------------------------------------------------------- Scan a ticket

/// The scanner package does not support the Windows app. There, use Enter token.
final canScan = kIsWeb || defaultTargetPlatform != TargetPlatform.windows;

class ScanTicketPage extends StatefulWidget {
  final Future<void> Function(String code) onCode;
  const ScanTicketPage({required this.onCode, super.key});

  @override
  State<ScanTicketPage> createState() => _ScanTicketPageState();
}

class _ScanTicketPageState extends State<ScanTicketPage> {
  bool processing = false;

  /// The camera reads the same code many times. Only the first reading is used.
  Future<void> onDetect(BarcodeCapture capture) async {
    if (processing || capture.barcodes.isEmpty) return;
    final code = capture.barcodes.first.rawValue;
    if (code == null || code.isEmpty) return;
    setState(() => processing = true);
    await widget.onCode(code); // the server decides if the ticket is valid
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR')),
      body: MobileScanner(
        onDetect: onDetect,
        errorBuilder: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'The camera could not be opened. Allow camera access in the settings, '
              'or go back and use Enter token.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Insights

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  List<Json>? slots;

  /// Free slots for an event with 30 people and 90 minutes, near 12:00.
  Future<void> findSlots() async {
    await attempt(() async {
      final result = await EventApi.instance.post('/scheduling/recommendations', {
        'capacity': 30,
        'duration_minutes': 90,
        'preferred_hour': 12,
        'timezone_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      });
      if (mounted) setState(() => slots = List<Json>.from(result['recommendations']));
    });
  }

  @override
  Widget build(BuildContext context) {
    return DataView<List<dynamic>>(
      name: 'insights',
      load: () => Future.wait<dynamic>([
        EventApi.instance.get('/insights/overview'),
        EventApi.instance.get('/insights/attendance-forecast'),
      ]),
      builder: (data, _) {
        final [totals, forecast] = data;
        return [
          const Heading('Overview'),
          Row(
            children: [
              NumberCard('Events', totals['events_total']),
              NumberCard('Published', totals['published']),
            ],
          ),
          Row(
            children: [
              NumberCard('Pending', totals['pending']),
              NumberCard('Registrations', totals['registrations']),
            ],
          ),
          const Heading('Attendance estimate'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                forecast['available']
                    ? '${(forecast['baseline_attendance_probability'] * 100).toStringAsFixed(1)}% '
                          'of registered people attended the last ${forecast['past_events']} events. '
                          'This is a simple average, not a trained or validated model.'
                    : 'Not enough data. ${forecast['reason']}',
              ),
            ),
          ),
          const Heading('Free venue slots'),
          const Text('For an event with 30 people and 90 minutes, during the next 7 days.'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: findSlots,
            icon: const Icon(Icons.search),
            label: const Text('Find available slots'),
          ),
          if (slots != null && slots!.isEmpty) const EmptyNote('No free slots were found.'),
          for (final slot in slots ?? <Json>[])
            ListTile(
              leading: const Icon(Icons.event_available, color: ocean),
              title: Text(slot['venue_name']),
              subtitle: Text(dateText(slot['starts_at'])),
            ),
        ];
      },
    );
  }
}
