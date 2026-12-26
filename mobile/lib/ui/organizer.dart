// Screens for organizers and ticket checkers: events, event form, event management
// and scanner.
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
                  icon: const Icon(Icons.add_outlined),
                  label: const Text('New event'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => openPage(context, const MyTeamsPage()),
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('My team'),
                ),
              ),
            ],
          ),
        if (canOrganize) const SizedBox(height: 8),
        Heading(canOrganize ? 'Manage events' : 'Check tickets'),
        if (events.isEmpty) const EmptyNote('No events yet.', icon: Icons.event_note_outlined),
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

/// The seats of a venue, in words.
String venueSize(Json venue) => venue['capacity'] == 0 ? 'open area' : '${venue['capacity']} seats';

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
  Set<int> openAreas = {}; // venues without seats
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
    openAreas = {
      for (final venue in choices[1])
        if (venue['capacity'] == 0) venue['id'],
    };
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

  /// Shows when the event ends. The server refuses an event that ends after 17:00.
  Widget endText() {
    final end = start.add(Duration(minutes: minutes));
    final late = end.isAfter(DateTime(start.year, start.month, start.day, 17));
    final time = TimeOfDay.fromDateTime(end);
    final clock = '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
    return Text(
      late ? 'Ends at $clock. The university closes at 17:00.' : 'Start time. Ends at $clock.',
      style: late ? const TextStyle(color: danger, fontWeight: FontWeight.w600) : null,
    );
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final data = {
      'title': title.text,
      'description': description.text,
      'category': category.text,
      'capacity': openAreas.contains(venueId) ? 0 : int.parse(capacity.text),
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
      appBar: header(isNew ? 'New event' : 'Edit event'),
      body: Form(
        key: form,
        child: DataView<List<List<Json>>>(
          load: loadChoices,
          builder: (choices, _) {
            final [organizations, venues] = choices;
            if (isNew && organizations.isEmpty) {
              return const [EmptyNote('Ask an administrator to create an organization first.')];
            }
            final inputs = [
              field(title, 'Title', (text) => text.length < 4 ? 'Use at least 4 characters' : null),
              field(description, 'Description', (_) => null, lines: 3),
              field(category, 'Category', (text) => text.length < 2 ? 'Enter a category' : null),
              if (isNew)
                choice('Organization', organizationId, {
                  for (final row in organizations) row['id'] as int: row['name'],
                }, (value) => organizationId = value),
              choice('Venue', venueId, {
                null: 'No venue yet',
                for (final row in venues) row['id'] as int: '${row['name']} (${venueSize(row)})',
              }, (value) => setState(() => venueId = value)),
              if (openAreas.contains(venueId))
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: SmallNote(
                    'This is an open area, so there is no seat limit. Everyone who registers gets '
                    'a QR ticket, also while the event is running.',
                  ),
                )
              else
                field(
                  capacity,
                  'Number of seats',
                  (text) => (int.tryParse(text) ?? 0) < 1 ? 'Enter a number above 0' : null,
                ),
              choice('Duration', minutes, {
                for (final value in {30, 60, 90, 120, 180, 240, 300, 360, minutes})
                  value: '$value minutes',
              }, (value) => setState(() => minutes = value!)),
            ];
            return [
              Panel(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                  child: Column(children: inputs),
                ),
              ),
              PressCard(
                onTap: chooseTime,
                child: Tile(
                  leading: const IconTile(Icons.calendar_month_outlined),
                  title: Text(dateText(start.toIso8601String())),
                  subtitle: endText(),
                  trailing: const Icon(Icons.edit_outlined),
                ),
              ),
              const SizedBox(height: 8),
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
      padding: const EdgeInsets.only(bottom: 16),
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
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<int?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final option in options.entries)
            DropdownMenuItem(
              value: option.key,
              child: Text(option.value, overflow: TextOverflow.ellipsis),
            ),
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
      appBar: header('Event management'),
      body: DataView<List<dynamic>>(
        name: path,
        load: load,
        builder: (data, reload) {
          final [event, numbers, attendees, tasks, expenses, feedback] = data;
          final canEdit = event['access'] != 'scanner';
          final active = event['status'] == 'pending' || event['status'] == 'published';
          return [
            NavyPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CategoryIcon(event['category'], onNavy: true),
                  const SizedBox(height: 20),
                  Text(event['title'], style: bigTitle.copyWith(color: Colors.white)),
                  const SizedBox(height: 8),
                  Text(
                    '${dateText(event['starts_at'])}  •  ${event['venue_name']}',
                    style: quietText.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  // Fills the width, so the circuit lines reach the edge.
                  SizedBox(
                    width: double.infinity,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: StatusLabel(event['status']),
                    ),
                  ),
                ],
              ),
            ),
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
      NumberRow(
        NumberCard('Registered', numbers['confirmed'], Icons.how_to_reg_outlined),
        NumberCard('Checked in', numbers['checked_in'], Icons.verified_outlined),
      ),
      NumberRow(
        NumberCard('Waiting', numbers['waitlist'], Icons.hourglass_empty_outlined),
        NumberCard(
          'Attendance',
          '${numbers['attendance_rate']}%',
          Icons.percent_outlined,
          progress: numbers['attendance_rate'] / 100,
        ),
      ),
      SmallNote('Average rating: ${numbers['average_rating'] ?? 'no feedback yet'}'),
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
                icon: const Icon(Icons.qr_code_scanner_outlined),
                label: const Text('Scan QR'),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final values = await askTexts(context, 'Enter token', ['Ticket code']);
                if (values == null || values[0].isEmpty) return;
                await checkIn(values[0]);
                await reload();
              },
              icon: const Icon(Icons.keyboard_outlined),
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
            icon: Icons.flag_outlined,
            color: navy,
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
      if (feedback.isEmpty) const EmptyNote('No feedback yet.', icon: Icons.star_outline),
      for (final item in feedback)
        Panel(
          child: Tile(
            title: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: FittedBox(fit: BoxFit.scaleDown, child: Stars(item['rating'])),
            ),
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
      if (tasks.isEmpty) const EmptyNote('No tasks yet.', icon: Icons.checklist_outlined),
      if (tasks.isNotEmpty)
        Panel.rows([
          for (final task in tasks)
            CheckboxListTile(
              title: Text(
                task['title'],
                style: task['done']
                    ? rowTitle.copyWith(color: slate, decoration: TextDecoration.lineThrough)
                    : rowTitle,
              ),
              subtitle: Text(task['assignee'], style: quietText),
              value: task['done'],
              onChanged: (done) async {
                await attempt(
                  () => EventApi.instance.patch('/tasks/${task['id']}', {'done': done}),
                );
                await reload();
              },
            ),
        ]),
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
      Panel.rows([
        for (final item in expenses['items'])
          Tile(
            leading: const IconTile(Icons.receipt_long_outlined),
            title: Text(item['title']),
            trailing: Text('${item['amount']} JOD'),
          ),
        ColoredBox(
          color: skyTint,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Total: ${expenses['total']} JOD',
              style: rowTitle.copyWith(color: navy, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ]),
    ];
  }

  List<Widget> attendeeList(List<Json> attendees) {
    return [
      const Heading('Attendees'),
      if (attendees.isEmpty)
        const EmptyNote('Nobody has registered yet.', icon: Icons.groups_outlined),
      if (attendees.isNotEmpty)
        Panel.rows([
          for (final person in attendees)
            Tile(
              leading: Avatar(person['student_name']),
              title: Text(person['student_name']),
              subtitle: Text(person['checked_in_at'] == null ? 'Not checked in' : 'Checked in'),
              trailing: StatusLabel(person['status']),
            ),
        ]),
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
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: dangerButton,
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
      appBar: header('Scan QR'),
      body: MobileScanner(
        onDetect: onDetect,
        overlayBuilder: (_, _) => const IgnorePointer(
          child: Center(
            child: CustomPaint(painter: ScanFramePainter(), size: Size.square(240)),
          ),
        ),
        errorBuilder: (_, _) => const ColoredBox(
          color: mist,
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Column(
                children: [
                  IconTile(Icons.no_photography_outlined, color: danger, size: 88),
                  SizedBox(height: 24),
                  Text(
                    'The camera could not be opened. Allow camera access in the settings, '
                    'or go back and use Enter token.',
                    textAlign: TextAlign.center,
                    style: rowTitle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Four sky blue corners over the camera picture. The whole picture is still scanned.
class ScanFramePainter extends CustomPainter {
  const ScanFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Paint()
      ..color = sky
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    for (var turn = 0; turn < 4; turn++) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 48)
          ..lineTo(0, 24)
          ..quadraticBezierTo(0, 0, 24, 0)
          ..lineTo(48, 0),
        corner,
      );
      canvas.translate(size.width, 0);
      canvas.rotate(1.5707963267948966); // a quarter turn
    }
  }

  @override
  bool shouldRepaint(ScanFramePainter oldDelegate) => false;
}
