// test/recent_cases_test.dart
// Dashboard "Recent Cases": the latest saved cases, "1 to 5" crimes included.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';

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
}
