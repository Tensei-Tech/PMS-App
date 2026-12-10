// Station Command Panel -> All officers and staff: the officers the Station Head
// created are listed with their status, the chips filter them, Approve
// makes a pending officer Active, and the panel shows the card with a count.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/station_admin_panel_screen.dart';
import 'package:khakhi_diary/screens/station_officers_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/utils/app_data_cache.dart';
import 'package:provider/provider.dart';

class _Head extends AuthProvider {
  @override
  String get designation => 'PI';
  @override
  String get roleId => 'station_head';
  @override
  String get stationName => 'Kamptee Police Station';
  @override
  String get stateCode => 'MH';
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    StationOfficersScreen.clearSaved();
    AppDataCache.resetForTest();
    AppDataCache.clearCaches = () {};
    AppDataCache.ensureFresh(AppDataCache.scopeFor(
        uid: 'head1', stateCode: 'MH', station: 'Kamptee Police Station'));
  });
  tearDown(AppDataCache.resetForTest);

  Future<List<http.Request>> pump(WidgetTester tester, Widget home,
      {List<Map<String, dynamic>>? officers}) async {
    final requests = <http.Request>[];
    final list = officers ??
        [
          {
            'uid': 'u1',
            'name': 'Ramesh Patil',
            'designation': 'ASI',
            'badge_number': '4521',
            'phone': '9822011234',
            'account_status': 'active',
          },
          {
            'uid': 'u2',
            'name': 'Sunita Kale',
            'designation': 'HC',
            'badge_number': '3310',
            'phone': '9970045612',
            'account_status': 'pending_approval',
          },
        ];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (path.contains('/officers/created-by-me/')) {
        return http.Response(jsonEncode(list), 200,
            headers: {'content-type': 'application/json'});
      }
      if (path.contains('/pending-approvals/')) {
        return http.Response('[]', 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{"message": "ok"}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head(),
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
    return requests;
  }

  testWidgets('lists created officers with status, count and filters',
      (tester) async {
    await pump(tester, const StationOfficersScreen());
    expect(find.text('Kamptee Police Station'), findsOneWidget);
    expect(find.text('Officers & staff'), findsOneWidget);
    expect(find.text('Showing all 2 people'), findsOneWidget);
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(find.text('ASI'), findsOneWidget);
    expect(find.text('Buckle 4521'), findsOneWidget);
    expect(find.text('Active'), findsNWidgets(2)); // filter + status pill
    expect(find.text('Pending approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.tap(find.byKey(const Key('officer-filter-pending')));
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Patil'), findsNothing);
    expect(find.text('Sunita Kale'), findsOneWidget);

    await tester.tap(find.byKey(const Key('officer-filter-active')));
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(find.text('Sunita Kale'), findsNothing);
  });

  testWidgets('Approve makes a pending officer Active', (tester) async {
    final requests = await pump(tester, const StationOfficersScreen());
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    final approve = requests.where((r) => r.method == 'POST').toList();
    expect(approve, hasLength(1));
    expect(approve.single.url.path, contains('u2'));
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Pending approval'), findsNothing);
    expect(find.text('Active'), findsNWidgets(3)); // filter + 2 pills
    expect(
        find.descendant(
            of: find.byKey(const Key('officer-filter-active')),
            matching: find.text('2')),
        findsOneWidget);
  });

  testWidgets('reopening shows the last list at once, then refreshes it',
      (tester) async {
    await pump(tester, const StationOfficersScreen());
    expect(find.text('Ramesh Patil'), findsOneWidget);

    // Leave the page; next time the server is slow.
    await tester.pumpWidget(const SizedBox());
    var calls = 0;
    ApiService.clientForTesting = MockClient((request) async {
      calls++;
      await Future<void>.delayed(const Duration(seconds: 3));
      return http.Response(
          jsonEncode([
            {
              'uid': 'u3',
              'name': 'New Officer',
              'designation': 'PC',
              'account_status': 'active',
            }
          ]),
          200,
          headers: {'content-type': 'application/json'});
    });
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head(),
      child: const MaterialApp(home: StationOfficersScreen()),
    ));
    await tester.pump();
    // No spinner: the saved list is on screen while the refresh runs.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(calls, 1);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('New Officer'), findsOneWidget);
    expect(find.text('Ramesh Patil'), findsNothing);
  });

  testWidgets('another login does not see the saved list', (tester) async {
    await pump(tester, const StationOfficersScreen());
    await tester.pumpWidget(const SizedBox());
    AppDataCache.ensureFresh(AppDataCache.scopeFor(
        uid: 'head2', stateCode: 'MH', station: 'Kamptee Police Station'));
    await pump(tester, const StationOfficersScreen(), officers: []);
    expect(find.text('Ramesh Patil'), findsNothing);
    expect(find.textContaining("You haven't created any officers yet"),
        findsOneWidget);
  });

  testWidgets('no officers yet shows an empty state', (tester) async {
    await pump(tester, const StationOfficersScreen(), officers: []);
    expect(find.textContaining('You haven\'t created any officers yet'),
        findsOneWidget);
  });

  testWidgets(
      'panel has an All officers and staff card with the count that opens it',
      (tester) async {
    await pump(tester, const StationAdminPanelScreen());
    expect(find.text('All officers and staff'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('All officers and staff'));
    await tester.pumpAndSettle();
    expect(find.byType(StationOfficersScreen), findsOneWidget);
    expect(find.text('Showing all 2 people'), findsOneWidget);
  });

  testWidgets('panel cards: create, approvals, officers and staff, audit',
      (tester) async {
    await pump(tester, const StationAdminPanelScreen());
    final titles = [
      'Create Officers',
      'Approval pending',
      'All officers and staff',
      'Station Audit Trail & Logs',
    ];
    final tops = [for (final t in titles) tester.getTopLeft(find.text(t))];
    // Wide: create | approvals on top, officers | audit below
    final wide = tops[0].dy == tops[1].dy;
    if (wide) {
      expect(tops[0].dx, lessThan(tops[1].dx));
      expect(tops[2].dy, greaterThan(tops[0].dy));
      expect(tops[2].dy, tops[3].dy);
      expect(tops[2].dx, lessThan(tops[3].dx));
    } else {
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i].dy, greaterThan(tops[i - 1].dy));
      }
    }
    expect(find.textContaining('Add officers and staff to'), findsOneWidget);
    expect(
        find.textContaining(
            'pending registration requests for officers and staff in'),
        findsOneWidget);
    expect(find.textContaining('View the officers and staff you created in'),
        findsOneWidget);
    expect(find.textContaining('officer and staff activity inside'),
        findsOneWidget);
    expect(find.text('Station Officers'), findsNothing);
    expect(find.text('Station Staff Approvals (Pending)'), findsNothing);
  });

  testWidgets('switches between grid and list view on desktop and phone',
      (tester) async {
    await pump(tester, const StationOfficersScreen());

    // Default is grid view: two cards side-by-side at same Y.
    expect(tester.getTopLeft(find.text('Ramesh Patil')).dy,
        equals(tester.getTopLeft(find.text('Sunita Kale')).dy));

    // Switch to list view.
    await tester.tap(find.byKey(const Key('officers-view-list')));
    await tester.pumpAndSettle();

    expect(find.byType(ListView), findsOneWidget);
    expect(tester.getTopLeft(find.text('Sunita Kale')).dy,
        greaterThan(tester.getTopLeft(find.text('Ramesh Patil')).dy));
    expect(find.text('ASI  •  Buckle 4521  •  9822011234'), findsOneWidget);
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    // Resize to phone width (360x780) and verify list view fits cleanly.
    tester.view.physicalSize = const Size(360, 780);
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(find.text('Sunita Kale'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('View details'), findsNothing);

    // Switch back to grid view.
    await tester.tap(find.byKey(const Key('officers-view-grid')));
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsNothing);
  });
}
