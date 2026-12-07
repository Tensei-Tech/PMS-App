// Type of Cheating (Cheating, Coin, Extortion): Mode of Cheating, Nature of
// Fraud and Total Value on one line; the dropdowns open a list, not a dialog.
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
  "category_id": 901,
  "category_code": "TEST_CHEATING",
  "category_name": "Cheating",
  "fields": [
    {"field_def_id": 1, "field_key": "cheating_mode", "field_label": "1. Mode of Cheating",
     "field_type": "multi_select", "field_source": "custom", "section": "Type of Cheating",
     "display_order": 2010, "field_config": {"picker": "dropdown"},
     "options": ["Cash", "Online Payment (UPI)", "Cheque", "Other"]},
    {"field_def_id": 2, "field_key": "cheating_fraud_nature", "field_label": "2. Nature of Fraud",
     "field_type": "multi_select", "field_source": "custom", "section": "Type of Cheating",
     "display_order": 2020, "field_config": {"picker": "dropdown"},
     "options": ["Investment Fraud", "Other"]},
    {"field_def_id": 3, "field_key": "cheating_total_value", "field_label": "3. Total Value (₹)",
     "field_type": "number", "field_source": "custom", "section": "Type of Cheating",
     "display_order": 2030}
  ]
}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
  });

  testWidgets('three boxes on one line; Mode of Cheating opens a list',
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

    // Open the Type of Cheating tab
    await tester.tap(find.text('Type of Cheating').first);
    await tester.pumpAndSettle();

    Finder label(String text) => find.textContaining(text).first;
    final y = tester.getTopLeft(label('Mode of Cheating')).dy;
    expect(tester.getTopLeft(label('Nature of Fraud')).dy, y);
    expect(tester.getTopLeft(label('Total Value')).dy, y);

    expect(find.text('Online Payment (UPI)'), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Online Payment (UPI)'), findsOneWidget);
    expect(find.text('Other (type)'), findsOneWidget);
  });
}
