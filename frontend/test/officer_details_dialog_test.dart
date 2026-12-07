// Officer Details opened by the officer's own Station Head: Edit sends only
// mobile, personal email, role and rank; Change password, Transfer and
// Deactivate / Activate call their endpoints; a review opens without them.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/widgets/officer_details_dialog.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Map<String, dynamic> officer({String status = 'active'}) => {
        'uid': 'u1',
        'name': 'Ramesh Patil',
        'designation': 'ASI',
        'badge_number': '4521',
        'phone': '9822011234',
        'email': 'ramesh.patil@mahapolice.gov.in',
        'personal_email': '',
        'role_id': 'officer',
        'account_status': status,
        'station_name': 'Kamptee Police Station',
        'district': 'Nagpur Rural',
      };

  Future<List<http.Request>> pump(WidgetTester tester,
      {Map<String, dynamic>? data,
      bool manageable = true,
      List<Map<String, dynamic>>? changes,
      Function(String, String)? onApprove}) async {
    final requests = <http.Request>[];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/stations/')) {
        return http.Response(
            jsonEncode([
              {'station_name': 'Kamptee Police Station'},
              {'station_name': 'Mouda Police Station'},
            ]),
            200,
            headers: {'content-type': 'application/json'});
      }
      final body = request.body.isEmpty ? '{}' : request.body;
      return http.Response(body, 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OfficerDetailsDialog(
          officerData: data ?? officer(),
          manageable: manageable,
          headDesignation: 'PI',
          onApprove: onApprove,
          onChanged: changes?.add,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return requests;
  }

  testWidgets('a review shows Approve, not the Station Head actions',
      (tester) async {
    await pump(tester,
        data: officer(status: 'pending_approval'), onApprove: (_, __) {});
    expect(find.text('Approve Officer'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Deactivate'), findsNothing);
  });

  testWidgets('not manageable: no actions', (tester) async {
    await pump(tester, manageable: false);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Change password'), findsNothing);
  });

  testWidgets('Edit sends mobile, personal email, role and rank only',
      (tester) async {
    final changes = <Map<String, dynamic>>[];
    final requests = await pump(tester, changes: changes);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('CONTACT AND ROLE · EDITING'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '9876543210');
    await tester.enterText(fields.at(1), 'Ramesh@Gmail.com');
    await tester.tap(find.byKey(const ValueKey('edit-rank')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HC').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final req = requests.last;
    expect(req.method, 'PATCH');
    expect(req.url.path, endsWith('/auth/officers/u1/'));
    expect(jsonDecode(req.body), {
      'phone': '9876543210',
      'personal_email': 'ramesh@gmail.com',
      'role_id': 'officer',
      'designation': 'HC',
    });
    expect(find.text('Changes saved.'), findsOneWidget);
    expect(changes.single['designation'], 'HC');
  });

  testWidgets('Edit rejects a short mobile number without a request',
      (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '98765');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a 10-digit mobile number.'), findsOneWidget);
    expect(requests.where((r) => r.method == 'PATCH'), isEmpty);
  });

  testWidgets('Change password checks the two match, then posts it',
      (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Change password'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Secret@123');
    await tester.enterText(fields.at(1), 'Secret@124');
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();
    expect(find.text("The passwords don't match."), findsOneWidget);

    await tester.enterText(fields.at(1), 'Secret@123');
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();
    expect(requests.last.url.path, endsWith('/auth/officers/u1/password/'));
    expect(jsonDecode(requests.last.body), {'password': 'Secret@123'});
  });

  testWidgets('Transfer lists other stations and sends the request',
      (tester) async {
    final requests = await pump(tester);
    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();
    final stationsReq =
        requests.firstWhere((r) => r.url.path.endsWith('/stations/'));
    expect(stationsReq.url.queryParameters['district_id'], 'Nagpur Rural');

    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    // The officer's own station isn't offered
    expect(find.text('Kamptee Police Station').hitTestable(), findsNothing);
    await tester.tap(find.text('Mouda Police Station').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Order 12/2026');
    await tester.tap(find.text('Send transfer request'));
    await tester.pumpAndSettle();

    expect(requests.last.url.path, endsWith('/auth/officers/u1/transfer/'));
    expect(jsonDecode(requests.last.body), {
      'to_station_name': 'Mouda Police Station',
      'reason': 'Order 12/2026',
    });
    expect(find.textContaining('Transfer request sent'), findsOneWidget);
  });

  testWidgets('Deactivate asks first, then Activate turns it back on',
      (tester) async {
    final changes = <Map<String, dynamic>>[];
    final requests = await pump(tester, changes: changes);
    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    expect(find.text('Deactivate Ramesh Patil?'), findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/status/')), isEmpty);

    await tester.tap(find.text('Deactivate').last);
    await tester.pumpAndSettle();
    expect(jsonDecode(requests.last.body), {'action': 'deactivate'});
    expect(find.text('Deactivated'), findsOneWidget);
    expect(changes.last['account_status'], 'inactive');

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();
    expect(jsonDecode(requests.last.body), {'action': 'activate'});
    expect(find.text('Active'), findsOneWidget);
    expect(changes.last['account_status'], 'active');
  });
}
