// Checks that the event form shows a warning when an event ends after 17:00.
import 'dart:convert';

import 'package:eventiq/core/api.dart';
import 'package:eventiq/core/styles.dart';
import 'package:eventiq/ui/organizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('a long event shows the closing time', (tester) async {
    http.runWithClient(
      () => EventApi.instance,
      () => MockClient(
        (_) async => http.Response(
          jsonEncode([
            {'id': 1, 'name': 'Club', 'access': 'organizer', 'capacity': 30},
            {'id': 2, 'name': 'Orange Square', 'access': 'organizer', 'capacity': 0},
          ]),
          200,
        ),
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 2000);
    addTearDown(tester.view.reset);
    final start = DateTime(2030, 1, 6, 14);
    final event = {
      'id': 1,
      'title': 'Workshop',
      'description': '',
      'category': 'Workshop',
      'capacity': 20,
      'venue_id': null,
      'starts_at': start.toUtc().toIso8601String(),
      'ends_at': start.add(const Duration(minutes: 90)).toUtc().toIso8601String(),
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: eventTheme(),
        home: EventFormPage(event: event),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start time. Ends at 15:30.'), findsOneWidget);
    await tester.tap(find.text('90 minutes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('240 minutes').last);
    await tester.pumpAndSettle();
    expect(find.text('Ends at 18:00. The university closes at 17:00.'), findsOneWidget);
    expect(find.text('Number of seats'), findsOneWidget);
    await tester.tap(find.text('No venue yet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Orange Square (open area)').last);
    await tester.pumpAndSettle();
    expect(find.text('Number of seats'), findsNothing); // an open area has no seats
    expect(tester.takeException(), isNull);
  });
}
