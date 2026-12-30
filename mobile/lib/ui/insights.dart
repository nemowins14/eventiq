// The Insights page: statistics with charts and the Power BI connection.
// The server calculates the numbers (backend/insights.py). This file only shows them.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/charts.dart';
import '../core/styles.dart';
import 'organizer.dart';
import 'student.dart';

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  /// The number of days of each period. 0 means all time.
  static const periods = {
    '2 weeks': 14,
    '1 month': 30,
    '3 months': 91,
    '6 months': 182,
    '12 months': 365,
    'All time': 0,
  };
  String period = '6 months';

  /// The first and the last day, if the user chose own dates.
  DateTimeRange? dates;

  /// Administrators always see every event, so only organizers can choose.
  final bool canChoose = EventApi.instance.user?['role'] != 'admin';
  String scope = 'all';

  Future<dynamic> load() {
    final offset = DateTime.now().timeZoneOffset.inMinutes;
    final days = periods[period]!;
    final end = dates == null
        ? DateTime.now()
        : DateTime(dates!.end.year, dates!.end.month, dates!.end.day + 1);
    final start = dates?.start ?? end.subtract(Duration(days: days));
    final time = dates == null && days == 0
        ? 'months=0'
        : 'start=${start.toUtc().toIso8601String()}&end=${end.toUtc().toIso8601String()}';
    return EventApi.instance.get(
      '/insights/report?$time&scope=$scope&timezone_offset_minutes=$offset',
    );
  }

  Future<void> chooseDates() async {
    final chosen = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now(),
      initialDateRange: dates,
      helpText: 'Choose the first and the last day',
      saveText: 'Show',
    );
    if (chosen != null && mounted) setState(() => dates = chosen);
  }

  String dayText(DateTime day) => '${day.day} ${monthName(day.month)} ${day.year}';

  String get shownPeriod => dates != null
      ? '${dayText(dates!.start)} – ${dayText(dates!.end)}'
      : period == 'All time'
      ? 'all time'
      : 'last $period'.replaceFirst('1 month', 'month');

  /// For example "the 6 months before".
  String get earlier {
    if (dates == null) return 'the $period before'.replaceFirst('1 month ', 'month ');
    final days = (dates!.duration.inHours / 24).round() + 1;
    return days == 1 ? 'the day before' : 'the $days days before';
  }

  Widget periodChip(String text, bool selected, VoidCallback onTap, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: icon == null ? null : Icon(icon, size: 18, color: selected ? Colors.white : navy),
        label: Text(text),
        selected: selected,
        showCheckmark: false,
        selectedColor: navy,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? navy : line),
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : navy),
        onSelected: (_) => onTap(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sides = pagePadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canChoose)
          Padding(
            padding: EdgeInsets.fromLTRB(sides.left, 12, sides.right, 0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('All events')),
                ButtonSegment(value: 'mine', label: Text('My organization')),
              ],
              selected: {scope},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              style: SegmentedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: navy,
                selectedBackgroundColor: navy,
                selectedForegroundColor: Colors.white,
                side: const BorderSide(color: line),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onSelectionChanged: (choice) => setState(() => scope = choice.first),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(sides.left, 12, sides.right, 0),
          child: Row(
            children: [
              periodChip(
                dates == null ? 'Choose dates' : shownPeriod,
                dates != null,
                chooseDates,
                icon: Icons.date_range_outlined,
              ),
              for (final name in periods.keys)
                periodChip(name, dates == null && period == name, () {
                  setState(() {
                    period = name;
                    dates = null;
                  });
                }),
            ],
          ),
        ),
        Expanded(
          child: DataView<dynamic>(
            key: ValueKey((scope, period, dates)),
            name: 'insights $scope ${dates ?? period}',
            load: load,
            builder: (report, reload) => [
              if (report['finished_events'] == 0)
                const EmptyNote(
                  'There are no finished events in this period. '
                  'Choose a longer period, or wait until an event has ended.',
                  icon: Icons.insights_outlined,
                )
              else ...[
                attendancePanel(report),
                ...numberCards(report['numbers']),
                ...findings(report),
              ],
              ...comingEvents(report['coming'], reload),
              if (report['finished_events'] > 0) ...charts(report, reload),
              const Heading('More analysis'),
              PressCard(
                onTap: () => openPage(context, const PowerBiPage()),
                child: const Tile(
                  leading: IconTile(Icons.bar_chart_outlined),
                  title: Text('Connect Power BI'),
                  subtitle: Text('Build your own reports with the EventIQ data'),
                  trailing: Icon(Icons.chevron_right_outlined),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------ the most important numbers

  /// Opens an event. Events of other organizations are only shown as statistics.
  VoidCallback? opener(Json event, Future<void> Function() reload) {
    if (event['mine'] == false) return null;
    return () async {
      await openPage(context, ManageEventPage(event['id']));
      await reload();
    };
  }

  /// The organization is only interesting next to the events of others.
  String? owner(Json event) => canChoose && scope == 'mine' ? null : event['organization'];

  String percentText(int? value) => value == null ? '–' : '$value%';

  Widget attendancePanel(Json report) {
    final numbers = report['numbers'];
    final int? rate = numbers['attendance'];
    final int? before = report['before']?['attendance'];
    final difference = rate == null || before == null ? null : rate - before;
    const white = TextStyle(fontSize: 15, height: 1.45, color: Colors.white);
    return NavyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Attendance  •  $shownPeriod', style: white),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              child: Text(
                percentText(rate),
                style: const TextStyle(
                  fontSize: 56,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ProgressLine((rate ?? 0) / 100),
          const SizedBox(height: 16),
          Text(
            '${numbers['attended']} visits from ${numbers['registered']} registrations '
            'at ${numbers['events']} finished ${numbers['events'] == 1 ? 'event' : 'events'}.',
            style: white,
          ),
          if (difference != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  difference > 0
                      ? Icons.trending_up
                      : difference < 0
                      ? Icons.trending_down
                      : Icons.trending_flat,
                  color: sky,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    difference == 0
                        ? 'The same as in $earlier'
                        : '${difference > 0 ? 'Up' : 'Down'} from $before% in $earlier',
                    style: white,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> numberCards(Json numbers) {
    final int events = numbers['events'];
    return [
      NumberRow(
        NumberCard(
          'Visitors per event, on average',
          events == 0 ? 0 : (numbers['attended'] / events).round(),
          Icons.groups_outlined,
        ),
        NumberCard(
          'Seats filled',
          percentText(numbers['seats_filled']),
          Icons.event_seat_outlined,
          progress: (numbers['seats_filled'] ?? 0) / 100,
        ),
      ),
      NumberRow(
        NumberCard('Average rating of 5', numbers['rating'] ?? '–', Icons.star_outline),
        NumberCard(
          'Registered in the first 3 days',
          percentText(numbers['early']),
          Icons.bolt_outlined,
          progress: (numbers['early'] ?? 0) / 100,
        ),
      ),
    ];
  }

  // ------------------------------ findings in words

  List<Widget> findings(Json report) {
    final items = List<Json>.from(report['findings']);
    return [
      const Heading('What stands out'),
      if (items.isEmpty)
        const SmallNote('Advice appears when there are at least 3 finished events in this period.'),
      if (items.isNotEmpty)
        Panel.rows([
          for (final item in items)
            Tile(
              leading: switch (item['kind']) {
                'warning' => const IconTile(Icons.warning_amber_outlined, color: danger),
                'time' => const IconTile(Icons.schedule_outlined),
                _ => const IconTile(Icons.thumb_up_outlined, color: success),
              },
              title: Text(item['title']),
              subtitle: Text(item['text']),
            ),
        ]),
    ];
  }

  // ------------------------------ coming events

  List<Widget> comingEvents(List<dynamic> events, Future<void> Function() reload) {
    if (events.isEmpty) return [];
    final estimated = events.any((event) => event['expected'] != null);
    return [
      const Heading('Coming events'),
      ChartCard(
        title: 'How full are they?',
        note: estimated
            ? 'The estimate is registrations × past attendance. It is a guide, not a promise.'
            : 'An estimate of visitors appears after 3 finished events.',
        legend: const [LegendItem(strong, 'Registered'), LegendItem(pale, 'Free seats')],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final event in events)
              BarRow(
                name: event['title'],
                text: isOpenArea(event)
                    ? '${event['registered']} registered'
                    : '${event['registered']} of ${event['capacity']}',
                detail: [
                  ?owner(event),
                  dateText(event['starts_at']),
                  if (isOpenArea(event)) 'open area, no seat limit',
                  if (event['waiting'] > 0) '${event['waiting']} waiting',
                  if (event['expected'] != null && event['registered'] > 0)
                    'expect about ${event['expected']} people (based on ${event['based_on']})',
                ].join('  •  '),
                value: isOpenArea(event) ? 0 : event['registered'] / event['capacity'],
                whole: isOpenArea(event) ? 0 : 1,
                onTap: opener(event, reload),
              ),
          ],
        ),
      ),
    ];
  }

  // ------------------------------ charts

  List<Widget> charts(Json report, Future<void> Function() reload) {
    final journey = List<Json>.from(report['journey']);
    final trend = List<Json>.from(report['trend']);
    final events = List<Json>.from(report['events']);
    final categories = List<Json>.from(report['categories']);
    final leadTimes = List<Json>.from(report['lead_times']);
    final ratings = List<Json>.from(report['ratings']);
    final int ratingCount = ratings.fold(0, (sum, item) => sum + item['value'] as int);
    final int mostSeats = [
      1,
      for (final event in events) event['registered'] as int,
    ].reduce((a, b) => a > b ? a : b);
    final int journeyTop = [
      1,
      for (final step in journey) step['value'] as int,
    ].reduce((a, b) => a > b ? a : b);

    return [
      const Heading('Charts'),
      ChartCard(
        title: 'From registration to feedback',
        note: 'Where people are lost between registering and giving their opinion.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, step) in journey.indexed)
              BarRow(
                name: step['label'],
                text: '${step['value']}',
                detail: index == 0 || journey[index - 1]['value'] == 0
                    ? null
                    : '${(100 * step['value'] / journey[index - 1]['value']).round()}% '
                          'of the step above',
                value: step['value'] / journeyTop,
                centered: true,
              ),
          ],
        ),
      ),
      // One month alone is not a trend.
      if (trend.length > 1)
        ChartCard(
          title: 'Month by month',
          note: 'Touch the chart to see one month.',
          legend: const [LegendItem(sky, 'Registered'), LegendItem(strong, 'Attended')],
          child: TrendChart([
            for (final month in trend)
              (
                label: monthName(month['month']),
                name: '${monthName(month['month'])} ${month['year']}',
                events: month['events'],
                registered: month['registered'],
                attended: month['attended'],
              ),
          ]),
        ),
      ChartCard(
        title: 'Latest events',
        note: canChoose && scope == 'all'
            ? 'Who came and who stayed away. You can open the events of your organization.'
            : 'Who came and who stayed away. Tap an event to open it.',
        legend: const [LegendItem(strong, 'Attended'), LegendItem(pale, 'Did not come')],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final event in events)
              BarRow(
                name: event['title'],
                text: '${event['attended']} of ${event['registered']}',
                detail: [
                  ?owner(event),
                  if (event['registered'] > 0)
                    '${(100 * event['attended'] / event['registered']).round()}% came',
                  if (event['rating'] != null) 'rated ${event['rating']} of 5',
                ].join('  •  '),
                value: event['attended'] / mostSeats,
                whole: event['registered'] / mostSeats,
                onTap: opener(event, reload),
              ),
          ],
        ),
      ),
      if (categories.isNotEmpty)
        ChartCard(
          title: 'Attendance by category',
          note: 'The share of registrations that became a visit.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in categories)
                BarRow(
                  name: item['name'],
                  text: '${item['attendance']}%',
                  detail: [
                    '${item['events']} ${item['events'] == 1 ? 'event' : 'events'}',
                    '${item['registered']} registered',
                    if (item['rating'] != null) 'rated ${item['rating']} of 5',
                  ].join('  •  '),
                  value: item['attendance'] / 100,
                ),
            ],
          ),
        ),
      ChartCard(
        title: 'Best time for an event',
        note: 'Attendance by day and starting time. A darker square means more people came.',
        child: TimeGrid({
          for (final cell in report['times'])
            (cell['day'], cell['part']): (cell['attendance'], cell['events']),
        }),
      ),
      ChartCard(
        title: 'When people register',
        note: 'Time between the registration and the start of the event.',
        child: ColumnChart([for (final item in leadTimes) (item['label'], item['value'])]),
      ),
      ChartCard(
        title: 'Ratings',
        note: ratingCount == 0
            ? 'No feedback in this period.'
            : '$ratingCount ${ratingCount == 1 ? 'person' : 'people'} gave feedback.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in ratings)
              BarRow(
                name: '${item['stars']} ${item['stars'] == 1 ? 'star' : 'stars'}',
                text: '${item['value']}',
                value: ratingCount == 0 ? 0 : item['value'] / ratingCount,
              ),
          ],
        ),
      ),
    ];
  }
}

// ---------------------------------------------------------------- Power BI

/// Gives the links and the read-only key that Power BI needs.
class PowerBiPage extends StatefulWidget {
  const PowerBiPage({super.key});

  @override
  State<PowerBiPage> createState() => _PowerBiPageState();
}

class _PowerBiPageState extends State<PowerBiPage> {
  Json? answer;

  Future<void> createKey() async {
    await attempt(() async {
      final result = await EventApi.instance.post('/reports/key');
      if (mounted) setState(() => answer = result);
    });
  }

  Widget copyTile(String title, String text) {
    return Tile(
      title: Text(title),
      subtitle: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: 'Copy: $title',
        icon: const Icon(Icons.copy_outlined),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: text));
          showMessage('Copied');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final server = EventApi.instance.baseUrl;
    return Scaffold(
      appBar: header('Power BI'),
      body: ListView(
        padding: pagePadding(context),
        children: [
          const SmallNote(
            'Power BI is a Microsoft program for reports. It can read the EventIQ data and '
            'refresh it. The data has no names and no e-mail addresses.',
          ),
          const Heading('1. Create a key'),
          if (answer == null)
            FilledButton.icon(
              onPressed: createKey,
              icon: const Icon(Icons.key_outlined),
              label: const Text('Create report key'),
            )
          else ...[
            Panel.rows([
              copyTile('User name', EventApi.instance.user?['email'] ?? ''),
              copyTile('Password (report key)', answer!['key']),
            ]),
            SmallNote(
              'The key works for ${answer!['days']} days and can only read these two tables. '
              'Do not share it. It stops working when you change your password.',
            ),
          ],
          const Heading('2. Add the two tables'),
          const SmallNote(
            'In Power BI Desktop choose Get data > Web and paste a link. '
            'Then choose Basic, not Anonymous, and enter the user name and the key.',
          ),
          Panel.rows([
            copyTile('Events', '$server/reports/events.csv'),
            copyTile('Registrations', '$server/reports/registrations.csv'),
          ]),
          const Heading('3. Build the report'),
          const SmallNote(
            'Connect the tables with event_id. The powerbi folder of the project has '
            'ready measures, the EventIQ colours and a short guide.',
          ),
        ],
      ),
    );
  }
}
