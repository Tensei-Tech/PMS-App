// Station Command Panel -> Create Officers: the rank list follows the Station
// Head's rank (only ranks below it), the page fits a laptop screen with no scrolling, a new
// officer is sent for the head's own station, and Approve activates an
// officer on the same page.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/create_officers_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:provider/provider.dart';

/// A signed-in Station Head (no login needed).
class _Head extends AuthProvider {
  _Head(this._designation);
  final String _designation;
  @override
  String get designation => _designation;
  @override
  String get roleId => 'station_head';
  @override
  String get stationName => 'Sadar Police Station';
  @override
  String get district => 'Nagpur';
  @override
  String get stateCode => 'MH';
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('only the ranks below the head: PI, then API, then ASI, HC, NPC, PC',
      () {
    const pairs = ['ASI', 'HC', 'NPC', 'PC'];
    expect(stationOfficerRanks('PI'), ['API', 'PSI', ...pairs]);
    expect(stationOfficerRanks('API'), ['PSI', ...pairs]);
    expect(stationOfficerRanks('P.S.I.'), pairs);
    expect(stationOfficerRanks(''), pairs);
    expect(designationForRank('HC / WHC'), 'HC');
    expect(designationForRank('API'), 'API');
  });

  test('the list groups by rank, API down to PC, keeping order inside', () {
    final groups = groupOfficersByRank([
      {'name': 'a', 'designation': 'PC'},
      {'name': 'b', 'designation': 'PSI'},
      {'name': 'c', 'designation': 'HC'},
      {'name': 'd', 'designation': 'PSI'},
      {'name': 'e', 'designation': ''},
    ]);
    expect(groups.map((g) => g.key), ['PSI', 'HC', 'PC', 'Other']);
    expect(groups.first.value.map((o) => o['name']), ['b', 'd']);
  });

  test('a generated password is long enough and mixes letters, digits, symbol',
      () {
    final p = generateOfficerPassword();
    expect(p.length, greaterThanOrEqualTo(8));
    expect(p, matches(RegExp(r'[A-Z]')));
    expect(p, matches(RegExp(r'\d')));
    expect(p, contains('@'));
  });

  Future<List<http.Request>> pump(WidgetTester tester, String designation,
      {List<Map<String, dynamic>> officers = const [],
      Size size = const Size(1366, 768)}) async {
    final requests = <http.Request>[];
    final list = [...officers];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (path.contains('/officers/created-by-me/')) {
        return http.Response(jsonEncode(list), 200,
            headers: {'content-type': 'application/json'});
      }
      if (path.contains('/approve-registration/')) {
        return http.Response('{"message": "ok"}', 200,
            headers: {'content-type': 'application/json'});
      }
      if (path.contains('/auth/register/')) {
        final body = jsonDecode(request.body) as Map;
        list.insert(0, {
          'uid': 'new-1',
          'name': body['full_name'],
          'designation': body['designation'],
          'badge_number': body['badge_number'],
          'email': body['email'],
          'account_status': 'pending_approval',
        });
        return http.Response('{"account_status": "pending_approval"}', 202,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    // A laptop screen unless told otherwise
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head(designation),
      child: const MaterialApp(home: CreateOfficersScreen()),
    ));
    await tester.pumpAndSettle();
    return requests;
  }

  Future<void> openRanks(WidgetTester tester) async {
    await tester.tap(find.text('Select rank'));
    await tester.pumpAndSettle();
  }

  testWidgets('PI head: API and PSI in the list; fits without scrolling',
      (tester) async {
    await pump(tester, 'PI');
    // The form fits: its scroll (there for short windows) has nothing to do
    final formScroll = find
        .descendant(
            of: find.byKey(const ValueKey('create-officer-form-scroll')),
            matching: find.byType(Scrollable))
        .first;
    expect(
        tester.state<ScrollableState>(formScroll).position.maxScrollExtent, 0);
    expect(find.text('Sadar Police Station'), findsOneWidget);
    await openRanks(tester);
    expect(find.text('API'), findsWidgets);
    expect(find.text('PSI'), findsWidgets);
    expect(find.text('PC'), findsWidgets);
    expect(find.textContaining('WPC'), findsNothing);
  });

  testWidgets('a short window: the form scrolls instead of overflowing',
      (tester) async {
    await pump(tester, 'PI', size: const Size(1366, 560));
    // Empty form + Create account: error lines make every box taller
    await tester.ensureVisible(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final formScroll = find
        .descendant(
            of: find.byKey(const ValueKey('create-officer-form-scroll')),
            matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(formScroll).position;
    expect(position.maxScrollExtent, greaterThan(0));
    // The buttons can be reached
    await tester.drag(formScroll, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
    final button = tester.getRect(find.text('Create account'));
    expect(button.bottom, lessThanOrEqualTo(560));
  });

  testWidgets('API head: PSI and the four base ranks, no API', (tester) async {
    await pump(tester, 'API');
    expect(find.text('Station head: API'), findsOneWidget);
    await openRanks(tester);
    expect(find.text('Ranks below station head (API)'), findsWidgets);
    expect(find.text('PSI'), findsWidgets);
    expect(find.text('ASI'), findsWidgets);
    expect(find.text('API'), findsNothing);
  });

  testWidgets('page opened again: Recently added is grouped by rank',
      (tester) async {
    await pump(tester, 'PI', officers: [
      {
        'uid': '1',
        'name': 'Asha Pc',
        'designation': 'PC',
        'account_status': 'active'
      },
      {
        'uid': '2',
        'name': 'Ravi Psi',
        'designation': 'PSI',
        'badge_number': '34',
        'account_status': 'active'
      },
      {
        'uid': '3',
        'name': 'Mohan Psi',
        'designation': 'PSI',
        'account_status': 'pending_approval'
      },
    ]);
    expect(find.text('Recently added'), findsOneWidget);
    expect(find.text('PSI · 2'), findsOneWidget);
    expect(find.text('PC · 1'), findsOneWidget);
    expect(find.text('New'), findsNothing);
    expect(find.text('Buckle 34'), findsOneWidget);
    // PSI group above PC
    expect(tester.getTopLeft(find.text('PSI · 2')).dy,
        lessThan(tester.getTopLeft(find.text('PC · 1')).dy));
    expect(tester.getTopLeft(find.text('Ravi Psi')).dy,
        lessThan(tester.getTopLeft(find.text('Asha Pc')).dy));
  });

  testWidgets('create sends the head station; Approve makes it Active',
      (tester) async {
    final requests = await pump(tester, 'PI');
    await openRanks(tester);
    await tester.tap(find.text('HC').last);
    await tester.pumpAndSettle();
    final boxes = find.byType(TextFormField);
    // Wide layout, row by row: name, mobile, personal email, buckle,
    // government email, password
    await tester.enterText(boxes.at(0), 'Suresh Pawar');
    await tester.enterText(boxes.at(1), '9876543210');
    await tester.enterText(boxes.at(2), 'ramesh.patil@gmail.com');
    await tester.enterText(boxes.at(3), 'MH-1244');
    await tester.enterText(boxes.at(4), 'ramesh@mahapolice.gov.in');
    await tester.tap(find.text('Select gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transgender').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(requests
        .firstWhere((r) => r.url.path.contains('/auth/register/'))
        .body) as Map;
    expect(sent['designation'], 'HC');
    expect(sent['email'], 'ramesh@mahapolice.gov.in');
    expect(sent['badge_number'], 'MH-1244');
    expect(sent['gender'], 'Transgender');
    expect(sent['personal_email'], 'ramesh.patil@gmail.com');
    expect(sent['role_id'], 'officer');
    expect(sent['station_name'], 'Sadar Police Station');

    // It waits on this page, newest first and tagged New, with Approve
    expect(find.text('Recently added'), findsOneWidget);
    expect(find.text('Suresh Pawar'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Buckle MH-1244'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(
        requests.any((r) => r.url.path.contains('new-1/approve-registration')),
        isTrue);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('a long Recently added list scrolls inside its pane',
      (tester) async {
    await pump(tester, 'PI', officers: [
      for (var i = 0; i < 30; i++)
        {
          'uid': 'u$i',
          'name': 'Officer $i',
          'designation': i.isEven ? 'PC' : 'HC',
          'badge_number': '${6000 + i}',
          'email': 'o$i@mahapolice.gov.in',
          'account_status': 'active',
        }
    ]);
    // No "bottom overflowed" on a 1366 x 768 screen
    expect(tester.takeException(), isNull);
    final list = find
        .descendant(
            of: find.byKey(const ValueKey('recently-added-list')),
            matching: find.byType(Scrollable))
        .first;
    expect(tester.state<ScrollableState>(list).position.maxScrollExtent,
        greaterThan(0));
    await tester.drag(list, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Officer 28'), findsOneWidget);
  });

  testWidgets(
      'phone layout pairs Rank/Buckle and Mobile/Personal email into a compact form',
      (tester) async {
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      if (request.url.path.contains('/officers/created-by-me/')) {
        return http.Response('[]', 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head('PI'),
      child: const MaterialApp(home: CreateOfficersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final rankLabel = tester.getRect(find.text('Rank'));
    final buckleLabel = tester.getRect(find.text('Buckle no.'));
    expect(rankLabel.right, lessThan(buckleLabel.left));
    expect((rankLabel.top - buckleLabel.top).abs(), lessThan(2.0));

    final mobileLabel = tester.getRect(find.text('Mobile number'));
    final personalLabel = tester.getRect(find.text('Personal email'));
    expect(mobileLabel.right, lessThan(personalLabel.left));
    expect((mobileLabel.top - personalLabel.top).abs(), lessThan(2.0));
  });

  testWidgets(
      'narrow desktop/DevTools viewport (877x725) renders without overflow',
      (tester) async {
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      if (request.url.path.contains('/officers/created-by-me/')) {
        return http.Response('[]', 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);

    tester.view.physicalSize = const Size(877, 725);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head('PI'),
      child: const MaterialApp(home: CreateOfficersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
