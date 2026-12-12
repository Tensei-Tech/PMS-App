// POCSO / Crime Against Women victims: one card per victim, a new victim
// opens and folds the others, blue "Add victim" under the cards.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_repeating_group_widget.dart';
import 'package:khakhi_diary/widgets/dynamic_form/victim_abc_name_field.dart';

DynamicFieldDef _f(int id, String key, String label, String type,
        {String? source, String? parent, Map<String, dynamic>? config}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      section: 'CAW - Victims',
      options: const [],
      optionsSource: source,
      parentFieldKey: parent,
      fieldConfig: config,
    );

final _group = _f(1, 'caw_victims', 'Victims', 'repeating_group', config: {
  'card_columns': 5,
  'start_with_one_row': true,
  'fold_on_add': true,
  'add_label': 'Add victim',
  'title_field': 'caw_victim_name',
  'hide_label': true,
});
final _kids = [
  _f(2, 'caw_victim_name', 'Name', 'dropdown',
      source: '/api/options/caw_victim_names/', parent: 'caw_victims'),
  _f(3, 'caw_victim_caste', 'Caste', 'text', parent: 'caw_victims'),
];

Future<List<List<Map<String, dynamic>>>> _pump(WidgetTester tester,
    {List<Map<String, dynamic>>? value}) async {
  tester.view.physicalSize = const Size(1300, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final changes = <List<Map<String, dynamic>>>[];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: DynamicRepeatingGroupWidget(
          fieldDef: _group,
          childFields: _kids,
          value: value,
          onChanged: changes.add,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return changes;
}

Finder _cell(int i, String key) => find.byKey(ValueKey('card_cell_${i}_$key'));

void main() {
  testWidgets('one victim: open, no remove, blue Add victim below',
      (tester) async {
    await _pump(tester);
    expect(_cell(0, 'caw_victim_caste'), findsOneWidget);
    expect(find.byKey(const ValueKey('cards_remove_0')), findsNothing);
    expect(find.byKey(const ValueKey('cards_add_bottom')), findsOneWidget);
    expect(find.text('Add victim'), findsOneWidget);
  });

  testWidgets('adding a victim folds the first and opens the new one',
      (tester) async {
    final changes = await _pump(tester, value: [
      {'caw_victim_name': 'ABC 1', 'caw_victim_caste': 'TEST'},
    ]);
    await tester.tap(find.byKey(const ValueKey('cards_add_bottom')));
    await tester.pumpAndSettle();

    // New victim takes the next free number
    expect(changes.last.length, 2);
    expect(changes.last[1]['caw_victim_name'], 'ABC 2');

    // First folded to a summary, second open
    expect(_cell(0, 'caw_victim_caste'), findsNothing);
    expect(find.byKey(const ValueKey('card_summary_0')), findsOneWidget);
    expect(find.text('TEST'), findsOneWidget);
    expect(_cell(1, 'caw_victim_caste'), findsOneWidget);

    // Tapping the first opens it and folds the second
    await tester.tap(find.byKey(const ValueKey('card_toggle_0')));
    await tester.pumpAndSettle();
    expect(_cell(0, 'caw_victim_caste'), findsOneWidget);
    expect(_cell(1, 'caw_victim_caste'), findsNothing);
  });

  testWidgets('a name used by the other victim cannot be added again',
      (tester) async {
    await _pump(tester, value: [
      {'caw_victim_name': 'ABC 1'},
      {'caw_victim_name': 'ABC 2'},
    ]);
    // Open the second victim and its name picker
    await tester.tap(find.byKey(const ValueKey('card_toggle_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: _cell(1, 'caw_victim_name'),
        matching: find.byKey(const ValueKey('victim_abc_box'))));
    await tester.pumpAndSettle();

    expect(find.text('Other victim'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('victim_abc_number')), '1');
    await tester.tap(find.byKey(const ValueKey('victim_abc_add')));
    await tester.pumpAndSettle();
    expect(find.text('Already added'), findsOneWidget);
  });

  test('takenVictimNames reads the other rows', () {
    expect(
        takenVictimNames({
          siblingRowsKey: [
            {'caw_victim_name': 'ABC 3'},
            {'caw_victim_name': ''},
          ],
        }, 'caw_victim_name'),
        {'ABC 3'});
  });
}
