import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khakhi_diary/modules/form_iv/providers/form_iv_provider.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_form_screen.dart';
import 'package:provider/provider.dart';

/// IO / Registered By fields sit in the Registration Info tab, with no
/// heading of their own, instead of in a tab of their own.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> field(int id, String key, String label, String section,
          {int order = 0}) =>
      {
        'field_def_id': id,
        'field_key': key,
        'field_label': label,
        'field_source': 'common',
        'field_type': 'text',
        'is_required': false,
        'display_order': order == 0 ? id * 10 : order,
        'section': section,
      };

  MockClient buildMockClient() {
    final formDef = {
      'category_id': 1,
      'category_name': 'Murder',
      'sections': ['Crime Registration Info', 'Case Responsibility'],
      'fields': [
        field(1, 'cr_number', 'CR Number', 'Crime Registration Info'),
        field(2, 'io_name', 'IO Name', 'Case Responsibility'),
        field(3, 'io_designation', 'IO Designation', 'Case Responsibility'),
        field(4, 'registered_by_name', 'Registered By Name',
            'Case Responsibility'),
        field(5, 'registered_by_designation', 'Registered By Designation',
            'Case Responsibility'),
      ],
    };
    return MockClient((request) async {
      final path = request.url.path;
      if (path.contains('/form-definition/')) {
        return http.Response(jsonEncode(formDef), 200);
      }
      if (path.contains('/cases/')) {
        return http.Response(jsonEncode({'cases': [], 'items': []}), 200);
      }
      return http.Response('{}', 200);
    });
  }

  Finder fieldByKey(String key) => find.byWidgetPredicate(
        (w) => w is DynamicControlFactory && w.fieldDef.fieldKey == key,
      );

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    ApiService.clientForTesting = buildMockClient();
  });

  tearDown(() {
    ApiService.clientForTesting = null;
  });

  testWidgets('officer fields show in Registration Info, no separate tab',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: 'Murder',
          moduleKey: 'murder',
          sectionsInDisplayOrder: false,
          showSectionNumbers: true,
          sectionTabs: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // All three on the first tab, without switching tabs
    expect(fieldByKey('cr_number').hitTestable(), findsOneWidget);
    expect(fieldByKey('io_name').hitTestable(), findsOneWidget);
    expect(fieldByKey('registered_by_name').hitTestable(), findsOneWidget);

    // CR Number first, then IO Name, then Registered By, one row each
    final crY = tester.getTopLeft(fieldByKey('cr_number')).dy;
    final ioY = tester.getTopLeft(fieldByKey('io_name')).dy;
    final regY = tester.getTopLeft(fieldByKey('registered_by_name')).dy;
    expect(ioY, greaterThan(crY));
    expect(regY, greaterThan(ioY));
    // Each name has its designation beside it
    expect(tester.getTopLeft(fieldByKey('io_designation')).dy, ioY);
    expect(tester.getTopLeft(fieldByKey('registered_by_designation')).dy, regY);

    expect(find.textContaining('Investigating Officer'), findsNothing);
    expect(find.textContaining('IO / Registered By'), findsNothing);
  });
}
