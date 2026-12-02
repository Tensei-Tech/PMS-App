// test/injured_persons_header_tick_test.dart
// Attempt to Murder injured persons (migration 0254): one compact card per
// person, five fields per line, and "Same as complainant" (field_config
// header_tick) in a card heading, on one card only; ticking copies the
// complainant into that card, read-only until it is unticked.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_repeating_group_widget.dart';

const _tick = 'atm_same_as_complainant';
const _parts = ['name', 'age', 'occupation', 'mobile', 'pan', 'religion'];

DynamicFieldDef _kid(int id, String key, String label, String type) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      parentFieldKey: 'atm_injured_persons',
    );

final _kids = [
  _kid(1, _tick, 'Same as complainant', 'checkbox'),
  _kid(2, 'atm_injured_name', 'Name', 'text'),
  _kid(3, 'atm_injured_age', 'Age', 'number'),
  _kid(4, 'atm_injured_occupation', 'Occupation', 'text'),
  _kid(5, 'atm_injured_mobile', 'Mobile', 'text'),
  _kid(6, 'atm_injured_pan', 'PAN', 'text'),
  _kid(7, 'atm_injured_religion', 'Religion', 'text'),
];

final _list = DynamicFieldDef(
  fieldDefId: 900,
  fieldKey: 'atm_injured_persons',
  fieldLabel: 'Injured Persons',
  fieldSource: 'custom',
  fieldType: 'repeating_group',
  isRequired: false,
  displayOrder: 2004,
  fieldConfig: {
    'card_columns': 5,
    'start_with_one_row': true,
    'header_tick': {
      'field': _tick,
      'copy': {for (final p in _parts) 'atm_injured_$p': 'complainant_$p'},
    },
  },
);

const _complainant = {
  'complainant_name': 'Vijay Patil',
  'complainant_age': '40',
  'complainant_occupation': 'Shopkeeper',
  'complainant_mobile': '9876543210',
  'complainant_pan': 'ABCDE9999Z',
  'complainant_religion': 'Hindu',
};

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
            formValues: _complainant,
            onChanged: (rows) => latest = rows,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder box(String label) => find
      .ancestor(
          of: find.text(label, findRichText: true),
          matching: find.byType(Column))
      .first;

  testWidgets('the tick is in the heading, not a field; five fields a line',
      (tester) async {
    await pump(tester, null);
    expect(find.byKey(const ValueKey('card_tick_0')), findsOneWidget);
    expect(find.text('Same as complainant'), findsOneWidget);
    final y = tester.getTopLeft(box('Name')).dy;
    for (final l in ['Age', 'Occupation', 'Mobile', 'PAN']) {
      expect(tester.getTopLeft(box(l)).dy, y, reason: l);
    }
    // The sixth field starts the next line
    expect(tester.getTopLeft(box('Religion')).dy, greaterThan(y));
  });

  testWidgets('ticking copies the complainant in, read-only', (tester) async {
    await pump(tester, null);
    await tester.tap(find.byKey(const ValueKey('card_tick_0')));
    await tester.pumpAndSettle();
    final row = latest.single;
    expect(row[_tick], true);
    expect(row['atm_injured_name'], 'Vijay Patil');
    expect(row['atm_injured_pan'], 'ABCDE9999Z');
    final name = tester.widget<TextField>(find
        .descendant(of: box('Name'), matching: find.byType(TextField))
        .first);
    expect(name.controller!.text, 'Vijay Patil');
    expect(name.readOnly, isTrue);

    // Unticked: the boxes can be typed in again, the copy stays
    await tester.tap(find.byKey(const ValueKey('card_tick_0')));
    await tester.pumpAndSettle();
    final again = tester.widget<TextField>(find
        .descendant(of: box('Name'), matching: find.byType(TextField))
        .first);
    expect(again.readOnly, isFalse);
    expect(latest.single['atm_injured_name'], 'Vijay Patil');
  });

  testWidgets('once one card has the tick, the other cards do not offer it',
      (tester) async {
    await pump(tester, [
      {_tick: 'Yes', 'atm_injured_name': 'Vijay Patil'},
      {'atm_injured_name': 'Ravi More'},
    ]);
    expect(find.byKey(const ValueKey('card_tick_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('card_tick_1')), findsNothing);
    expect(find.text('Same as complainant'), findsOneWidget);
  });

  testWidgets('with no card ticked, every card offers the tick',
      (tester) async {
    await pump(tester, [
      {'atm_injured_name': 'Vijay Patil'},
      {'atm_injured_name': 'Ravi More'},
    ]);
    expect(find.byKey(const ValueKey('card_tick_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('card_tick_1')), findsOneWidget);
  });
}
