// Checks that the Insights page fits on small and large screens, also with large text.
// Run it from the mobile folder with: flutter test
import 'dart:convert';

import 'package:eventiq/core/api.dart';
import 'package:eventiq/core/styles.dart';
import 'package:eventiq/ui/admin.dart';
import 'package:eventiq/ui/insights.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final event = {
  'id': 1,
  'title': 'A very long event title about cybersecurity and cloud computing',
  'capacity': 120,
  'registered': 100,
  'attended': 88,
  'rating': 4.5,
  'starts_at': '2027-01-06T09:00:00Z',
  'waiting': 12,
  'expected': 88,
  'based_on': 'Competition',
};

final full = {
  'months': 6,
  'finished_events': 9,
  'numbers': {
    'events': 9, 'registered': 1234, 'attended': 987, 'attendance': 80, 'no_shows': 247, //
    'seats_filled': 71, 'rating': 4.2, 'people': 300, 'early': 45,
  },
  'before': {'attendance': 71},
  'findings': [
    for (final kind in ['warning', 'good', 'time'])
      {
        'kind': kind,
        'title': 'Competition events have the best attendance',
        'text': 'Advice. ' * 12,
      },
  ],
  'journey': [
    for (final (name, value) in [('Registered', 1234), ('Attended', 987), ('Gave feedback', 0)])
      {'label': name, 'value': value},
  ],
  'trend': [
    for (var month = 1; month <= 12; month++)
      {
        'year': 2026,
        'month': month,
        'events': month % 3 + 1,
        'registered': month * 20,
        'attended': month * 15,
      },
  ],
  'events': [event, event],
  'categories': [
    {'name': 'Competition', 'events': 3, 'registered': 300, 'attendance': 100, 'rating': 4.5},
    {'name': 'Seminar', 'events': 1, 'registered': 1, 'attendance': 0, 'rating': null},
  ],
  'times': [
    for (var day = 0; day < 7; day++)
      {'day': day, 'part': day % 4, 'events': 2, 'attendance': day * 16},
  ],
  'lead_times': [
    for (final name in ['Same day', '1-2 days', '3-7 days', 'Over a week'])
      {'label': name, 'value': 40},
  ],
  'ratings': [
    for (var stars = 5; stars > 0; stars--) {'stars': stars, 'value': stars * 10},
  ],
  'coming': [
    event,
    {...event, 'title': 'Winter Bazaar', 'capacity': 0},
  ],
};

final empty = {
  'months': 6, 'finished_events': 0, 'before': null, 'coming': [], //
};

/// One event without registrations or feedback: every average is missing.
final little = {
  ...full,
  'finished_events': 1,
  'numbers': {
    'events': 1, 'registered': 0, 'attended': 0, 'attendance': null, 'no_shows': 0, //
    'seats_filled': 0, 'rating': null, 'people': 0, 'early': null,
  },
  'before': null,
  'findings': [],
  'journey': [
    for (final name in ['Registered', 'Attended']) {'label': name, 'value': 0},
  ],
  'trend': [
    {'year': 2026, 'month': 1, 'events': 1, 'registered': 0, 'attended': 0},
  ],
  'events': [
    {...event, 'registered': 0, 'attended': 0, 'rating': null},
  ],
  'categories': [],
  'times': [],
  'lead_times': [
    {'label': 'Same day', 'value': 0},
  ],
  'ratings': [
    {'stars': 5, 'value': 0},
  ],
  'coming': [
    {...event, 'expected': null, 'based_on': null, 'waiting': 0},
  ],
};

Object answer = full;
final paths = <String>[];

void main() {
  setUp(() {
    http.runWithClient(
      () => EventApi.instance,
      () => MockClient((request) async {
        paths.add(request.url.toString());
        final data = request.url.path == '/reports/key' ? {'key': 'abc' * 60, 'days': 120} : answer;
        return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
      }),
    );
    EventApi.instance.cache.clear();
    paths.clear();
  });

  Future<void> open(WidgetTester tester, Widget page, double width, double text) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 30000); // tall, so everything is built
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: eventTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 30000), textScaler: TextScaler.linear(text)),
          child: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, data) in [('full', full), ('little', little), ('empty', empty)]) {
    for (final (width, text) in [(320.0, 1.0), (320.0, 2.0), (420.0, 1.3), (1000.0, 1.0)]) {
      testWidgets('$name data, $width wide, text x$text', (tester) async {
        answer = data;
        await open(tester, const InsightsPage(), width, text);
        expect(tester.takeException(), isNull);
        expect(find.text('Month by month'), name == 'full' ? findsOneWidget : findsNothing);
        expect(find.text('Connect Power BI'), findsOneWidget);
      });
    }
  }

  testWidgets('the period and the month can be changed', (tester) async {
    answer = full;
    await open(tester, const InsightsPage(), 420, 1);
    expect(find.text('Dec 2026: 240 registered, 180 attended'), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(find.text('300 people')) + const Offset(4, 60));
    await tester.pumpAndSettle();
    expect(find.text('Jan 2026: 20 registered, 15 attended'), findsOneWidget);
    await tester.ensureVisible(find.text('All time'));
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    expect(paths.last, contains('months=0'));
  });

  testWidgets('organizers choose between all events and their own', (tester) async {
    answer = {
      ...full,
      'events': [
        {...event, 'title': 'Ours', 'organization': 'Arab Bank', 'mine': true},
        {...event, 'title': 'Theirs', 'organization': 'ACM Club', 'mine': false},
      ],
      'coming': [],
    };
    await open(tester, const InsightsPage(), 420, 1);
    expect(paths.last, contains('scope=all'));
    expect(find.textContaining('ACM Club'), findsOneWidget);
    expect(find.text('110'), findsOneWidget); // 987 visitors at 9 events
    // Only our own event can be opened.
    expect(find.byIcon(Icons.chevron_right_outlined), findsNWidgets(2)); // the other is Power BI
    await tester.tap(find.text('My organization'));
    await tester.pumpAndSettle();
    expect(paths.last, contains('scope=mine'));
    EventApi.instance.user = {'role': 'admin'};
    await open(tester, const InsightsPage(key: ValueKey('admin')), 420, 1);
    expect(find.text('My organization'), findsNothing);
    EventApi.instance.user = null;
  });

  testWidgets('short periods send a start and an end', (tester) async {
    answer = full;
    await open(tester, const InsightsPage(), 1000, 1);
    await tester.tap(find.text('2 weeks'));
    await tester.pumpAndSettle();
    final sent = Uri.parse(paths.last).queryParameters;
    final start = DateTime.parse(sent['start']!), end = DateTime.parse(sent['end']!);
    expect(end.difference(start).inDays, 14);
    expect(find.text('Up from 71% in the 2 weeks before'), findsOneWidget);
    await tester.tap(find.text('1 month'));
    await tester.pumpAndSettle();
    expect(find.text('Up from 71% in the month before'), findsOneWidget);
    await tester.tap(find.text('Choose dates'));
    await tester.pumpAndSettle();
    expect(find.text('Choose the first and the last day'), findsOneWidget);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('team accounts page, text x$text', (tester) async {
      answer = {
        'organization': 'Careem',
        'password': 'careem9876',
        'created': [
          {'email': 'careem_main@gmail.com', 'access': 'leader'},
        ],
        'skipped': ['careem1@gmail.com'],
      };
      final clubs = [
        {'id': 1, 'name': 'Careem'},
      ];
      await open(tester, TeamAccountsPage(clubs), 320, text);
      await tester.enterText(find.byType(TextField), '9876');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create accounts'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.textContaining('Password: careem9876'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final text in [1.0, 2.0]) {
    testWidgets('Power BI page, text x$text', (tester) async {
      await open(tester, const PowerBiPage(), 320, text);
      await tester.tap(find.text('Create report key'));
      await tester.pumpAndSettle();
      expect(find.text('Password (report key)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
