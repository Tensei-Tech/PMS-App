// Station Command Panel -> Create Officers: the rank list follows the Station
// Head's rank, the page fits a laptop screen with no scrolling, a new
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

  test('a PI also gets API and PSI; others get the four pairs', () {
    const pairs = ['ASI / WASI', 'HC / WHC', 'NPC / WNPC', 'PC / WPC'];
    expect(stationOfficerRanks('PI'), ['API', 'PSI', ...pairs]);
    expect(stationOfficerRanks('API'), pairs);
    expect(stationOfficerRanks('PSI'), pairs);
    expect(designationForRank('HC / WHC'), 'HC');
    expect(designationForRank('API'), 'API');
  });

  Future<List<http.Request>> pump(WidgetTester tester, String designation,
      {List<Map<String, dynamic>> officers = const []}) async {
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
          'account_status': 'pending_approval',
        });
        return http.Response('{"account_status": "pending_approval"}', 202,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    // A laptop screen
    tester.view.physicalSize = const Size(1366, 768);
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
    // The page itself does not scroll (and nothing overflows)
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.text('Sadar Police Station'), findsOneWidget);
    await openRanks(tester);
    expect(find.text('API'), findsWidgets);
    expect(find.text('PSI'), findsWidgets);
    expect(find.text('PC / WPC'), findsWidgets);
  });

  testWidgets('API head: no API or PSI', (tester) async {
    await pump(tester, 'API');
    await openRanks(tester);
    expect(find.text('ASI / WASI'), findsWidgets);
    expect(find.text('PSI'), findsNothing);
    expect(find.text('API'), findsNothing);
  });

  testWidgets('create sends the head station; Approve makes it Active',
      (tester) async {
    final requests = await pump(tester, 'PI');
    await openRanks(tester);
    await tester.tap(find.text('HC / WHC').last);
    await tester.pumpAndSettle();
    final boxes = find.byType(TextFormField);
    await tester.enterText(boxes.at(0), 'Ramesh K. Patil');
    await tester.enterText(boxes.at(1), '9876543210');
    await tester.enterText(boxes.at(2), 'MH-1244');
    await tester.enterText(boxes.at(4), 'ramesh@mahapolice.gov.in');
    await tester.tap(find.text('Create Officer Account'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(requests
        .firstWhere((r) => r.url.path.contains('/auth/register/'))
        .body) as Map;
    expect(sent['designation'], 'HC');
    expect(sent['role_id'], 'officer');
    expect(sent['station_name'], 'Sadar Police Station');

    // It waits on this page with an Approve button
    expect(find.text('Ramesh K. Patil'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(
        requests.any((r) => r.url.path.contains('new-1/approve-registration')),
        isTrue);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Active'), findsOneWidget);
  });
}
