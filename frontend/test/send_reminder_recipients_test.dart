// Send Reminder from a Station Head: the officers and staff of the station
// are offered in Send to, the chosen ones are sent as recipient_uids, and
// nothing is sent until at least one is chosen. Broadcast Alert is unchanged.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/widgets/send_broadcast_alert_dialog.dart';
import 'package:provider/provider.dart';

class _Head extends AuthProvider {
  @override
  String get designation => 'PI';
  @override
  String get roleId => 'station_head';
  @override
  String get stationName => 'Kamptee Police Station';
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<List<http.Request>> pump(WidgetTester tester,
      {List<Map<String, dynamic>>? officers,
      Size size = const Size(1366, 1000)}) async {
    final requests = <http.Request>[];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/broadcasts/recipients/')) {
        return http.Response(
            jsonEncode(officers ??
                [
                  {
                    'uid': 'u1',
                    'name': 'Ramesh Patil',
                    'designation': 'ASI',
                    'badge_number': '4521'
                  },
                  {
                    'uid': 'u2',
                    'name': 'Sunita Kale',
                    'designation': 'HC',
                    'badge_number': '3310'
                  },
                  {
                    'uid': 'u3',
                    'name': 'Suresh Pawar',
                    'designation': 'PC',
                    'badge_number': '6120'
                  },
                ]),
            200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{"status": "success", "scope": "Station"}', 201,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head(),
      child: const MaterialApp(
          home: Scaffold(body: Center(child: SendBroadcastAlertDialog()))),
    ));
    await tester.pumpAndSettle();
    return requests;
  }

  Map<String, dynamic> sent(List<http.Request> requests) =>
      jsonDecode(requests.lastWhere((r) => r.url.path.endsWith('/send/')).body);

  testWidgets('Send Reminder lists the station officers grouped by rank',
      (tester) async {
    await pump(tester);
    expect(find.text('Send to'), findsNothing, reason: 'not for an alert');
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Send to'), findsOneWidget);
    for (final n in ['Ramesh Patil', 'Sunita Kale', 'Suresh Pawar']) {
      expect(find.text(n), findsOneWidget);
    }
    expect(find.text('3 active'), findsOneWidget);
  });

  testWidgets('sends only to the chosen officers', (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-u2')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 selected'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Charge sheet due');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send Reminder'));
    await tester.pumpAndSettle();
    expect(sent(requests), {
      'type': 'Reminder',
      'message': 'Charge sheet due',
      'recipient_uids': ['u2'],
    });
  });

  testWidgets('All officers and staff picks everyone', (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-all')));
    await tester.pumpAndSettle();
    expect(find.text('All officers and staff (3)'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Parade at 8');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send Reminder'));
    await tester.pumpAndSettle();
    expect(sent(requests)['recipient_uids'], ['u1', 'u2', 'u3']);
  });

  testWidgets('search narrows the list', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '6120');
    await tester.pumpAndSettle();
    expect(find.text('Suresh Pawar'), findsOneWidget);
    expect(find.text('Ramesh Patil'), findsNothing);
  });

  testWidgets('needs at least one officer before sending', (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Hello');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send Reminder'));
    await tester.pumpAndSettle();
    expect(find.text('Choose at least one officer.'), findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/send/')), isEmpty);
  });

  testWidgets('Broadcast Alert still goes to everyone', (tester) async {
    final requests = await pump(tester);
    await tester.enterText(find.byType(TextFormField), 'Alert text');
    await tester.tap(find.text('Dispatch Broadcast'));
    await tester.pumpAndSettle();
    expect(sent(requests), {'type': 'Alert', 'message': 'Alert text'});
  });

  testWidgets('the dialog stays still; only the officer list scrolls',
      (tester) async {
    final many = [
      for (var i = 0; i < 12; i++)
        {
          'uid': 'n$i',
          'name': 'Officer $i',
          'designation': i.isEven ? 'PC' : 'HC',
          'badge_number': '${6100 + i}'
        }
    ];
    await pump(tester, officers: many, size: const Size(420, 760));
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();

    // The whole dialog fits: its own scroll view has nothing to scroll
    final outer = tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable))
        .first);
    expect(outer.position.maxScrollExtent, 0);
    expect(tester.takeException(), isNull);

    // The officer list scrolls on its own
    final list = find.descendant(
        of: find.byKey(const ValueKey('officer-list')),
        matching: find.byType(Scrollable));
    expect(tester.state<ScrollableState>(list).position.maxScrollExtent,
        greaterThan(0));
    final sendY = tester
        .getTopLeft(find.widgetWithText(ElevatedButton, 'Send Reminder'))
        .dy;
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
        tester
            .getTopLeft(find.widgetWithText(ElevatedButton, 'Send Reminder'))
            .dy,
        sendY);
  });

  testWidgets('more than three chosen show as two names and +N more',
      (tester) async {
    final five = [
      for (var i = 0; i < 5; i++)
        {
          'uid': 'n$i',
          'name': 'Officer $i',
          'designation': 'PC',
          'badge_number': '${6100 + i}'
        }
    ];
    await pump(tester, officers: five);
    await tester.tap(find.text('Send Reminder').first);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(ValueKey('pick-n$i')));
    }
    await tester.pumpAndSettle();
    expect(find.text('4 of 5 selected'), findsOneWidget);
    expect(find.text('+2 more'), findsOneWidget);
    expect(find.text('Officer 3'), findsOneWidget,
        reason: 'only in the list now');
  });
}
