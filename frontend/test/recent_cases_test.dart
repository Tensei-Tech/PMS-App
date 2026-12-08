// test/recent_cases_test.dart
// Dashboard "Recent Cases": the latest saved cases, "1 to 5" crimes included.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/widgets/recent_cases_list.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => ApiService().setAuthToken('test-token'));
  tearDown(() => ApiService.clientForTesting = null);

  test('asks for the station\'s latest cases and keeps their order', () async {
    late Uri asked;
    ApiService.clientForTesting = MockClient((request) async {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'results': [
            {'id': 'b', 'module_key': 'form_1_5', 'sub_category': 'Murder'},
            {'id': 'a', 'module_key': 'ad', 'sub_category': 'Suicide'},
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final records = await CaseService().fetchRecentCases('Ambazari');

    expect(asked.path, endsWith('/cases/'));
    expect(asked.queryParameters,
        {'station_name': 'Ambazari', 'page_size': '100'});
    expect(records!.map((r) => r.id), ['b', 'a']);
    expect(records.first.moduleKey, 'form_1_5');
  });

  test('null, not an empty list, when the server fails', () async {
    ApiService.clientForTesting = MockClient((_) async => http.Response(
        '{}', 500,
        headers: {'content-type': 'application/json'}));
    expect(await CaseService().fetchRecentCases('Ambazari'), isNull);
  });

  for (final (width, headings) in [
    (1400.0, true),
    (760.0, true),
    (360.0, false),
  ]) {
    testWidgets('the list fits a $width wide screen, dates in full',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 600);
      addTearDown(tester.view.reset);
      var opened = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RecentCasesList(rows: [
            RecentCaseRow(
              crimeNo: 'CR/1796200446365',
              type: 'Passport Verification',
              station: 'Maharashtra Police HQ',
              date: '26 Nov 2026',
              status: 'Partially Verified',
              statusColor: Colors.blue,
              onTap: () => opened = true,
            ),
          ]),
        ),
      ));

      expect(tester.takeException(), isNull);
      expect(find.text('Crime No.'), headings ? findsOneWidget : findsNothing);
      expect(find.text('26 Nov 2026'), findsOneWidget);
      // A long crime number stays clear of the type next to or below it.
      expect(
          tester
              .getRect(find.text('CR/1796200446365'))
              .overlaps(tester.getRect(find.text('Passport Verification'))),
          isFalse);
      await tester.tap(find.text('CR/1796200446365'));
      expect(opened, isTrue);

      if (headings) {
        final headerContainer = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Crime No.'),
                matching: find.byType(Container),
              )
              .first,
        );
        final headerDec = headerContainer.decoration as BoxDecoration;
        expect(headerDec.color, const Color(0xFFF8FAFC));
      }
    });
  }
}
