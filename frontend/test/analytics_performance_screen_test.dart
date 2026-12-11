// Crime Analytics & Performance reads the station's real cases from the
// Django backend (GET /api/cases/, every page), not the old empty Firestore
// stream: Total / Pending / Disposed, category split and IO pendency come
// from them, and a failed load shows Retry.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/modules/core/models/base_record.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/analytics_performance_screen.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:provider/provider.dart';

class _Head extends AuthProvider {
  @override
  String get designation => 'PI';
  @override
  String get roleId => 'station_head';
  @override
  String get stationName => 'Kamptee Police Station';
}

class _Hc extends AuthProvider {
  @override
  String get uid => 'hc-uid';
  @override
  String get designation => 'HC';
  @override
  String get roleId => 'officer';
  @override
  String get stationName => 'Kamptee Police Station';
}

ModuleRecord _record(String id, {String createdBy = '', String? ioUid}) =>
    ModuleRecord(
      id: id,
      moduleKey: 'form_1_5',
      title: 'Murder',
      caseNumber: id,
      description: '',
      complainant: '',
      accused: '',
      location: '',
      incidentDate: DateTime(2026, 12, 1),
      priority: 'High',
      status: 'Open',
      assignedOfficer: '',
      createdBy: createdBy,
      assignedOfficerUid: ioUid,
      stationName: 'Kamptee Police Station',
    );

Map<String, dynamic> _case(int i, String status, String io) => {
      'id': 'c$i',
      'case_number': 'CR-$i/2026',
      'title': 'Case $i',
      'status': status,
      'module_key': 'theft',
      'category': 'theft',
      'assigned_officer': io,
      'station_name': 'Kamptee Police Station',
      'created_at': DateTime.now().toIso8601String(),
    };

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<List<http.Request>> pump(WidgetTester tester,
      {bool fail = false}) async {
    final requests = <http.Request>[];
    // Two pages: 100 cases, then 3 more.
    final page1 = [
      for (var i = 0; i < 100; i++)
        _case(i, i < 40 ? 'Disposal' : 'Under Investigation', 'PSI Shinde'),
    ];
    final page2 = [
      _case(100, 'Closed', 'PSI Shinde'),
      _case(101, 'Open', 'ASI More'),
      _case(102, 'Open', ''),
    ];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/cases/')) {
        if (fail) return http.Response('{"error": "down"}', 500);
        final page = request.url.queryParameters['page'] ?? '1';
        final body = page == '1'
            ? {'count': 103, 'next': 'page2', 'results': page1}
            : {'count': 103, 'next': null, 'results': page2};
        return http.Response(jsonEncode(body), 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = const Size(1366, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Head(),
      child: const MaterialApp(home: AnalyticsPerformanceScreen()),
    ));
    await tester.pumpAndSettle();
    return requests;
  }

  testWidgets('counts come from every page of the station cases',
      (tester) async {
    final requests = await pump(tester);
    final caseCalls =
        requests.where((r) => r.url.path.endsWith('/cases/')).toList();
    expect(caseCalls, hasLength(2));
    expect(caseCalls.first.url.queryParameters['station_name'],
        'Kamptee Police Station');
    expect(caseCalls.last.url.queryParameters['page'], '2');

    expect(find.text('103'), findsOneWidget); // Total
    expect(find.text('62'), findsOneWidget); // Pending
    expect(find.text('41'), findsOneWidget); // Disposed (40 + Closed)
    expect(find.text('103 (100%)'), findsOneWidget);
    expect(find.text('PSI Shinde'), findsOneWidget);
    expect(find.text('60 Pending'), findsOneWidget);
    expect(find.text('Unassigned IO'), findsOneWidget);
  });

  testWidgets('a failed load shows Retry, not zeros', (tester) async {
    await pump(tester, fail: true);
    expect(find.text("Couldn't load the station's cases."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Total Crime'), findsNothing);
  });

  for (final width in const [1366.0, 360.0]) {
    testWidgets('Month + Year period filter (width $width)', (tester) async {
      await pump(tester);
      tester.view.physicalSize = Size(width, 2400);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('All time'), findsOneWidget);

      // Last year: none of the cases (all created now) are left
      final now = DateTime.now();
      await tester.tap(find.byKey(const Key('analytics-year')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${now.year - 1}').last);
      await tester.pumpAndSettle();
      expect(find.text('0 (100%)'), findsOneWidget);

      // A month on its own picks that month of this year (January: the
      // first entry, so it is on screen when the menu opens)
      await tester.tap(find.byTooltip('Show all time'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('analytics-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('January').last);
      await tester.pumpAndSettle();
      expect(find.text('January ${now.year}'), findsOneWidget);
      expect(find.text(now.month == 1 ? '103 (100%)' : '0 (100%)'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('Station staff see only their own cases', () {
    final records = [
      _record('mine', createdBy: 'hc-uid'),
      _record('my-io', createdBy: 'head-uid', ioUid: 'hc-uid'),
      _record('head', createdBy: 'head-uid'),
      _record('other', createdBy: 'psi-uid', ioUid: 'psi-uid'),
    ];

    test('an HC gets the cases they created or are the I.O. of', () {
      final ids = AnalyticsPerformanceScreen.casesFor(records, _Hc())
          .map((r) => r.id)
          .toList();
      expect(ids, ['mine', 'my-io']);
    });

    test('the station head still gets every station case', () {
      final ids = AnalyticsPerformanceScreen.casesFor(records, _Head())
          .map((r) => r.id)
          .toList();
      expect(ids, ['mine', 'my-io', 'head', 'other']);
    });
  });

  testWidgets(
      'KPI donut chart supports clicking, tooltip readout, and small screens',
      (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('analytics-kpi-donut-card')), findsOneWidget);
    expect(
        find.byKey(const Key('analytics-category-bar-card')), findsOneWidget);
    expect(
        find.byKey(const Key('analytics-category-bar-card')), findsOneWidget);
    expect(find.text('103'), findsOneWidget);
    expect(find.text('103 (100%)'), findsOneWidget);
    expect(find.text('62'), findsOneWidget);
    expect(find.text('41'), findsOneWidget);

    await tester.tap(find.byKey(const Key('kpi-row-pending')));
    await tester.pumpAndSettle();
    expect(find.text('Pending: 62 cases (60.2%)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('kpi-row-disposed')));
    await tester.pumpAndSettle();
    expect(find.text('Disposed: 41 cases (39.8%)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('kpi-row-total')));
    await tester.pumpAndSettle();
    expect(find.text('Total Crime: 103 cases (100%)'), findsOneWidget);

    // Small phone width (360x640) renders without overflow.
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('analytics-kpi-donut-card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Time Wise calendar filter opens and filters cases',
      (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('analytics-calendar-filter')), findsOneWidget);
    expect(find.text('Time Wise'), findsOneWidget);

    await tester.tap(find.byKey(const Key('analytics-calendar-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Range').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Under 1 month').last);
    await tester.pumpAndSettle();

    expect(find.text('Under 1 month'), findsWidgets);
    expect(find.text('103 (100%)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('IO pendency card expands and collapses cases on tap',
      (tester) async {
    await pump(tester);
    expect(find.text('PSI Shinde'), findsOneWidget);
    expect(find.text('Case 40'), findsNothing);

    await tester.tap(find.text('PSI Shinde'));
    await tester.pumpAndSettle();
    expect(find.text('Case 40'), findsOneWidget);

    await tester.tap(find.text('PSI Shinde'));
    await tester.pumpAndSettle();
    expect(find.text('Case 40'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
