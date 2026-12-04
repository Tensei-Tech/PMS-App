// test/accused_relation_to_victim_test.dart
// Every Accused card asks "Relation to Victim" (the list of
// /api/options/victim_accused_relations/, moved here from the Crime Against
// Women Victims tab); "Other" asks for the relation in words. The answer is
// kept on the accused as relation / relation_other.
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

const _definition = '''{
  "category_id": 71,
  "category_name": "TEST Accused Relation",
  "sections": [],
  "fields": [
    {"field_key": "accused_name", "field_label": "Accused Name", "field_type": "text",
     "section": "Accused", "display_order": 1}
  ]
}''';

void main() {
  testWidgets('Accused card: Relation to Victim, Other asks for words',
      (tester) async {
    // The test font is wider than the app's: the Gender box overflows with
    // or without this change, so only overflow errors are let through
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('overflowed')) {
        onError?.call(details);
      }
    };
    addTearDown(() => FlutterError.onError = onError);
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    addTearDown(() => ApiService.clientForTesting = null);
    ApiService.clientForTesting = MockClient((req) async {
      final path = req.url.path;
      String body = '{}';
      if (path.contains('/form-definition/')) {
        body = _definition;
      } else if (path.contains('/options/victim_accused_relations/')) {
        body = '["Husband", "Neighbour", "Other"]';
      } else if (path.contains('/options/')) {
        body = '[]';
      }
      return http.Response(body, 200,
          headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // A saved relation comes back on the card
    final accused = <String, dynamic>{
      'name': 'TEST Ravi',
      'role': 'accused',
      'relation': 'Husband',
    };
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: 'TEST',
          moduleKey: 'test',
          categoryId: 'TEST_ACCUSED_RELATION',
          initialData: {
            'accused': [accused],
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // A filled card starts folded: open it
    await tester.tap(find.text('Accused #1'));
    await tester.pumpAndSettle();
    final relation = find.text('Relation to Victim');
    await tester.ensureVisible(relation);
    await tester.pumpAndSettle();
    expect(relation, findsOneWidget);
    expect(find.text('Husband'), findsOneWidget);
    expect(find.text('Other Relation (type)'), findsNothing);

    // Pick Neighbour
    await tester.tap(find.byKey(const ValueKey('relation_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neighbour').last);
    await tester.pumpAndSettle();
    expect(find.text('Neighbour'), findsOneWidget);
    expect(find.text('Husband'), findsNothing);
    expect(find.text('Other Relation (type)'), findsNothing);

    // Other asks for the relation in words
    await tester.tap(find.byKey(const ValueKey('relation_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    expect(find.text('Other Relation (type)'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter Relation'), 'TEST Tenant');
    await tester.pump();
    expect(find.text('TEST Tenant'), findsOneWidget);
  });
}
