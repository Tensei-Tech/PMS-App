// test/deceased_known_unknown_test.dart
// Murder deceased persons (field_config card_columns + header_switch): each
// card has a small Known | Unknown switch in its heading that picks the
// fields shown in that card.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_repeating_group_widget.dart';

DynamicFieldDef _p(int id, String key, String label, String type,
        {String? dep, String? depVal}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      parentFieldKey: 'murder_deceased_persons',
      dependsOnFieldKey: dep,
      dependsOnValue: depVal,
    );

const _id = 'murder_deceased_identity';
final _kids = [
  _p(1, _id, 'Identity', 'radio'),
  _p(2, 'murder_deceased_name', 'Name', 'text', dep: _id, depVal: 'Known'),
  _p(3, 'murder_deceased_pan', 'PAN', 'text', dep: _id, depVal: 'Known'),
  _p(4, 'murder_unknown_height', 'Height', 'text', dep: _id, depVal: 'Unknown'),
  _p(5, 'murder_gazette', 'Gazette', 'checkbox', dep: _id, depVal: 'Unknown'),
];
const _list = DynamicFieldDef(
  fieldDefId: 900,
  fieldKey: 'murder_deceased_persons',
  fieldLabel: 'Deceased Persons',
  fieldSource: 'custom',
  fieldType: 'repeating_group',
  isRequired: false,
  displayOrder: 5,
  fieldConfig: {
    'card_columns': 4,
    'start_with_one_row': true,
    'header_switch': {
      'field': _id,
      'options': ['Known', 'Unknown'],
    },
  },
);

void main() {
  late List<Map<String, dynamic>> latest;

  Future<void> pump(WidgetTester tester, dynamic value) async {
    latest = [];
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicRepeatingGroupWidget(
            fieldDef: _list,
            childFields: _kids,
            value: value,
            onChanged: (rows) => latest = rows,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a new card is Known: switch in the heading, Known fields',
      (tester) async {
    await pump(tester, null);
    expect(find.byKey(const ValueKey('card_switch_0')), findsOneWidget);
    expect(find.text('Deceased Person'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Height'), findsNothing);
    // The identity is the switch, not a field in the card
    expect(find.text('Identity'), findsNothing);
  });

  testWidgets('Unknown shows the Unknown fields and drops Known answers',
      (tester) async {
    await pump(tester, [
      {_id: 'Known', 'murder_deceased_name': 'Ramesh Patil'},
    ]);
    await tester.tap(find.byKey(const ValueKey('card_switch_0_Unknown')));
    await tester.pumpAndSettle();
    expect(find.text('Height'), findsOneWidget);
    expect(find.text('Gazette'), findsOneWidget);
    expect(find.text('Name'), findsNothing);
    expect(latest.single[_id], 'Unknown');
    expect(latest.single.containsKey('murder_deceased_name'), isFalse);
  });

  testWidgets('each card keeps its own identity', (tester) async {
    await pump(tester, [
      {_id: 'Known'},
      {_id: 'Unknown'},
    ]);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Height'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cards_add')));
    await tester.pumpAndSettle();
    expect(latest.length, 3);
    expect(latest.last[_id], 'Known');
  });
}
