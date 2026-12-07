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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MockClient buildMockClient() {
    final formDef = {
      'category_id': 1,
      'category_name': 'Murder',
      'sections': ['Crime Registration Info', 'Evidence'],
      'fields': [
        {
          'field_def_id': 1,
          'field_key': 'fir_no',
          'field_label': 'FIR No.',
          'field_source': 'custom',
          'field_type': 'text',
          'is_required': true,
          'display_order': 1,
          'section': 'Crime Registration Info',
        },
        {
          'field_def_id': 2,
          'field_key': 'contact_mobile',
          'field_label': 'Mobile',
          'field_source': 'custom',
          'field_type': 'mobile',
          'is_required': false,
          'display_order': 2,
          'section': 'Crime Registration Info',
        },
        {
          'field_def_id': 3,
          'field_key': 'evidence_note',
          'field_label': 'Evidence Note',
          'field_source': 'custom',
          'field_type': 'text',
          'is_required': false,
          'display_order': 3,
          'section': 'Evidence',
        },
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

  Widget buildSubject({String moduleLabel = 'Murder'}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: moduleLabel,
          moduleKey: 'murder',
          sectionsInDisplayOrder: false,
          showSectionNumbers: true,
          sectionTabs: true,
        ),
      ),
    );
  }

  Finder fieldByKey(String key) => find.byWidgetPredicate(
        (w) => w is DynamicControlFactory && w.fieldDef.fieldKey == key,
      );

  EditableText? focusedEditableText(WidgetTester tester) {
    for (final w
        in tester.widgetList<EditableText>(find.byType(EditableText))) {
      if (w.focusNode.hasFocus) return w;
    }
    return null;
  }

  setUp(() {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    ApiService.clientForTesting = buildMockClient();
  });

  tearDown(() {
    ApiService.clientForTesting = null;
  });

  testWidgets(
    'submit on later step jumps back to missing required field and focuses it',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      // Step 1 shows FIR No. and Mobile.
      expect(fieldByKey('fir_no').hitTestable(), findsOneWidget);
      expect(fieldByKey('evidence_note').hitTestable(), findsNothing);

      // Navigate to Step 2 where FIR No. is no longer visible.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(fieldByKey('evidence_note').hitTestable(), findsOneWidget);
      expect(fieldByKey('fir_no').hitTestable(), findsNothing);

      // Submit from Step 2 with required FIR No. left empty.
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      // Automatically jumped back to Step 1 and revealed/focused FIR No.
      expect(fieldByKey('fir_no').hitTestable(), findsOneWidget);
      expect(fieldByKey('evidence_note').hitTestable(), findsNothing);
      expect(find.text('FIR No. is required'), findsWidgets);

      final firEditable = tester.widget<EditableText>(
        find.descendant(
          of: fieldByKey('fir_no'),
          matching: find.byType(EditableText),
        ),
      );
      expect(firEditable.focusNode.hasFocus, isTrue);
    },
  );

  testWidgets(
    'submit jumps to non-empty format validation error on earlier step and focuses it',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      // Fill required FIR No. but put invalid 3-digit Mobile on Step 1.
      await tester.enterText(
        find.descendant(
          of: fieldByKey('fir_no'),
          matching: find.byType(TextFormField),
        ),
        '12/2026',
      );
      await tester.enterText(
        find.descendant(
          of: fieldByKey('contact_mobile'),
          matching: find.byType(TextFormField),
        ),
        '123',
      );

      // Move to Step 2 and submit.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(fieldByKey('contact_mobile').hitTestable(), findsNothing);

      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      // Jumped back to Step 1 and focused the invalid Mobile field.
      expect(fieldByKey('contact_mobile').hitTestable(), findsOneWidget);
      expect(find.text('Mobile must be exactly 10 digits'), findsWidgets);

      final focused = focusedEditableText(tester);
      expect(focused, isNotNull);
      expect(focused!.controller.text, '123');
    },
  );

  testWidgets(
    'phone layout hides module code badge, fills card width, uses 44dp buttons, and jumps via section sheet',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      // Internal module code pill is hidden on phones.
      expect(find.text('MURDER'), findsNothing);

      // Card stretches nearly full width (only outer 10px padding each side).
      final cardWidth = tester
          .getSize(
            find
                .ancestor(
                  of: fieldByKey('fir_no'),
                  matching: find.byType(Container),
                )
                .first,
          )
          .width;
      expect(cardWidth, greaterThan(340));

      // Footer Next button meets 44dp minimum touch target height, and quick
      // Submit sits in the top row above Next so it cannot sit between Back and Next.
      final nextBtn = find.ancestor(
        of: find.text('Next'),
        matching: find.byType(ElevatedButton),
      );
      expect(tester.getSize(nextBtn).height, greaterThanOrEqualTo(44));
      final submitTop = tester.getTopLeft(find.text('Submit')).dy;
      final nextTop = tester.getTopLeft(nextBtn).dy;
      expect(submitTop, lessThan(nextTop));

      // Tapping Section progress opens Jump to Section sheet and switches steps.
      await tester.tap(find.text('Section 1 of 2'));
      await tester.pumpAndSettle();
      expect(find.text('Jump to Section'), findsOneWidget);

      await tester.tap(find.text('Evidence').last);
      await tester.pumpAndSettle();
      expect(fieldByKey('evidence_note').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'middle step on phone keeps only Back and Next side-by-side with Submit separated above',
    (tester) async {
      CaseService().clearCache();
      ApiService.clientForTesting = MockClient((request) async {
        if (request.url.path.contains('/form-definition/')) {
          return http.Response(
            jsonEncode({
              'category_id': 1,
              'category_name': 'Murder',
              'sections': [
                'Crime Registration Info',
                'CCTV and CDR Investigation',
                'Evidence',
              ],
              'fields': [
                {
                  'field_def_id': 1,
                  'field_key': 'fir_no',
                  'field_label': 'FIR No.',
                  'field_source': 'custom',
                  'field_type': 'text',
                  'is_required': false,
                  'display_order': 1,
                  'section': 'Crime Registration Info',
                },
                {
                  'field_def_id': 2,
                  'field_key': 'cctv_note',
                  'field_label': 'CCTV Note',
                  'field_source': 'custom',
                  'field_type': 'text',
                  'is_required': false,
                  'display_order': 2,
                  'section': 'CCTV and CDR Investigation',
                },
                {
                  'field_def_id': 3,
                  'field_key': 'evidence_note',
                  'field_label': 'Evidence Note',
                  'field_source': 'custom',
                  'field_type': 'text',
                  'is_required': false,
                  'display_order': 3,
                  'section': 'Evidence',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject(moduleLabel: 'TEST_PHONE_3STEP'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Section 2 of 3'), findsOneWidget);

      final backRect = tester.getRect(
        find.ancestor(
          of: find.text('Back'),
          matching: find.byType(OutlinedButton),
        ),
      );
      final nextRect = tester.getRect(
        find.ancestor(
          of: find.text('Next'),
          matching: find.byType(ElevatedButton),
        ),
      );
      final submitRect = tester.getRect(find.text('Submit'));

      expect(backRect.right, lessThan(nextRect.left));
      expect(submitRect.bottom, lessThan(backRect.top));
      expect(submitRect.bottom, lessThan(nextRect.top));
    },
  );

  testWidgets(
    'phone form stacks fields in a single full-width column with labels above textarea and dropdown',
    (tester) async {
      CaseService().clearCache();
      ApiService.clientForTesting = MockClient((request) async {
        if (request.url.path.contains('/form-definition/')) {
          return http.Response(
            jsonEncode({
              'category_id': 1,
              'category_name': 'TEST_PHONE_1COL',
              'sections': ['Crime Spot'],
              'fields': [
                {
                  'field_def_id': 1,
                  'field_key': 'village',
                  'field_label': 'Village / Town',
                  'field_source': 'custom',
                  'field_type': 'text',
                  'is_required': false,
                  'display_order': 1,
                  'section': 'Crime Spot',
                },
                {
                  'field_def_id': 2,
                  'field_key': 'area',
                  'field_label': 'Area Name',
                  'field_source': 'custom',
                  'field_type': 'text',
                  'is_required': false,
                  'display_order': 2,
                  'section': 'Crime Spot',
                },
                {
                  'field_def_id': 3,
                  'field_key': 'description',
                  'field_label': 'Description',
                  'field_source': 'custom',
                  'field_type': 'textarea',
                  'is_required': false,
                  'display_order': 3,
                  'section': 'Crime Spot',
                },
                {
                  'field_def_id': 4,
                  'field_key': 'from_whom',
                  'field_label': 'From Whom',
                  'field_source': 'custom',
                  'field_type': 'dropdown',
                  'options': ['Complainant', 'Witness'],
                  'is_required': false,
                  'display_order': 4,
                  'section': 'Crime Spot',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject(moduleLabel: 'TEST_PHONE_1COL'));
      await tester.pumpAndSettle();

      // Village / Town and Area Name stack vertically (1 column), full width.
      final villageBox = tester.getRect(
        find.descendant(
          of: fieldByKey('village'),
          matching: find.byType(TextFormField),
        ),
      );
      final areaBox = tester.getRect(
        find.descendant(
          of: fieldByKey('area'),
          matching: find.byType(TextFormField),
        ),
      );
      expect(villageBox.width, greaterThan(310));
      expect(areaBox.width, greaterThan(310));
      expect(villageBox.bottom, lessThan(areaBox.top));

      // Textarea label sits cleanly above its full-width box (not side-by-side).
      final descLabel =
          tester.getRect(find.text('Description', findRichText: true));
      final descBox = tester.getRect(
        find.descendant(
          of: fieldByKey('description'),
          matching: find.byType(TextFormField),
        ),
      );
      expect(descLabel.bottom, lessThanOrEqualTo(descBox.top));
      expect(descBox.width, greaterThan(310));

      // Dropdown stretches full card width on phone.
      final dropdownBox = tester.getRect(
        find.descendant(
          of: fieldByKey('from_whom'),
          matching: find.byType(DropdownButtonFormField<String>),
        ),
      );
      expect(dropdownBox.width, greaterThan(310));
    },
  );

  testWidgets(
    'step tab shows green check tick only when all step details are filled',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      // Advance to Step 2 without filling Step 1 required FIR No.:
      // FIR step must NOT show a green check tick.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsNothing);

      // Go back, fill FIR No., then return to Step 2: now FIR shows check tick.
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: fieldByKey('fir_no'),
          matching: find.byType(TextFormField),
        ),
        '555/2026',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'scrutiny section places the 4 approval cards in a 2x2 grid on phone',
    (tester) async {
      CaseService().clearCache();
      ApiService.clientForTesting = MockClient((request) async {
        if (request.url.path.contains('/form-definition/')) {
          return http.Response(
            jsonEncode({
              'category_id': 1,
              'category_name': 'TEST_SCRUTINY_2COL',
              'sections': ['Scrutiny'],
              'fields': [
                {
                  'field_def_id': 1,
                  'field_key': 'sdpo_acp_send_date',
                  'field_label': 'SDPO Send Date',
                  'field_source': 'custom',
                  'field_type': 'date',
                  'is_required': false,
                  'display_order': 1,
                  'section': 'Scrutiny',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildSubject(moduleLabel: 'TEST_SCRUTINY_2COL'),
      );
      await tester.pumpAndSettle();

      final c1 = tester.getRect(find.text('SDPO / ACP Approval'));
      final c2 = tester.getRect(find.text('Addl. SP / DCP Approval'));
      final c3 = tester.getRect(find.text('Addl. CP Approval'));
      final c4 = tester.getRect(find.text('APP Scrutiny'));

      expect(c1.right, lessThan(c2.left));
      expect((c1.top - c2.top).abs(), lessThan(2.0));
      expect(c3.right, lessThan(c4.left));
      expect((c3.top - c4.top).abs(), lessThan(2.0));
      expect(c3.top, greaterThan(c1.bottom));
      final gridBox =
          tester.getRect(find.byKey(const ValueKey('sec_Scrutiny')));
      expect(gridBox.height, lessThan(360));
      final gridBox = tester.getRect(find.byKey(const ValueKey('sec_Scrutiny')));
      expect(gridBox.height, lessThan(360));
    },
  );
}
