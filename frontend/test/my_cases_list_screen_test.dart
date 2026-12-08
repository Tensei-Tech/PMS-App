// My Cases: tapping a module card lists only the officer's own cases of
// that module (the ones the card counted), with All / Pending / Disposed.
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:khakhi_diary/modules/core/models/base_record.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/screens/my_cases_list_screen.dart';
import 'package:khakhi_diary/widgets/my_cases_module_selector.dart';
import 'package:provider/provider.dart';

class _Hc extends AuthProvider {
  @override
  String get uid => 'hc-uid';
  @override
  String get designation => 'HC';
  @override
  String get stationName => 'Kamptee Police Station';
}

ModuleRecord _record(String id, String module, String status,
        {String sub = 'Murder'}) =>
    ModuleRecord(
      id: id,
      moduleKey: module,
      title: sub,
      caseNumber: 'CR $id/2026',
      description: '',
      complainant: '',
      accused: '',
      location: '',
      incidentDate: DateTime(2026, 12, 1),
      priority: 'High',
      status: status,
      assignedOfficer: 'gauri patil',
      subCategory: sub,
      createdBy: 'hc-uid',
      stationName: 'Kamptee Police Station',
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final records = [
    _record('01', 'form_1_5', 'Under Investigation'),
    _record('02', 'form_1_5', 'Disposal'),
    _record('03', 'nc', 'Open', sub: 'N.C.'),
  ];

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Hc(),
      child: MaterialApp(home: Scaffold(body: home)),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a card opens only its own cases, with the same count',
      (tester) async {
    await pump(
        tester,
        SingleChildScrollView(
            child: MyCasesPillsLandingView(records: records)));
    expect(find.text('2 cases'), findsOneWidget); // Form I-V card
    await tester.tap(find.text('Form I-V'));
    await tester.pumpAndSettle();

    expect(find.byType(MyCasesListScreen), findsOneWidget);
    expect(find.text('My cases · Kamptee Police Station'), findsOneWidget);
    expect(find.text('Showing: only your cases'), findsOneWidget);
    expect(find.text('Murder · CR 01/2026'), findsOneWidget);
    expect(find.text('Murder · CR 02/2026'), findsOneWidget);
    expect(find.text('N.C. · CR 03/2026'), findsNothing);
  });

  testWidgets('Pending and Disposed narrow the list', (tester) async {
    await pump(
        tester,
        MyCasesListScreen(
            title: 'Form I-V',
            records:
                MyCasesPillsLandingView.recordsForPill(records, 'form_1_5')));
    await tester.tap(find.byKey(const ValueKey('my-cases-filter-pending')));
    await tester.pumpAndSettle();
    expect(find.text('Murder · CR 01/2026'), findsOneWidget);
    expect(find.text('Murder · CR 02/2026'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('my-cases-filter-disposed')));
    await tester.pumpAndSettle();
    expect(find.text('Murder · CR 01/2026'), findsNothing);
    expect(find.text('Murder · CR 02/2026'), findsOneWidget);
  });

  testWidgets('no cases shows a friendly message', (tester) async {
    await pump(tester, const MyCasesListScreen(title: 'Gambling', records: []));
    expect(find.text('You have no Gambling cases yet.'), findsOneWidget);
  });

  testWidgets('tapping a case opens its case report, like Home does',
      (tester) async {
    final asked = <String>[];
    ApiService().setAuthToken('test-token');
    ApiService.clientForTesting = MockClient((request) async {
      asked.add(request.url.path);
      return http.Response('down', 500);
    });
    addTearDown(() => ApiService.clientForTesting = null);
    await pump(
        tester,
        MyCasesListScreen(
            title: 'Form I-V',
            records:
                MyCasesPillsLandingView.recordsForPill(records, 'form_1_5')));
    await tester.tap(find.text('Murder · CR 01/2026'));
    await tester.pumpAndSettle();
    expect(asked, contains(endsWith('/cases/01/report-pdf/')));
  });
}
