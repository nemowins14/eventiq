// Checks the event form: closing time, closed days, categories and occupied venues.
import 'dart:convert';

import 'package:eventiq/core/api.dart';
import 'package:eventiq/core/styles.dart';
import 'package:eventiq/ui/organizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The auditorium is occupied in the afternoon of the test day, from 14:00 to 15:00.
Object answer(http.Request request) {
  if (request.url.path == '/categories') return ['Workshop', 'Bazaar', 'Miscellaneous'];
  if (request.url.path == '/organizations') {
    return [
      {'id': 1, 'name': 'Club', 'access': 'organizer'},
    ];
  }
  if (request.url.path != '/venues/availability') return {'id': 1};
  final busy = DateTime(2030, 1, 6, 14), end = DateTime(2030, 1, 6, 15);
  final from = DateTime.parse(request.url.queryParameters['starts_at']!);
  final to = DateTime.parse(request.url.queryParameters['ends_at']!);
  Map<String, String> range(DateTime a, DateTime b) => {
    'starts_at': a.toUtc().toIso8601String(),
    'ends_at': b.toUtc().toIso8601String(),
  };
  final free = !(from.isBefore(end) && to.isAfter(busy));
  return [
    {
      'id': 1,
      'name': 'Friendship Auditorium',
      'capacity': 200,
      'free': free,
      'occupied': [if (!free) range(busy, end)],
      'free_times': [range(DateTime(2030, 1, 6, 8), busy)],
    },
    {
      'id': 4,
      'name': 'Orange Square',
      'capacity': 0,
      'free': true,
      'occupied': [],
      'free_times': [],
    },
  ];
}

final sent = <Map<String, dynamic>>[];

void main() {
  setUp(() {
    sent.clear();
    http.runWithClient(
      () => EventApi.instance,
      () => MockClient((request) async {
        if (request.method != 'GET') sent.add(jsonDecode(request.body));
        return http.Response(jsonEncode(answer(request)), 200);
      }),
    );
  });

  Future<void> open(WidgetTester tester, DateTime start, {int? venue, double text = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 4000);
    addTearDown(tester.view.reset);
    final event = {
      'id': 1,
      'title': 'My event',
      'description': '',
      'category': 'Workshop',
      'venue_id': venue,
      'starts_at': start.toUtc().toIso8601String(),
      'ends_at': start.add(const Duration(minutes: 90)).toUtc().toIso8601String(),
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: eventTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(320, 4000), textScaler: TextScaler.linear(text)),
          child: EventFormPage(event: event),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String from, String to) async {
    await tester.tap(find.text(from));
    await tester.pumpAndSettle();
    await tester.tap(find.text(to).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a long event shows the closing time', (tester) async {
    await open(tester, DateTime(2030, 1, 6, 14));
    expect(find.text('Start time. Ends at 15:30.'), findsOneWidget);
    await choose(tester, '90 minutes', '240 minutes');
    expect(find.text('Ends at 18:00. The university closes at 17:00.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Friday is shown as closed', (tester) async {
    await open(tester, DateTime(2030, 1, 4, 12));
    expect(find.text('The university is closed on Friday and Saturday.'), findsOneWidget);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('an occupied venue cannot be chosen, text x$text', (tester) async {
      await open(tester, DateTime(2030, 1, 6, 14), text: text);
      expect(find.text('Occupied 14:00 – 15:00'), findsOneWidget);
      expect(find.text('Free on this day: 08:00 – 14:00'), findsOneWidget);
      await tester.tap(find.text('Friendship Auditorium'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10)); // the message disappears
    });
  }

  testWidgets('a longer event can lose its venue, and the category comes from a menu', (
    tester,
  ) async {
    await open(tester, DateTime(2030, 1, 6, 12), venue: 1); // 12:00 to 13:30
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    await choose(tester, '90 minutes', '180 minutes');
    expect(find.byIcon(Icons.radio_button_checked), findsNothing); // now it overlaps
    await tester.tap(find.text('Orange Square'));
    await tester.pumpAndSettle();
    await choose(tester, 'Workshop', 'Bazaar');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect((sent.single['venue_id'], sent.single['category']), (4, 'Bazaar'));
    expect(sent.single.containsKey('capacity'), isFalse); // the server uses the seats of the hall
    expect(find.text('Number of seats'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });
}
