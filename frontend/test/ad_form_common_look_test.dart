// test/ad_form_common_look_test.dart
// The A.D. form looks like the Common Form: section cards with four fields
// per line (DynamicFormScreen.sectionColumns = 4 on the A.D. hub) and the
// Deceased Person list as compact person cards (migration 0250: card_columns,
// a Known | Unknown switch, ticks paired with their dates, headings).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:khakhi_diary/modules/form_iv/providers/form_iv_provider.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/services/api_service.dart';
import 'package:khakhi_diary/services/case_service.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_form_screen.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_repeating_group_widget.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_section_builder.dart';

DynamicFieldDef _f(int id, String key, String label, String type,
        {String? parent,
        String? dep,
        String? depVal,
        Map<String, dynamic>? cfg}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      parentFieldKey: parent,
      dependsOnFieldKey: dep,
      dependsOnValue: depVal,
      fieldConfig: cfg,
    );

const _id = 'ad_deceased_identity';
DynamicFieldDef _k(int id, String key, String label, String type,
        {String? dep, String? depVal, Map<String, dynamic>? cfg}) =>
    _f(id, key, label, type,
        parent: 'ad_persons', dep: dep, depVal: depVal, cfg: cfg);

final _kids = [
  _k(100, _id, 'Identity', 'radio', cfg: {'heading': 'Deceased Details'}),
  _k(111, 'ad_deceased_name', 'Name', 'text', dep: _id, depVal: 'Known'),
  _k(112, 'ad_deceased_age', 'Age', 'number', dep: _id, depVal: 'Known'),
  _k(114, 'ad_deceased_occupation', 'Occupation', 'text',
      dep: _id, depVal: 'Known'),
  _k(117, 'ad_deceased_religion', 'Religion', 'text',
      dep: _id, depVal: 'Known'),
  _k(220, 'ad_unknown_skin_colour', 'Skin Colour', 'text',
      dep: _id, depVal: 'Unknown'),
  _k(400, 'ad_postmortem', 'PM', 'checkbox',
      cfg: {'heading': 'Post Mortem', 'pairs_with': 'ad_postmortem_date'}),
  _k(410, 'ad_postmortem_date', 'PM Date', 'date', dep: 'ad_postmortem'),
  _k(700, 'ad_cause_of_death', 'Cause of Death', 'text',
      cfg: {'heading': 'Cause of Death'}),
];

final _list = _f(99, 'ad_persons', 'Deceased Person', 'repeating_group', cfg: {
  'card': 'Deceased & Inquiry Details',
  'start_with_one_row': true,
  'card_columns': 4,
  'header_switch': {
    'field': _id,
    'options': ['Known', 'Unknown'],
  },
});

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

double _boxTop(WidgetTester tester, String label) => tester
    .getTopLeft(find
        .ancestor(of: find.text(label), matching: find.byType(Column))
        .first)
    .dy;

void main() {
  test('section cards keep two per line unless a form asks for more', () {
    const plain = DynamicFormScreen(moduleLabel: 'N.C.', moduleKey: 'nc');
    expect(plain.sectionColumns, 2);
    const ad = DynamicFormScreen(
        moduleLabel: 'A.D.', moduleKey: 'ad', sectionColumns: 4);
    expect(ad.sectionColumns, 4);
  });

  testWidgets(
      'AD Registration: AD No., IO Name and IO Designation share a line',
      (tester) async {
    _wide(tester);
    final fields = [
      _f(10, 'case_number', 'AD No.', 'text'),
      _f(30, 'ad_io_name', 'IO Name', 'text'),
      _f(40, 'ad_io_designation', 'IO Designation', 'text'),
    ];
    final controllers = {
      for (final f in fields) f.fieldKey: TextEditingController(),
    };
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicSectionCard(
            title: 'AD Registration Info and Year',
            icon: Icons.assignment,
            fields: fields,
            controllers: controllers,
            values: const {},
            onValueChanged: (_, __) {},
            columns: 4,
          ),
        ),
      ),
    ));
    await tester.pump();

    final y = tester.getTopLeft(find.text('AD No.', findRichText: true)).dy;
    expect(tester.getTopLeft(find.text('IO Name')).dy, y);
    expect(tester.getTopLeft(find.text('IO Designation')).dy, y);
    // Each box is a quarter of the card, not half
    final w = tester.getSize(find.byType(TextFormField).first).width;
    expect(w, lessThan(1400 / 3));
  });

  testWidgets(
      'Deceased Person is a compact card: switch, headings, paired tick',
      (tester) async {
    _wide(tester);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicRepeatingGroupWidget(
            fieldDef: _list,
            childFields: _kids,
            value: null,
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Known | Unknown is a switch in the card's heading, not radio cards
    expect(find.byKey(const ValueKey('card_switch_0')), findsOneWidget);
    expect(find.text('Identity'), findsNothing);
    // Four Known fields on one line
    final y = _boxTop(tester, 'Name');
    for (final l in ['Age', 'Occupation', 'Religion']) {
      expect(_boxTop(tester, l), y, reason: l);
    }
    // A heading above PM; none repeating the Cause of Death label
    expect(find.byKey(const ValueKey('card_heading_0_ad_postmortem')),
        findsOneWidget);
    expect(find.text('Post Mortem'), findsOneWidget);
    expect(find.byKey(const ValueKey('card_heading_0_ad_cause_of_death')),
        findsNothing);
    expect(find.text('Cause of Death'), findsOneWidget);
    // The heading of the identity (the switch) is not drawn
    expect(find.text('Deceased Details'), findsNothing);
    // PM and its date are one tile
    expect(find.byKey(const ValueKey('card_check_0_ad_postmortem')),
        findsOneWidget);
    expect(find.text('PM Date'), findsNothing);
  });

  Future<void> pumpCard(WidgetTester tester, {required bool dense}) async {
    _wide(tester);
    const designation = DynamicFieldDef(
      fieldDefId: 40,
      fieldKey: 'ad_io_designation',
      fieldLabel: 'IO Designation',
      fieldSource: 'custom',
      fieldType: 'dropdown',
      isRequired: false,
      displayOrder: 40,
      options: ['PI', 'API', 'PSI'],
    );
    final fields = [_f(10, 'case_number', 'AD No.', 'text'), designation];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicSectionCard(
            title: 'AD Registration Info and Year',
            icon: Icons.assignment,
            fields: fields,
            controllers: {
              for (final f in fields) f.fieldKey: TextEditingController(),
            },
            values: const {},
            onValueChanged: (_, __) {},
            columns: 4,
            dense: dense,
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('compact section boxes are shorter than the full-size ones',
      (tester) async {
    await pumpCard(tester, dense: false);
    final full = tester.getSize(find.byType(TextFormField).first).height;
    await pumpCard(tester, dense: true);
    final compact = tester.getSize(find.byType(TextFormField).first).height;
    expect(compact, lessThan(full));
  });

  testWidgets(
      'AD No., IO Name (officer picker) and IO Designation boxes are '
      'level and equally high', (tester) async {
    _wide(tester);
    final fields = [
      _f(10, 'case_number', 'AD No.', 'text'),
      _f(30, 'ad_io_name', 'IO Name', 'text'),
      const DynamicFieldDef(
        fieldDefId: 40,
        fieldKey: 'ad_io_designation',
        fieldLabel: 'IO Designation',
        fieldSource: 'custom',
        fieldType: 'dropdown',
        isRequired: false,
        displayOrder: 40,
        options: ['PI', 'API', 'PSI'],
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicSectionCard(
            title: 'AD Registration Info and Year',
            icon: Icons.assignment,
            fields: fields,
            controllers: {
              for (final f in fields) f.fieldKey: TextEditingController(),
            },
            values: const {},
            onValueChanged: (_, __) {},
            columns: 4,
            dense: true,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final boxes = [
      for (final e in find.byType(InputDecorator).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    expect(boxes.length, 3);
    for (final r in boxes) {
      expect(r.top, boxes.first.top);
      expect(r.height, boxes.first.height);
    }
  });

  group('Year ends its line (field_config line_end)', () {
    final fields = [
      _f(10, 'case_number', 'AD No.', 'text'),
      _f(20, 'ad_year', 'Year', 'text',
          dep: 'case_number', cfg: {'line_end': true}),
      _f(30, 'ad_io_name', 'IO Name', 'text'),
      _f(40, 'ad_io_designation', 'IO Designation', 'text'),
    ];
    Future<void> pump(WidgetTester tester, String adNo) async {
      _wide(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DynamicSectionCard(
              title: 'AD Registration Info and Year',
              icon: Icons.assignment,
              fields: fields,
              controllers: {
                for (final f in fields)
                  f.fieldKey: TextEditingController(
                      text: f.fieldKey == 'case_number' ? adNo : ''),
              },
              values: {'case_number': adNo},
              onValueChanged: (_, __) {},
              columns: 4,
              dense: true,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Offset at(WidgetTester tester, String label) =>
        tester.getTopLeft(find.text(label, findRichText: true));

    testWidgets('no AD No.: AD No., IO Name, IO Designation on one line',
        (tester) async {
      await pump(tester, '');
      expect(find.text('Year', findRichText: true), findsNothing);
      expect(at(tester, 'IO Name').dy, at(tester, 'AD No.').dy);
      expect(at(tester, 'IO Designation').dy, at(tester, 'AD No.').dy);
    });

    testWidgets('AD No. typed: AD No. | Year, then IO Name | IO Designation',
        (tester) async {
      await pump(tester, '78');
      expect(at(tester, 'Year').dy, at(tester, 'AD No.').dy);
      expect(at(tester, 'IO Name').dy, greaterThan(at(tester, 'AD No.').dy));
      expect(at(tester, 'IO Designation').dy, at(tester, 'IO Name').dy);
      // Two to a line, in the same columns
      expect(at(tester, 'IO Name').dx, at(tester, 'AD No.').dx);
      expect(at(tester, 'IO Designation').dx, at(tester, 'Year').dx);
    });
  });

  testWidgets(
      'Post Mortem line: PM tile, Preserve and Cause of Death end level',
      (tester) async {
    _wide(tester);
    DynamicFieldDef opt(int id, String key, String label, String type) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'ad_persons',
          options: const ['Viscera', 'Blood', 'Other'],
        );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicRepeatingGroupWidget(
            fieldDef: _list,
            childFields: [
              _k(400, 'ad_postmortem', 'PM', 'checkbox',
                  cfg: {'pairs_with': 'ad_postmortem_date'}),
              _k(410, 'ad_postmortem_date', 'PM Date', 'date',
                  dep: 'ad_postmortem'),
              opt(500, 'ad_preserve', 'Preserve', 'multi_select'),
              opt(700, 'ad_cause_of_death', 'Cause of Death', 'dropdown'),
            ],
            value: const [
              {_id: 'Known'},
            ],
            onChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final boxes = [
      for (final e in find.byType(InputDecorator).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    final tile = tester
        .getRect(find.byKey(const ValueKey('card_check_0_ad_postmortem')));
    // The tile spans label + box; the two boxes end where it ends
    // (within 1.5: a plain text line vs a text field's line in the test
    // font)
    for (final r in boxes) {
      expect(r.top, boxes.first.top);
      expect(r.bottom, closeTo(boxes.first.bottom, 1.5));
    }
    expect(tile.top, lessThan(boxes.first.top));
    expect(
        tester
            .getRect(find
                .ancestor(
                    of: find
                        .byKey(const ValueKey('card_check_0_ad_postmortem')),
                    matching: find.byType(SizedBox))
                .first)
            .bottom,
        closeTo(boxes.first.bottom, 1.5));
  });

  testWidgets('a dropdown hint is small text, not the default 16',
      (tester) async {
    await pumpCard(tester, dense: true);
    final hint = tester.widget<Text>(find.text('Select IO Designation'));
    expect(hint.style?.fontSize, 12);
  });

  testWidgets(
      'A.D. sections are folder tabs with Previous / Next, like the '
      'Common Form', (tester) async {
    ApiService().setAuthToken('test-token');
    CaseService().clearCache();
    addTearDown(() => ApiService.clientForTesting = null);
    ApiService.clientForTesting = MockClient((req) async {
      if (req.url.path.contains('/form-definition/')) {
        return http.Response(_adDefinition, 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    _wide(tester);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FormIVProvider()),
      ],
      child: const MaterialApp(
        home: DynamicFormScreen(
          moduleLabel: 'Suicide',
          moduleKey: 'ad',
          sectionsInDisplayOrder: true,
          showSectionNumbers: false,
          sectionColumns: 4,
          compactSectionFields: true,
          sectionTabs: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Three steps on top, like FIR / Investigation / Charge Sheet; the
    // first is Registration Info, and its section is the tab under it
    expect(find.text('Investigation'), findsOneWidget);
    expect(find.text('Charge Sheet'), findsOneWidget);
    expect(find.text('Registration Info'), findsNWidgets(2));
    // One section at a time; no card header of its own
    expect(find.text('AD No.', findRichText: true), findsOneWidget);
    expect(find.text('AD Registration Info and Year'), findsNothing);
    expect(find.text('Name', findRichText: true).hitTestable(), findsNothing);

    // Next: step 2 Investigation, the Deceased & Inquiry Details tab
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Deceased Details'), findsOneWidget);
    expect(find.text('Name', findRichText: true).hitTestable(), findsOneWidget);
    expect(find.text('AD No.', findRichText: true).hitTestable(), findsNothing);

    // Next: step 3 Charge Sheet, with AD Summary and AD Scrutiny tabs
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('AD Summary'), findsOneWidget);
    expect(find.text('AD Scrutiny'), findsOneWidget);
    expect(find.text('AD Summary Sent', findRichText: true).hitTestable(),
        findsOneWidget);
  });

  group('Investigation tabs (field_config tab + part_of views)', () {
    final pmTab = {'tab': 'Post Mortem'};
    final kids = [
      _k(100, _id, 'Identity', 'radio'),
      _k(111, 'ad_deceased_name', 'Name', 'text', dep: _id, depVal: 'Known'),
      _k(400, 'ad_postmortem', 'PM', 'checkbox',
          cfg: {...pmTab, 'heading': 'Post Mortem'}),
      _k(700, 'ad_cause_of_death', 'Cause of Death', 'text', cfg: pmTab),
    ];
    final view = _f(401, 'ad_pm_tab', 'Post Mortem', 'repeating_group', cfg: {
      'layout': 'part_of',
      'source': 'ad_persons',
      'part': 'Post Mortem',
      'title_field': 'ad_deceased_name',
    });
    final all = [_list, view, ...kids];

    Future<Map<String, dynamic>> pumpField(WidgetTester tester,
        DynamicFieldDef f, Map<String, dynamic> values) async {
      final changed = <String, dynamic>{};
      _wide(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DynamicControlFactory(
              fieldDef: f,
              value: values[f.fieldKey],
              allFields: all,
              formValues: values,
              onChanged: (v) => changed[f.fieldKey] = v,
              onMultiFieldChanged: changed.addAll,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return changed;
    }

    final values = <String, dynamic>{
      'ad_persons': [
        {_id: 'Known', 'ad_deceased_name': 'Ramesh Patil'},
      ],
    };

    testWidgets('the list tab leaves out the Post Mortem fields',
        (tester) async {
      await pumpField(tester, _list, values);
      expect(find.text('Name', findRichText: true), findsOneWidget);
      expect(find.text('Cause of Death', findRichText: true), findsNothing);
      expect(find.byKey(const ValueKey('card_switch_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('cards_add')), findsOneWidget);
    });

    testWidgets('the Post Mortem tab: each person, only its fields, no Add',
        (tester) async {
      final changed = await pumpField(tester, view, values);
      expect(find.text('Deceased Person · Ramesh Patil'), findsOneWidget);
      expect(find.text('Cause of Death', findRichText: true), findsOneWidget);
      expect(find.text('Name', findRichText: true), findsNothing);
      expect(find.byKey(const ValueKey('card_switch_0')), findsNothing);
      expect(find.byKey(const ValueKey('cards_add')), findsNothing);
      expect(find.byKey(const ValueKey('cards_remove_0')), findsNothing);
      // No heading repeating the tab's name
      expect(find.byKey(const ValueKey('card_heading_0_ad_postmortem')),
          findsNothing);

      // An answer here is saved on the person's row of the list
      await tester.enterText(find.byType(TextFormField).first, 'Hanging');
      await tester.pump();
      final rows = changed['ad_persons'] as List;
      expect(rows.single['ad_cause_of_death'], 'Hanging');
      expect(rows.single['ad_deceased_name'], 'Ramesh Patil');
    });

    testWidgets(
        'a view with its own card_columns: all Post Mortem fields on one line',
        (tester) async {
      final pm = [
        _k(400, 'ad_postmortem', 'PM', 'checkbox', cfg: pmTab),
        _k(402, 'ad_pm_report', 'PM Report Received', 'checkbox', cfg: pmTab),
        _k(600, 'ad_preserve', 'Preserve', 'text', cfg: pmTab),
        _k(610, 'ad_preserve_other', 'Other Preserve', 'text',
            dep: 'ad_preserve', depVal: 'Other', cfg: pmTab),
        _k(700, 'ad_cause_of_death', 'Cause of Death', 'text', cfg: pmTab),
        _k(710, 'ad_cause_of_death_other', 'Other Cause', 'text',
            dep: 'ad_cause_of_death', depVal: 'Other', cfg: pmTab),
      ];
      final sixPerLine = _f(401, 'ad_pm_tab', 'Post Mortem', 'repeating_group',
          cfg: {...view.fieldConfig!, 'card_columns': 6});
      _wide(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1040,
            child: SingleChildScrollView(
              child: DynamicControlFactory(
                fieldDef: sixPerLine,
                value: null,
                allFields: [_list, sixPerLine, ...kids.take(2), ...pm],
                formValues: const {
                  'ad_persons': [
                    {
                      _id: 'Known',
                      'ad_deceased_name': 'Ramesh Patil',
                      'ad_preserve': 'Other',
                      'ad_cause_of_death': 'Other',
                    },
                  ],
                },
                onChanged: (_) {},
                onMultiFieldChanged: (_) {},
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // One line: the six labels left to right, all within one row's
      // height (a tick box's label is inside its box, the others above)
      final at = [
        for (final label in [
          'PM',
          'PM Report Received',
          'Preserve',
          'Other Preserve',
          'Cause of Death',
          'Other Cause',
        ])
          tester.getTopLeft(find.text(label, findRichText: true)),
      ];
      for (var i = 1; i < at.length; i++) {
        expect(at[i].dx, greaterThan(at[i - 1].dx), reason: 'column $i');
        expect(at[i].dy, closeTo(at[0].dy, 40), reason: 'row of $i');
      }
    });
  });
}

const _adDefinition = '''{
  "category_id": 40,
  "category_name": "Suicide",
  "sections": [
    {"section_key": "reg", "section_title": "AD Registration Info and Year", "display_order": 1},
    {"section_key": "sum", "section_title": "AD Summary", "display_order": 2}
  ],
  "fields": [
    {"field_key": "case_number", "field_label": "AD No.", "field_type": "text",
     "section": "AD Registration Info and Year", "display_order": 10},
    {"field_key": "ad_io_name", "field_label": "IO Name", "field_type": "text",
     "section": "AD Registration Info and Year", "display_order": 30},
    {"field_key": "ad_deceased_name", "field_label": "Name", "field_type": "text",
     "section": "Deceased & Inquiry Details", "display_order": 100},
    {"field_key": "ad_summary_sent", "field_label": "AD Summary Sent", "field_type": "checkbox",
     "section": "AD Summary", "display_order": 900},
    {"field_key": "ad_sdm_sent", "field_label": "SDM/ACP Sent", "field_type": "checkbox",
     "section": "AD Scrutiny", "display_order": 1000}
  ]
}''';
