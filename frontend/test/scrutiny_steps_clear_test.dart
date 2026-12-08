// test/scrutiny_steps_clear_test.dart
// The approval steps (SDPO / ACP -> Addl. SP / DCP -> Addl. CP -> APP): a step
// unlocks only once the one above has a date. Clearing a step's date locks
// the steps below again, and their dates are cleared with it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/modules/form_iv/providers/form_iv_provider.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_form_screen.dart';

const _keys = [
  'sdpo_acp_send_date',
  'sdpo_acp_grant_date',
  'addl_sp_dcp_send_date',
  'addl_sp_dcp_grant_date',
  'addl_cp_send_date',
  'addl_cp_grant_date',
  'app_send_date',
  'app_grant_date',
];

String _formDefinition() {
  final fields = [
    for (final k in _keys)
      '{"field_key": "$k", "field_label": "$k", "field_type": "date", '
          '"section_key": "Scrutiny", "section": "Scrutiny"}'
  ].join(',\n');
  return '''{
  "category_id": 1,
  "category_name": "TEST Scrutiny",
  "sections": [
    {"section_key": "Scrutiny", "section_title": "Scrutiny", "display_order": 1}
  ],
  "fields": [$fields]
}''';
}

Future<void> _pump(WidgetTester tester, Map<String, dynamic> data) async {
  ApiService.clientForTesting = MockClient((req) async {
    if (req.url.path.contains('/form-definition/')) {
      return http.Response(_formDefinition(), 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('{}', 200,
        headers: {'content-type': 'application/json'});
  });
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider()),
      ChangeNotifierProvider(create: (_) => FormIVProvider()),
    ],
    child: MaterialApp(
      home: DynamicFormScreen(
        moduleLabel: 'TEST Scrutiny',
        moduleKey: 'form_1_5',
        subCategory: 'TEST Scrutiny',
        initialData: data,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _clearOf(String text) => find.descendant(
    of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first,
    matching: find.byTooltip('Clear date'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
  });
  tearDown(() => ApiService.clientForTesting = null);

  testWidgets('clearing step 1 clears and locks the steps below',
      (tester) async {
    await _pump(tester, {
      'sdpo_acp_send_date': '20/12/2026',
      'addl_sp_dcp_send_date': '28/12/2026',
      'addl_sp_dcp_grant_date': '29/12/2026',
      'addl_cp_send_date': '30/12/2026',
    });
    expect(find.text('Send date: 20/12/2026'), findsOneWidget);
    expect(find.text('Send date: 28/12/2026'), findsOneWidget);
    expect(find.text('Send date: 30/12/2026'), findsOneWidget);

    await tester.tap(_clearOf('Send date: 20/12/2026'));
    await tester.pumpAndSettle();

    // Step 1 is open again; nothing below it keeps a date
    expect(find.text('Send date'), findsOneWidget);
    for (final gone in [
      'Send date: 28/12/2026',
      'Grant date: 29/12/2026',
      'Send date: 30/12/2026',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // Steps 2-4: two locked boxes each, plus their "Locked" badges
    expect(find.text('Locked'), findsNWidgets(9));
  });

  testWidgets(
      'clearing one date of a step that keeps the other leaves the '
      'steps below', (tester) async {
    await _pump(tester, {
      'sdpo_acp_send_date': '20/12/2026',
      'sdpo_acp_grant_date': '21/12/2026',
      'addl_sp_dcp_send_date': '28/12/2026',
    });
    await tester.tap(_clearOf('Grant date: 21/12/2026'));
    await tester.pumpAndSettle();
    // Step 1 still has its Send date, so step 2 stays unlocked with its date
    expect(find.text('Send date: 20/12/2026'), findsOneWidget);
    expect(find.text('Send date: 28/12/2026'), findsOneWidget);
  });
}
