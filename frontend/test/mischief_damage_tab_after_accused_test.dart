// Mischief: the "Damage Property Details" tab comes right after Accused.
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
  "category_id": 900,
  "category_code": "TEST_MISCHIEF",
  "category_name": "Mischief",
  "fields": [
    {"field_def_id": 1, "field_key": "complainant_name", "field_label": "Complainant Name",
     "field_type": "text", "field_source": "common", "section": "Complainant", "display_order": 80},
    {"field_def_id": 2, "field_key": "accused_name", "field_label": "Accused Name",
     "field_type": "text", "field_source": "common", "section": "Accused", "display_order": 180},
    {"field_def_id": 3, "field_key": "io_name", "field_label": "IO",
     "field_type": "text", "field_source": "common", "section": "Officer", "display_order": 470},
    {"field_def_id": 4, "field_key": "mischief_damaged_property", "field_label": "Damage Property",
     "field_type": "repeating_group", "field_source": "custom",
     "section": "Damage Property Details", "display_order": 2010},
    {"field_def_id": 5, "field_key": "mischief_property_name", "field_label": "2. Property Name",
     "field_type": "text", "field_source": "custom", "section": "Damage Property Details",
     "display_order": 2012, "parent_field_key": "mischief_damaged_property"}
  ]
}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
  });

  testWidgets('Damage Property Details is the tab right after Accused',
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
          moduleLabel: 'Mischief',
          moduleKey: 'form_1_5',
          subCategory: 'Mischief',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    double x(String tab) => tester.getTopLeft(find.text(tab).first).dx;
    expect(find.text('Damage Property Details'), findsWidgets);
    expect(x('Accused'), lessThan(x('Damage Property Details')));
    expect(x('Damage Property Details'), lessThan(x('IO / Registered By')));
  });
}
