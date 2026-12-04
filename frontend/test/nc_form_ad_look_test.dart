// test/nc_form_ad_look_test.dart
// The N.C. form looks like the A.D. form: its sections are folder tabs with
// Previous / Next, and NC No., Act and Section and Registered Date together
// make the Registration Info step (DynamicFormScreen.registrationTabs = 3).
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

void main() {
  testWidgets(
      'N.C. sections are folder tabs; the first three are Registration Info',
      (tester) async {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    addTearDown(() => ApiService.clientForTesting = null);
    ApiService.clientForTesting = MockClient((req) async {
      if (req.url.path.contains('/form-definition/')) {
        return http.Response(_ncDefinition, 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: 'N.C.',
          moduleKey: 'nc',
          sectionsInDisplayOrder: true,
          showSectionNumbers: false,
          sectionColumns: 4,
          compactSectionFields: true,
          sectionTabs: true,
          registrationTabs: 3,
          keepFieldColumnWidth: true,
          sectionColumnsFor: {
            'Crime Spot': 2,
            'Investigation Officer': 3,
            'Registered By': 3,
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Steps on top, Registration Info first, with its three tabs
    expect(find.text('Registration Info'), findsWidgets);
    expect(find.text('Investigation'), findsOneWidget);
    expect(find.text('NC No.'), findsWidgets);
    expect(find.text('Act and Section'), findsOneWidget);
    expect(find.text('Registered Date'), findsOneWidget);
    // One section at a time, as tabs, not stacked cards: only NC No.'s box
    expect(find.byType(EditableText).hitTestable(), findsOneWidget);
    expect(find.text('Complainant Name', findRichText: true).hitTestable(),
        findsNothing);
    // A short box: NC No. is one column of four, not the whole card width
    final box = tester.getSize(find.byType(TextFormField).hitTestable()).width;
    expect(box, lessThan(1400 / 3));
    expect(box, greaterThan(150));

    // Next walks the Registration Info tabs, then step 2 (Complainant)
    expect(find.text('Section 1 of 4'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    // Registered Date: a short date box too, like NC No.
    expect(find.text('Section 3 of 4'), findsOneWidget);
    final date = tester.getSize(find.byType(TextFormField).hitTestable()).width;
    expect(date, lessThan(1400 / 3));
    expect(date, greaterThan(150));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    // (The label drops the section's own name: "Complainant Name" reads "Name")
    expect(find.text('Section 4 of 4'), findsOneWidget);
    expect(find.text('Complainant').hitTestable(), findsOneWidget);
    expect(find.text('Name', findRichText: true).hitTestable(), findsOneWidget);
    expect(find.byType(EditableText).hitTestable(), findsOneWidget);
  });

  testWidgets(
      'N.C. Crime Spot: two per line, Village | Area, then Address | '
      'Occurrence Date & Time', (tester) async {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    addTearDown(() => ApiService.clientForTesting = null);
    ApiService.clientForTesting = MockClient((req) async {
      if (req.url.path.contains('/form-definition/')) {
        return http.Response(_crimeSpotDefinition, 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          // Its own category: the form definition is cached per category
          categoryId: 'TEST_NC_CRIME_SPOT',
          moduleLabel: 'N.C.',
          moduleKey: 'nc',
          sectionsInDisplayOrder: true,
          showSectionNumbers: false,
          sectionColumns: 4,
          compactSectionFields: true,
          sectionTabs: true,
          registrationTabs: 3,
          keepFieldColumnWidth: true,
          sectionColumnsFor: {
            'Crime Spot': 2,
            'Investigation Officer': 3,
            'Registered By': 3,
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Where each field's label starts (the box sits right under it)
    Offset at(String label) =>
        tester.getTopLeft(find.text(label, findRichText: true).first);
    final village = at('Village / Town');
    final area = at('Area Name');
    final address = at('Address');
    final occurrence = at('Occurrence Date & Time');
    // Two lines of two: Village | Area, then Address | Occurrence
    expect(area.dy, village.dy);
    expect(occurrence.dy, address.dy);
    expect(address.dy, greaterThan(village.dy));
    // Columns line up, the second one about halfway across (not a quarter)
    expect(address.dx, closeTo(village.dx, 1));
    expect(occurrence.dx, closeTo(area.dx, 1));
    expect(area.dx - village.dx, greaterThan(1400 / 3));
  });

  testWidgets(
      'N.C. Investigation Officer and Registered By: three per line, '
      'same left edges, full labels', (tester) async {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    addTearDown(() => ApiService.clientForTesting = null);
    ApiService.clientForTesting = MockClient((req) async {
      if (req.url.path.contains('/form-definition/')) {
        return http.Response(_officersDefinition, 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          // Its own category: the form definition is cached per category
          categoryId: 'TEST_NC_OFFICERS',
          moduleLabel: 'N.C.',
          moduleKey: 'nc',
          sectionsInDisplayOrder: true,
          showSectionNumbers: false,
          sectionColumns: 4,
          compactSectionFields: true,
          sectionTabs: true,
          registrationTabs: 3,
          keepFieldColumnWidth: true,
          sectionColumnsFor: {
            'Crime Spot': 2,
            'Investigation Officer': 3,
            'Registered By': 3,
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    Offset at(String label) => tester
        .getTopLeft(find.text(label, findRichText: true).hitTestable().first);

    // Investigation Officer: IO Name | IO Designation | Mobile Number in
    // three columns, not four
    final ioName = at('IO Name');
    final ioDesig = at('IO Designation');
    final ioMobile = at('Mobile Number');
    expect(ioDesig.dy, ioName.dy);
    expect(ioMobile.dy, ioName.dy);
    // Equal steps, each a third of the card: wider than a step of four
    // columns would be (the card's own width, inside the tab panel)
    final step = ioDesig.dx - ioName.dx;
    expect(ioMobile.dx - ioDesig.dx, closeTo(step, 1));
    final card = tester.getSize(find.byType(DynamicFormScreen)).width;
    expect(step, greaterThan(card / 5));

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Registered By: the full label (not "By Name"), the same columns
    expect(find.text('By Name', findRichText: true), findsNothing);
    final regName = at('Registered By Name');
    final regDesig = at('Designation');
    final regMobile = at('Mobile Number');
    expect(regDesig.dy, regName.dy);
    expect(regMobile.dy, regName.dy);
    expect(regName.dx, closeTo(ioName.dx, 1));
    expect(regDesig.dx, closeTo(ioDesig.dx, 1));
    expect(regMobile.dx, closeTo(ioMobile.dx, 1));
  });
}

const _officersDefinition = '''{
  "category_id": 50,
  "category_name": "N.C.",
  "sections": [],
  "fields": [
    {"field_key": "nc_io_name", "field_label": "IO Name", "field_type": "text",
     "section": "Investigation Officer", "display_order": 70},
    {"field_key": "nc_io_designation", "field_label": "IO Designation", "field_type": "dropdown",
     "section": "Investigation Officer", "display_order": 71},
    {"field_key": "nc_io_mobile", "field_label": "Mobile Number", "field_type": "text",
     "section": "Investigation Officer", "display_order": 72},
    {"field_key": "nc_reg_name", "field_label": "Registered By Name", "field_type": "text",
     "section": "Registered By", "display_order": 80},
    {"field_key": "nc_reg_designation", "field_label": "Designation", "field_type": "dropdown",
     "section": "Registered By", "display_order": 81},
    {"field_key": "nc_reg_mobile", "field_label": "Mobile Number", "field_type": "text",
     "section": "Registered By", "display_order": 82}
  ]
}''';

const _crimeSpotDefinition = '''{
  "category_id": 50,
  "category_name": "N.C.",
  "sections": [],
  "fields": [
    {"field_key": "nc_spot_village", "field_label": "Village / Town", "field_type": "text",
     "section": "Crime Spot", "display_order": 40},
    {"field_key": "nc_spot_area", "field_label": "Area Name", "field_type": "text",
     "section": "Crime Spot", "display_order": 41},
    {"field_key": "nc_spot_address", "field_label": "Crime Spot Full Address", "field_type": "textarea",
     "section": "Crime Spot", "display_order": 42},
    {"field_key": "nc_occurrence_at", "field_label": "Occurrence Date & Time", "field_type": "datetime",
     "section": "Crime Spot", "display_order": 43}
  ]
}''';

const _ncDefinition = '''{
  "category_id": 50,
  "category_name": "N.C.",
  "sections": [],
  "fields": [
    {"field_key": "nc_number", "field_label": "NC No.", "field_type": "text",
     "section": "NC No.", "display_order": 1},
    {"field_key": "nc_act_section", "field_label": "Act and Section", "field_type": "text",
     "section": "Act and Section", "display_order": 2},
    {"field_key": "nc_registered_date", "field_label": "Registered Date", "field_type": "date",
     "section": "Registered Date", "display_order": 3},
    {"field_key": "nc_complainant_name", "field_label": "Complainant Name", "field_type": "text",
     "section": "Complainant", "display_order": 20}
  ]
}''';
