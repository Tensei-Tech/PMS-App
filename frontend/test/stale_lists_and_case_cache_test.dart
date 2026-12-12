import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/utils/category_navigation_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lists already on the phone are shown at once; old ones are refreshed in
/// the background instead of making the screen load again.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> paths;
  late List<Map<String, dynamic>> Function(String path) reply;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService().setAuthToken('test-token');
    CaseService().clearCategoryCache();
    CategoryNavigationHelper.clearCache();
    paths = [];
    ApiService.clientForTesting = MockClient((request) async {
      paths.add(request.url.path);
      return http.Response(jsonEncode(reply(request.url.path)), 200);
    });
  });

  tearDown(() {
    ApiService.clientForTesting = null;
    CaseService().clearCategoryCache();
    CategoryNavigationHelper.clearCache();
  });

  test('an old tab list is shown at once and refreshed in the background',
      () async {
    var version = 1;
    reply = (_) => [
          {'label': 'Tile v$version'}
        ];
    expect(
        (await CaseService().fetchDashboardTiles()).single['label'], 'Tile v1');

    version = 2;
    CaseService().markCategoryCacheStale();
    // Shown at once: the old list.
    expect(
        (await CaseService().fetchDashboardTiles()).single['label'], 'Tile v1');
    await pumpEventQueue();
    expect(paths.length, 2, reason: 'one background refresh');
    // Next open: the fresh list, without another request.
    expect(
        (await CaseService().fetchDashboardTiles()).single['label'], 'Tile v2');
    expect(paths.length, 2);
  });

  test('case-type children: old list shown, refreshed once in background',
      () async {
    var version = 1;
    reply = (_) => [
          {'category_name': 'Child v$version'}
        ];
    final first = await CategoryNavigationHelper.getChildren('Dacoity');
    expect(first.single['category_name'], 'Child v1');

    version = 2;
    CaseService().markCategoryCacheStale();
    CategoryNavigationHelper.markAllStale();
    final shown = await CategoryNavigationHelper.getChildren('Dacoity');
    expect(shown.single['category_name'], 'Child v1');
    await pumpEventQueue();
    final next = await CategoryNavigationHelper.getChildren('Dacoity');
    expect(next.single['category_name'], 'Child v2');
    expect(paths.length, 2);
  });

  test('children: a failed request keeps the last list', () async {
    reply = (_) => [
          {'category_name': 'Kept'}
        ];
    await CaseService().fetchCategoryChildren('Robbery');
    ApiService.clientForTesting =
        MockClient((_) async => throw Exception('offline'));
    final again = await CaseService()
        .fetchCategoryChildren('Robbery', forceRefresh: true);
    expect(again.single['category_name'], 'Kept');
  });

  test('a case list is reused, and a load in progress is shared', () async {
    final gate = Completer<void>();
    var calls = 0;
    ApiService.clientForTesting = MockClient((_) async {
      calls++;
      await gate.future;
      return http.Response(
          jsonEncode([
            {'id': 'c1', 'module_key': 'speed_test_mod'}
          ]),
          200);
    });
    final a = CaseService()
        .fetchCases(moduleKey: 'speed_test_mod', stationId: 'Kamptee');
    final b = CaseService()
        .fetchCases(moduleKey: 'speed_test_mod', stationId: 'Kamptee');
    gate.complete();
    expect((await a).single.id, 'c1');
    expect((await b).single.id, 'c1');
    expect(calls, 1);

    await CaseService()
        .fetchCases(moduleKey: 'speed_test_mod', stationId: 'Kamptee');
    expect(calls, 1, reason: 'reused within casesFreshFor');

    await CaseService().fetchCases(
        moduleKey: 'speed_test_mod', stationId: 'Kamptee', forceRefresh: true);
    expect(calls, 2, reason: 'saves and deletes still refresh at once');
  });
}
