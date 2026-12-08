// Victim Details (Cheating, Coin, Extortion): no "Victims" heading; Victim #1
// is open without clicking Add, Name / Age / Gender / Address sit on one
// line, Victim #1 can be deleted, and the filled navy "+ Add Victim" button
// adds a card.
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

const _formDefinition = '''{
  "category_id": 902,
  "category_code": "TEST_CHEATING_VICTIMS",
  "category_name": "Cheating",
  "fields": [
    {"field_def_id": 1, "field_key": "cheating_victims", "field_label": "Victims",
     "field_type": "repeating_group", "field_source": "custom", "section": "Victim Details",
     "display_order": 2110, "field_config": {"start_with_one_row": true, "add_style": "filled",
                      "one_line": true, "hide_label": true}},
    {"field_def_id": 2, "field_key": "cheating_victim_name", "field_label": "Name",
     "field_type": "text", "field_source": "custom", "section": "Victim Details",
     "display_order": 2111, "parent_field_key": "cheating_victims"},
    {"field_def_id": 3, "field_key": "cheating_victim_age", "field_label": "Age",
     "field_type": "number", "field_source": "custom", "section": "Victim Details",
     "display_order": 2112, "parent_field_key": "cheating_victims"},
    {"field_def_id": 4, "field_key": "cheating_victim_gender", "field_label": "Gender",
     "field_type": "dropdown", "field_source": "custom", "section": "Victim Details",
     "display_order": 2113, "parent_field_key": "cheating_victims",
     "options": ["Male", "Female", "Other"]},
    {"field_def_id": 5, "field_key": "cheating_victim_address", "field_label": "Address",
     "field_type": "text", "field_source": "custom", "section": "Victim Details",
     "display_order": 2114, "parent_field_key": "cheating_victims"}
  ]
}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
  });

  testWidgets('Victim #1 open, four boxes on a line, delete and add',
      (tester) async {
    ApiService.clientForTesting = MockClient((request) async {
      if (request.url.path.contains('/form-definition/')) {
        return http.Response(_formDefinition, 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => ApiService.clientForTesting = null);
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: 'Cheating',
          moduleKey: 'form_1_5',
          subCategory: 'Cheating',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Victim Details').first);
    await tester.pumpAndSettle();

    // Open without clicking Add
    expect(find.text('Victim #1'), findsOneWidget);
    Finder label(String text) => find.text(text).first;
    final y = tester.getTopLeft(label('Name')).dy;
    for (final l in ['Age', 'Gender', 'Address']) {
      expect(tester.getTopLeft(label(l)).dy, y, reason: l);
    }

    // No "Victims" heading
    expect(find.text('Victims'), findsNothing);

    // The navy filled button
    final add = find.widgetWithText(FilledButton, 'Add Victim');
    expect(add, findsOneWidget);

    // Victim #1 can be deleted too
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('Victim #1'), findsNothing);

    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Victim #1'), findsOneWidget);
    expect(find.text('Victim #2'), findsOneWidget);
  });
}
