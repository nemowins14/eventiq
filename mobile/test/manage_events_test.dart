// Checks the list of events that an organizer or administrator manages.
import 'dart:convert';

import 'package:eventiq/core/api.dart';
import 'package:eventiq/core/styles.dart';
import 'package:eventiq/ui/organizer.dart';
import 'package:eventiq/ui/student.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Json event(int id, String title, String club, String category, int day) => {
  'id': id,
  'title': title,
  'category': category,
  'status': 'published',
  'capacity': 50,
  'registered': 0,
  'places_left': 50,
  'starts_at': DateTime(2030, 1, day, 12).toUtc().toIso8601String(),
  'ends_at': DateTime(2030, 1, day, 14).toUtc().toIso8601String(),
  'venue_name': 'PC Lab',
  'organization_name': club,
};

/// The server sends the oldest event first.
final events = [
  event(1, 'Oldest talk', 'Technology Club', 'Seminar', 6),
  event(2, 'Middle bazaar', 'Arts Club', 'Bazaar', 7),
  event(3, 'Newest workshop', 'Technology Club', 'Workshop', 8),
];

void main() {
  setUp(() {
    http.runWithClient(
      () => EventApi.instance,
      () => MockClient((_) async => http.Response(jsonEncode(events), 200)),
    );
    EventApi.instance.cache.clear();
  });

  Future<void> open(WidgetTester tester, {double text = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 4000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: eventTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(320, 4000), textScaler: TextScaler.linear(text)),
          child: const Scaffold(body: OrganizerPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<Object?> shown(WidgetTester tester) => [
    for (final card in tester.widgetList<EventCard>(find.byType(EventCard))) card.event['id'],
  ];

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final text in [1.0, 2.0]) {
    testWidgets('the newest event is first, text x$text', (tester) async {
      await open(tester, text: text);
      expect(shown(tester), [3, 2, 1]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search finds titles and organizations', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'bazaar');
    await tester.pumpAndSettle();
    expect(shown(tester), [2]);
    await tester.enterText(find.byType(TextField), 'TECHNOLOGY');
    await tester.pumpAndSettle();
    expect(shown(tester), [3, 1]);
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pumpAndSettle();
    expect(find.text('No events found.'), findsOneWidget);
  });

  testWidgets('organization and category work together and can be cleared', (tester) async {
    await open(tester);
    await tap(tester, find.text('Organization'));
    await tap(tester, find.widgetWithText(MenuItemButton, 'Technology Club'));
    expect(shown(tester), [3, 1]);
    await tap(tester, find.text('Category'));
    await tap(tester, find.widgetWithText(MenuItemButton, 'Seminar'));
    expect(shown(tester), [1]);
    await tap(tester, find.text('Clear'));
    expect(shown(tester), [3, 2, 1]);
    expect(find.text('Clear'), findsNothing);
  });

  testWidgets('a day can be chosen', (tester) async {
    await open(tester);
    await tap(tester, find.text('Day'));
    await tap(tester, find.descendant(of: find.byType(Dialog), matching: find.text('7')));
    await tap(tester, find.text('OK'));
    expect(shown(tester), [2]);
    expect(find.text('7 Jan 2030'), findsOneWidget);
  });
}
