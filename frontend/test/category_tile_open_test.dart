// test/category_tile_open_test.dart
// A dashboard category tile opens on one tap even when the server is slow:
// the category list and the hub settings are asked for together, a spinner
// shows while they come, and a second tap meanwhile does not open the screen
// twice (CategoryNavigationHelper.handleDashboardCategoryTap).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:khakhi_diary/screens/no_form_configured_screen.dart';
import 'package:khakhi_diary/services/ad_service.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/services/history_sheeter_service.dart';
import 'package:khakhi_diary/services/mpda_service.dart';
import 'package:khakhi_diary/services/nc_service.dart';
import 'package:khakhi_diary/services/rti_service.dart';
import 'package:khakhi_diary/utils/category_navigation_helper.dart';

class _PushCounter extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

void main() {
  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCategoryCache();
    CategoryNavigationHelper.clearCache();
    RtiService().clearConfigCache();
    HistorySheeterService().clearConfigCache();
    MpdaService().clearConfigCache();
    NcService().clearConfigCache();
    AdService().clearConfigCache();
  });
  tearDown(() => ApiService.clientForTesting = null);

  testWidgets(
      'slow server: requests go out together, a spinner shows, and two '
      'quick taps open the screen once', (tester) async {
    const delay = Duration(milliseconds: 600);
    var started = 0;
    var finished = 0;
    var startedBeforeAnyFinished = 0;
    ApiService.clientForTesting = MockClient((req) async {
      started++;
      if (finished == 0) startedBeforeAnyFinished = started;
      await Future<void>.delayed(delay);
      finished++;
      final body = req.url.path.contains('/categories')
          ? '[]'
          : '{"target_category_code": "OTHER"}';
      return http.Response(body, 200,
          headers: {'content-type': 'application/json'});
    });

    final pushes = _PushCounter();
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [pushes],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  CategoryNavigationHelper.handleDashboardCategoryTap(
                context: context,
                categoryName: 'TEST Unlinked Tile',
                moduleKey: 'test_unlinked_tile',
              ),
              child: const Text('Tile'),
            ),
          ),
        ),
      ),
    ));
    final initialPushes = pushes.pushes;

    // Two quick taps while the server has not answered
    await tester.tap(find.text('Tile'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Tile'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 200));

    // A spinner shows while it waits
    expect(find.byKey(const ValueKey('tile_opening_spinner')), findsOneWidget);
    // The category list and the five settings were all asked for before
    // the first answer came (together, not one after another)
    expect(startedBeforeAnyFinished, greaterThanOrEqualTo(6));

    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // One screen opened, the spinner is gone
    expect(pushes.pushes - initialPushes, 1);
    expect(find.byType(NoFormConfiguredScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('tile_opening_spinner')), findsNothing);
  });
}
