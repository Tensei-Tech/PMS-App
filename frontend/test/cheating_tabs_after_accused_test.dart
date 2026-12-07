// Cheating (also Coin, Extortion): the "Type of Cheating" and "Victim
// Details" tabs come right after Accused, before the officer tab.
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
  "category_id": 903,
  "category_code": "TEST_CHEATING_TABS",
  "category_name": "Cheating",
  "fields": [
    {"field_def_id": 1, "field_key": "complainant_name", "field_label": "Complainant Name",
     "field_type": "text", "field_source": "common", "section": "Complainant", "display_order": 80},
    {"field_def_id": 2, "field_key": "accused_name", "field_label": "Accused Name",
     "field_type": "text", "field_source": "common", "section": "Accused", "display_order": 180},
    {"field_def_id": 3, "field_key": "io_name", "field_label": "IO",
     "field_type": "text", "field_source": "common", "section": "Officer", "display_order": 470},
    {"field_def_id": 4, "field_key": "cheating_total_value", "field_label": "Total Value",
     "field_type": "number", "field_source": "custom", "section": "Type of Cheating",
     "display_order": 2030},
    {"field_def_id": 5, "field_key": "cheating_victims", "field_label": "Victims",
     "field_type": "repeating_group", "field_source": "custom", "section": "Victim Details",
     "display_order": 2110},
    {"field_def_id": 6, "field_key": "cheating_victim_name", "field_label": "Name",
     "field_type": "text", "field_source": "custom", "section": "Victim Details",
     "display_order": 2111, "parent_field_key": "cheating_victims"}
  ]
}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
  });

  testWidgets('Type of Cheating and Victim Details come right after Accused',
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

    double x(String tab) => tester.getTopLeft(find.text(tab).first).dx;
    expect(x('Accused'), lessThan(x('Type of Cheating')));
    expect(x('Type of Cheating'), lessThan(x('Victim Details')));
    expect(x('Victim Details'), lessThan(x('IO / Registered By')));
  });
}
