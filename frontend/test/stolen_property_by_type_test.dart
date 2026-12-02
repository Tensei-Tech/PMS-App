// test/stolen_property_by_type_test.dart
// Stolen property list with field_config layout 'by_type' (Theft, Robbery /
// Dacoity): items grouped by type, one line per item, the type's own fields.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/theme/app_theme.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_repeating_group_widget.dart';

const _list = DynamicFieldDef(
  fieldDefId: 1,
  fieldKey: 'theft_stolen_props',
  fieldLabel: 'Stolen Property',
  fieldSource: 'custom',
  fieldType: 'repeating_group',
  isRequired: false,
  displayOrder: 2002,
  fieldConfig: {
    'layout': 'by_type',
    'type_field': 'theft_types',
    'untyped_as': 'Other Theft',
  },
);

DynamicFieldDef _child(int id, String key, String label, String type,
        {String? dep,
        String? depVal,
        Map<String, dynamic>? config,
        List<String> options = const []}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: 2002 + id,
      parentFieldKey: 'theft_stolen_props',
      dependsOnFieldKey: dep,
      dependsOnValue: depVal,
      fieldConfig: config,
      options: options,
    );

final _children = [
  _child(10, 'theft_ornament_metal', 'Metal', 'dropdown',
      dep: 'theft_types',
      depVal: 'Precious Metal / Jewellery',
      options: ['Gold', 'Silver', 'Platinum', 'Other']),
  _child(11, 'theft_other_precious_metal', 'Other Metal', 'text',
      dep: 'theft_ornament_metal', depVal: 'Other'),
  _child(12, 'theft_ornament_value', 'Value of Ornament (₹)', 'number',
      dep: 'theft_types',
      depVal: 'Precious Metal / Jewellery',
      config: {'sum_value': true}),
  _child(2, 'theft_types', 'Type of Property', 'dropdown', options: [
    'Precious Metal / Jewellery',
    'Mobile and Electronic Instrument',
    'Vehicle Theft',
    'Other Theft'
  ]),
  _child(3, 'theft_stolen_name', 'Name of Stolen Property', 'text', config: {
    'type_labels': {
      'Precious Metal / Jewellery': 'Name of Property / Ornaments'
    },
  }),
  _child(4, 'theft_stolen_description', 'Description', 'text', config: {
    'show_for_types': ['Other Theft'],
  }),
  _child(5, 'theft_electronic_imei1', '4. IMEI Number 1 (mobile)', 'text',
      dep: 'theft_types', depVal: 'Mobile and Electronic Instrument'),
  _child(6, 'theft_electronic_bill_available', '8. Purchase Bill Available',
      'checkbox',
      dep: 'theft_types', depVal: 'Mobile and Electronic Instrument'),
  _child(
      7, 'theft_electronic_approx_value', '9. Approximate Value (₹)', 'number',
      dep: 'theft_types',
      depVal: 'Mobile and Electronic Instrument',
      config: {'sum_value': true}),
  _child(8, 'theft_vehicle_number', '1. Vehicle Number', 'text',
      dep: 'theft_types', depVal: 'Vehicle Theft'),
  _child(9, 'theft_stolen_value', 'Value (₹)', 'number', config: {
    'sum_value': true,
    'show_for_types': ['Other Theft', 'Vehicle Theft'],
  }),
];

Future<List<Map<String, dynamic>>> Function() _pump(
    WidgetTester tester, List<Map<String, dynamic>> value,
    {double width = 1200}) {
  var latest = value;
  tester.view.physicalSize = Size(width, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final widget = MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: DynamicRepeatingGroupWidget(
          fieldDef: _list,
          childFields: _children,
          value: value,
          onChanged: (rows) => latest = rows,
        ),
      ),
    ),
  );
  return () async {
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
    return latest;
  };
}

WidgetTester? tester0;

void main() {
  testWidgets('items are grouped by type, each line shows its type fields',
      (tester) async {
    await _pump(tester, [
      {
        'theft_types': 'Mobile and Electronic Instrument',
        'theft_stolen_name': 'Mobile',
        'theft_electronic_approx_value': '14500',
        'theft_electronic_bill_available': 'Yes',
      },
      {
        'theft_types': 'Mobile and Electronic Instrument',
        'theft_stolen_name': 'Laptop',
        'theft_electronic_approx_value': '42000',
      },
      {
        'theft_types': 'Vehicle Theft',
        'theft_stolen_name': 'Activa',
        'theft_vehicle_number': 'MH31AB1234',
        'theft_stolen_value': '60000',
      },
    ])();

    expect(
        find.byKey(
            const ValueKey('by_type_group_Mobile and Electronic Instrument')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('by_type_group_Vehicle Theft')),
        findsOneWidget);
    // Column headers without the "4. " numbering, once per group
    expect(find.text('IMEI Number 1 (mobile)'), findsOneWidget);
    expect(find.text('Vehicle Number'), findsOneWidget);
    // Mobile lines have no vehicle number box; the vehicle line has no IMEI
    expect(find.byKey(const ValueKey('by_type_cell_0_theft_electronic_imei1')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('by_type_cell_0_theft_vehicle_number')),
        findsNothing);
    expect(find.byKey(const ValueKey('by_type_cell_2_theft_electronic_imei1')),
        findsNothing);
    // Value shows only for types with no value of their own
    expect(find.byKey(const ValueKey('by_type_cell_2_theft_stolen_value')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('by_type_cell_0_theft_stolen_value')),
        findsNothing);
    // Totals: 14,500 + 42,000 + 60,000
    // No title bar: each group shows its own subtotal
    expect(find.byKey(const ValueKey('by_type_total')), findsNothing);
    final sub = tester.widget<Text>(find.byKey(
        const ValueKey('by_type_subtotal_Mobile and Electronic Instrument')));
    expect(sub.data, '₹56,500');
    expect(find.text('2 items'), findsOneWidget);
    expect(find.textContaining('items recorded'), findsNothing);
    // Nothing is marked required
    expect(find.textContaining('*'), findsNothing);
    // A saved "Yes" is a ticked box
    final box = tester.widget<Checkbox>(find.byKey(
        const ValueKey('by_type_cell_0_theft_electronic_bill_available')));
    expect(box.value, isTrue);
  });

  testWidgets('picking a type adds its line at once, no Add button',
      (tester) async {
    final run = _pump(tester, []);
    var rows = await run();
    expect(find.text('No stolen property added yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('by_type_add')), findsNothing);

    Future<void> pick(String type) async {
      await tester.tap(find.byKey(const ValueKey('by_type_pick')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type).last);
      await tester.pumpAndSettle();
    }

    await pick('Vehicle Theft');
    rows = await run();
    expect(rows, [
      {'theft_types': 'Vehicle Theft'}
    ]);
    expect(find.byKey(const ValueKey('by_type_group_Vehicle Theft')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('by_type_cell_0_theft_vehicle_number')),
        findsOneWidget);
    // The box is empty again, ready for the next item
    expect(find.text('Add Stolen Property — select type'), findsOneWidget);

    await pick('Vehicle Theft');
    await pick('Mobile and Electronic Instrument');
    rows = await run();
    expect(rows.map((r) => r['theft_types']), [
      'Vehicle Theft',
      'Vehicle Theft',
      'Mobile and Electronic Instrument',
    ]);
  });

  testWidgets('a checkbox saves true / false', (tester) async {
    final run = _pump(tester, [
      {
        'theft_types': 'Mobile and Electronic Instrument',
        'theft_stolen_name': 'Mobile'
      },
    ]);
    await run();
    final key = find.byKey(
        const ValueKey('by_type_cell_0_theft_electronic_bill_available'));
    await tester.tap(key);
    await tester.pumpAndSettle();
    var rows = await run();
    expect(rows.single['theft_electronic_bill_available'], isTrue);
    await tester.tap(key);
    await tester.pumpAndSettle();
    rows = await run();
    expect(rows.single['theft_electronic_bill_available'], isFalse);
  });

  testWidgets(
      'a line saved without a type shows Type, Name, Description and Value',
      (tester) async {
    await _pump(tester, [
      {'theft_stolen_name': 'Old item', 'theft_stolen_value': '500'},
    ])();
    expect(find.text('Type not selected'), findsOneWidget);
    for (final k in [
      'theft_types',
      'theft_stolen_name',
      'theft_stolen_description',
      'theft_stolen_value'
    ]) {
      expect(find.byKey(ValueKey('by_type_cell_0_$k')), findsOneWidget,
          reason: k);
    }
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('by_type_subtotal_')))
            .data,
        '₹500');
  });

  testWidgets('removing a line removes it from the list', (tester) async {
    final run = _pump(tester, [
      {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa'},
      {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Pulsar'},
    ]);
    await run();
    await tester.tap(find.byKey(const ValueKey('by_type_remove_0')));
    await tester.pumpAndSettle();
    final rows = await run();
    expect(rows.map((r) => r['theft_stolen_name']), ['Pulsar']);
  });

  testWidgets('fits a phone: wide lines scroll sideways, nothing overflows',
      (tester) async {
    await _pump(
        tester,
        [
          {
            'theft_types': 'Mobile and Electronic Instrument',
            'theft_stolen_name': 'Mobile',
            'theft_electronic_approx_value': '14500',
          },
          {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa'},
        ],
        width: 360)();
    expect(tester.takeException(), isNull);
    expect(find.text('Add Stolen Property — select type'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNWidgets(3));
  });

  testWidgets('Metal is a dropdown; Other Metal opens only when picked',
      (tester) async {
    final run = _pump(tester, [
      {
        'theft_types': 'Precious Metal / Jewellery',
        'theft_stolen_name': 'Gold chain',
        'theft_ornament_metal': 'Gold',
        'theft_ornament_value': '62000',
      },
    ]);
    await run();
    expect(find.text('Gold'), findsOneWidget); // full value, not cut off
    expect(find.text('Other Metal'), findsNothing);

    await tester
        .tap(find.byKey(const ValueKey('by_type_cell_0_theft_ornament_metal')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    final rows = await run();
    expect(rows.single['theft_ornament_metal'], 'Other');
    expect(find.text('Other Metal'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('by_type_cell_0_theft_other_precious_metal')),
        findsOneWidget);
  });

  testWidgets('typing in a cell saves it and updates the totals',
      (tester) async {
    final run = _pump(tester, [
      {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa'},
    ]);
    await run();
    await tester.enterText(
        find.byKey(const ValueKey('by_type_cell_0_theft_stolen_value')),
        '60000');
    await tester.pumpAndSettle();
    final rows = await run();
    expect(rows.single['theft_stolen_value'], '60000');
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('by_type_subtotal_Vehicle Theft')))
            .data,
        '₹60,000');
  });

  group('Recovered Property comes from the stolen items', () {
    const rList = DynamicFieldDef(
      fieldDefId: 100,
      fieldKey: 'theft_stolen_props',
      fieldLabel: 'Stolen Property',
      fieldSource: 'custom',
      fieldType: 'repeating_group',
      isRequired: false,
      displayOrder: 2002,
      fieldConfig: {
        'layout': 'by_type',
        'type_field': 'theft_types',
        'recovery_section': 'Recovered Property',
        'recovered_field': 'theft_recovered',
        'name_field': 'theft_stolen_name',
      },
    );
    final rKids = [
      ..._children,
      _child(20, 'theft_recovered', 'Recovered', 'checkbox',
          config: {'part': 'recovery'}),
      _child(21, 'theft_recovered_from', 'Recovered From', 'text',
          config: {'part': 'recovery'}),
      _child(22, 'theft_recovered_value', 'Recovered Value (₹)', 'number',
          config: {'part': 'recovery', 'recovery_value': true}),
      _child(23, 'theft_return_to_owner', 'Returned to Owner', 'checkbox',
          config: {'part': 'recovery'}),
    ];

    void size(WidgetTester tester) {
      tester.view.physicalSize = const Size(1400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<List<Map<String, dynamic>>> Function() pumpR(
        WidgetTester tester, List<Map<String, dynamic>> value,
        {bool recoveryOnly = true, List<DynamicFieldDef>? kids}) {
      var latest = value;
      size(tester);
      final w = MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DynamicRepeatingGroupWidget(
              fieldDef: rList,
              childFields: kids ?? rKids,
              value: value,
              recoveryOnly: recoveryOnly,
              onChanged: (rows) => latest = rows,
            ),
          ),
        ),
      );
      return () async {
        await tester.pumpWidget(w);
        await tester.pumpAndSettle();
        return latest;
      };
    }

    final items = [
      {
        'theft_types': 'Precious Metal / Jewellery',
        'theft_stolen_name': 'Gold chain',
        'theft_ornament_metal': 'Gold',
        'theft_ornament_value': '62000',
      },
      {
        'theft_types': 'Vehicle Theft',
        'theft_stolen_name': 'Activa',
        'theft_vehicle_number': 'MH31AB1234',
        'theft_stolen_value': '60000',
      },
    ];

    testWidgets(
        'type_labels: the name box is relabelled on Precious Metal only',
        (tester) async {
      final run = pumpR(
          tester,
          [
            for (final i in items) {...i}
          ],
          recoveryOnly: false);
      await run();
      expect(find.text('Name of Property / Ornaments'), findsOneWidget);
    });

    testWidgets(
        'the stolen list: no step track; Recovered and Returned are boxes in '
        'the line', (tester) async {
      final run = pumpR(
          tester,
          [
            for (final i in items) {...i}
          ],
          recoveryOnly: false);
      await run();
      // No separate Recovered Property section and no step track
      expect(find.byKey(const ValueKey('by_type_recovered_summary')),
          findsNothing);
      expect(find.text('Stolen'), findsNothing);
      expect(
          find.byKey(
              const ValueKey('by_type_recovered_Precious Metal / Jewellery')),
          findsNothing);
      expect(find.byKey(const ValueKey('by_type_status_0')), findsNothing);
      // The boxes sit in the item's line, after the stolen fields
      final name = tester.getRect(
          find.byKey(const ValueKey('by_type_cell_0_theft_stolen_name')));
      final recBox = tester
          .getRect(find.byKey(const ValueKey('by_type_recovered_open_0')));
      final retBox =
          tester.getRect(find.byKey(const ValueKey('by_type_returned_open_0')));
      expect(recBox.center.dy, closeTo(name.center.dy, 4));
      expect(retBox.left, greaterThan(recBox.right));

      // Recovered drops down its details; no Save: saved as typed, a tap
      // outside closes it
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Recovery details'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('by_type_recovered_save_0')), findsNothing);
      await tester.enterText(
          find.byKey(const ValueKey('drop_cell_0_theft_recovered_value')),
          '62000');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_recovered'], isTrue);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Recovery details'), findsNothing);
      var rows = await run();
      expect(rows[0]['theft_recovered'], isTrue);
      expect(rows[0]['theft_recovered_value'], '62000');
      expect(rows[0]['theft_stolen_name'], 'Gold chain');

      // Returned drops down Returned to Owner
      await tester.tap(find.byKey(const ValueKey('by_type_returned_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Return details'), findsOneWidget);
      await tester
          .tap(find.byKey(const ValueKey('drop_cell_0_theft_return_to_owner')));
      await tester.pumpAndSettle();
      // A tap on the box closes it too
      await tester.tap(find.byKey(const ValueKey('by_type_returned_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Return details'), findsNothing);
      expect(find.text('To owner'), findsOneWidget);
      rows = await run();
      expect(_isYes(rows[0]['theft_return_to_owner']), isTrue);

      expect((await run())[0]['theft_recovered'], isTrue);

      // The tick of a saved box clears it
      await tester
          .tap(find.byKey(const ValueKey('by_type_recovered_untick_0')));
      await tester.pumpAndSettle();
      rows = await run();
      expect(rows[0]['theft_recovered'], isFalse);
      expect(rows[0].containsKey('theft_recovered_value'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'panel fields share one box after the value that drops down to fill '
        'them', (tester) async {
      final kids = [
        for (final c in rKids)
          if (c.fieldKey != 'theft_vehicle_number') c,
        _child(30, 'theft_engine_number', 'Engine Number', 'text',
            dep: 'theft_types',
            depVal: 'Vehicle Theft',
            config: {'panel': 'Detail'}),
        _child(31, 'theft_chassis_number', 'Chassis Number', 'text',
            dep: 'theft_types',
            depVal: 'Vehicle Theft',
            config: {'panel': 'Detail'}),
        _child(32, 'theft_photo', 'Photo (vehicle photograph available?)',
            'checkbox',
            dep: 'theft_types',
            depVal: 'Vehicle Theft',
            config: {'panel': 'Detail'}),
      ];
      final run = pumpR(
          tester,
          [
            {...items[1]}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      // One box, not three: the fields are only in its panel
      expect(find.byKey(const ValueKey('by_type_cell_0_theft_engine_number')),
          findsNothing);
      final value = tester.getRect(
          find.byKey(const ValueKey('by_type_cell_0_theft_stolen_value')));
      final detail =
          tester.getRect(find.byKey(const ValueKey('by_type_detail_open_0')));
      final rec = tester
          .getRect(find.byKey(const ValueKey('by_type_recovered_open_0')));
      expect(detail.center.dy, closeTo(value.center.dy, 4));
      expect(detail.left, greaterThan(value.right));
      expect(rec.left, greaterThan(detail.right));
      expect(find.text('Detail'), findsOneWidget);

      // Its panel fills each one in place, saved as typed
      await tester.tap(find.byKey(const ValueKey('by_type_detail_open_0')));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('by_type_detail_panel_0')), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('drop_cell_0_theft_engine_number')),
          'JF50E1234567');
      await tester.tap(find.byKey(const ValueKey('drop_cell_0_theft_photo')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('by_type_detail_panel_0')), findsNothing);
      expect(find.text('2 filled'), findsOneWidget);
      var rows = await run();
      expect(rows[0]['theft_engine_number'], 'JF50E1234567');
      expect(_isYes(rows[0]['theft_photo']), isTrue);

      // Its tick clears them
      await tester.tap(find.byKey(const ValueKey('by_type_detail_untick_0')));
      await tester.pumpAndSettle();
      rows = await run();
      expect(rows[0].containsKey('theft_engine_number'), isFalse);
      expect(find.text('Select'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a simple list opens as wide as its box, right under it',
        (tester) async {
      final kids = [
        for (final c in _children)
          if (c.fieldKey != 'theft_stolen_name') c,
        _child(3, 'theft_stolen_name', 'Name of Stolen Property', 'text',
            config: {
              'type_pickers': {
                'Mobile and Electronic Instrument': {
                  'choices': ['Smartphone', 'TV'],
                  'other': true,
                  'other_label': 'Other (type)',
                },
              },
            }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Mobile and Electronic Instrument'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      final box = tester.getRect(find.byKey(const ValueKey('animal_open_0')));
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      final panel =
          tester.getRect(find.byKey(const ValueKey('animal_panel_0')));
      expect(panel.left, closeTo(box.left, 1));
      expect(panel.right, closeTo(box.right, 1));
      expect(panel.top, greaterThan(box.bottom));
      expect(
          tester.getSize(find.byKey(const ValueKey('animal_0_TV'))).height, 28);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a narrow list: two columns, its own width, at the box left edge',
        (tester) async {
      const notes = [
        '₹5', '₹10', '₹20', '₹50', '₹100', //
        '₹200', '₹500', '₹1000', '₹2000',
      ];
      final kids = [
        for (final c in _children)
          if (c.fieldKey != 'theft_stolen_name') c,
        _child(3, 'theft_stolen_name', 'Cash', 'text', config: {
          'type_pickers': {
            'Mobile and Electronic Instrument': {
              'choices': notes,
              'columns': 2,
              'panel_width': 150,
              'row_height': 24,
              'other': true,
              'other_label': 'Other (type)',
            },
          },
        }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Mobile and Electronic Instrument'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      final box = tester.getRect(find.byKey(const ValueKey('animal_open_0')));
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      final panel =
          tester.getRect(find.byKey(const ValueKey('animal_panel_0')));
      expect(panel.width, 150);
      expect(panel.left, closeTo(box.left, 1));
      final five = tester.getRect(find.byKey(const ValueKey('animal_0_₹500')));
      final thousand =
          tester.getRect(find.byKey(const ValueKey('animal_0_₹1000')));
      expect(thousand.top, closeTo(five.top, 1)); // same line
      expect(thousand.left, greaterThan(five.left));
      expect(five.height, 24);
      await tester.tap(find.byKey(const ValueKey('animal_0_₹500')));
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_stolen_name'], '₹500');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'product_of: Total fills in as note value × count; Other leaves it',
        (tester) async {
      final kids = [
        for (final c in _children)
          if (c.fieldKey != 'theft_stolen_name') c,
        _child(3, 'theft_stolen_name', 'Cash', 'text', config: {
          'type_pickers': {
            'Mobile and Electronic Instrument': {
              'choices': ['₹5', '₹500'],
              'other': true,
              'other_label': 'Other (type)',
            },
          },
        }),
        _child(30, 'theft_note_count', 'Count of Notes', 'text',
            dep: 'theft_types', depVal: 'Mobile and Electronic Instrument'),
        _child(31, 'theft_cash_total', 'Total', 'text',
            dep: 'theft_types',
            depVal: 'Mobile and Electronic Instrument',
            config: {
              'product_of': ['theft_stolen_name', 'theft_note_count'],
            }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Mobile and Electronic Instrument'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('animal_0_₹5')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('by_type_cell_0_theft_note_count')), '2');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_cash_total'], '₹10');
      expect(find.text('₹10'), findsOneWidget);
      // A new count recomputes it
      await tester.enterText(
          find.byKey(const ValueKey('by_type_cell_0_theft_note_count')), '80');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_cash_total'], '₹400');
      // Picking another note recomputes it too
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('animal_0_₹500')));
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_cash_total'], '₹40,000');
      // Not a plain amount (e.g. "80 notes"): Total stays as it was
      await tester.enterText(
          find.byKey(const ValueKey('by_type_cell_0_theft_note_count')),
          '80 notes');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_cash_total'], '₹40,000');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Add then a red bin sit at the end of the group heading',
        (tester) async {
      final run = pumpR(
          tester,
          [
            {...items[1]}
          ],
          recoveryOnly: false);
      await run();
      final group = tester
          .getRect(find.byKey(const ValueKey('by_type_group_Vehicle Theft')));
      final add = tester
          .getRect(find.byKey(const ValueKey('by_type_add_row_Vehicle Theft')));
      final bin =
          tester.getRect(find.byKey(const ValueKey('by_type_remove_0')));
      expect(bin.left, greaterThan(add.right));
      expect(bin.center.dy, closeTo(add.center.dy, 4));
      expect(group.right - bin.right, lessThan(30));
      final icon = tester.widget<Icon>(find.descendant(
          of: find.byKey(const ValueKey('by_type_remove_0')),
          matching: find.byIcon(Icons.delete_outline)));
      expect(icon.color, AppColors.dangerRed);
    });

    testWidgets('six boxes with a Detail box share one line on an 850px screen',
        (tester) async {
      final kids = [
        ...rKids,
        _child(30, 'theft_engine_number', 'Engine Number', 'text',
            dep: 'theft_types',
            depVal: 'Vehicle Theft',
            config: {'panel': 'Detail'}),
      ];
      final run = pumpR(
          tester,
          [
            {...items[1]}
          ],
          recoveryOnly: false,
          kids: kids);
      tester.view.physicalSize = const Size(850, 2400);
      await run();
      double top(String k) => tester.getTopLeft(find.byKey(ValueKey(k))).dy;
      final line = top('by_type_cell_0_theft_stolen_name');
      for (final k in [
        'by_type_cell_0_theft_vehicle_number',
        'by_type_cell_0_theft_stolen_value',
        'by_type_detail_open_0',
        'by_type_recovered_open_0',
        'by_type_returned_open_0',
      ]) {
        expect(top(k), closeTo(line, 24), reason: k);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a narrower screen: Name, Metal, Value, Recovered, Returned '
        'still share one line', (tester) async {
      final run = pumpR(
          tester,
          [
            {...items[0]}
          ],
          recoveryOnly: false);
      tester.view.physicalSize = const Size(1000, 2400);
      await run();
      double top(String k) => tester.getTopLeft(find.byKey(ValueKey(k))).dy;
      final line = top('by_type_cell_0_theft_stolen_name');
      for (final k in [
        'by_type_cell_0_theft_ornament_metal',
        'by_type_cell_0_theft_ornament_value',
        'by_type_recovered_open_0',
        'by_type_returned_open_0',
      ]) {
        expect(top(k), closeTo(line, 4), reason: k);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the dropdown panel is small, stays on screen and opens upward when '
        'there is no room below', (tester) async {
      final run = pumpR(
          tester,
          [
            {...items[0]}
          ],
          recoveryOnly: false);
      tester.view.physicalSize = const Size(1400, 330);
      await run();
      final box = tester
          .getRect(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.pumpAndSettle();
      final panel = tester
          .getRect(find.byKey(const ValueKey('by_type_recovered_panel_0')));
      // Title and x on one line, one short line per field
      expect(panel.height, lessThanOrEqualTo(150));
      expect(panel.top, greaterThanOrEqualTo(0));
      expect(panel.bottom, lessThanOrEqualTo(330));
      if (box.bottom + panel.height + 14 > 330) {
        expect(panel.bottom, lessThanOrEqualTo(box.top));
      }
      expect(find.byKey(const ValueKey('by_type_recovered_close_0')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'type_pickers: on that type the name box is an animal picker, one '
        'pick, Other opens a box to type', (tester) async {
      final kids = [
        for (final c in _children)
          if (c.fieldKey != 'theft_stolen_name') c,
        _child(3, 'theft_stolen_name', 'Name of Stolen Property', 'text',
            config: {
              'type_pickers': {
                'Vehicle Theft': {
                  'choices': [
                    [
                      'Buffalo',
                      ['He-buffalo', 'She-buffalo', 'Buffalo calf']
                    ],
                    [
                      'Cattle',
                      ['Bull / Ox', 'Cow', 'Calf']
                    ],
                  ],
                  'other': true,
                },
              },
            }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Vehicle Theft'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      // No text box: a picker
      expect(find.byKey(const ValueKey('by_type_cell_0_theft_stolen_name')),
          findsNothing);
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('She-buffalo'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('animal_0_Cattle_Cow')));
      await tester.pumpAndSettle();
      // One click picks it and closes the list
      expect(find.byKey(const ValueKey('animal_panel_0')), findsNothing);
      expect(find.text('Cattle \u00b7 Cow'), findsOneWidget);
      expect((await run())[0]['theft_stolen_name'], 'Cattle \u00b7 Cow');

      // Other: a box to type any animal; the pick goes
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('animal_other_0')));
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_stolen_name'], isNull);
      await tester.enterText(
          find.byKey(const ValueKey('animal_other_text_0')), 'Camel');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Camel'), findsOneWidget);
      expect((await run())[0]['theft_stolen_name'], 'Camel');

      // Picking an animal again takes Other off
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey('animal_0_Buffalo_Buffalo calf')));
      await tester.pumpAndSettle();
      expect(
          (await run())[0]['theft_stolen_name'], 'Buffalo \u00b7 Buffalo calf');
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('animal_other_text_0')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'type_pickers with plain choices: a list of items, saved by name; '
        'Other takes its own label and hint', (tester) async {
      final kids = [
        for (final c in _children)
          if (c.fieldKey != 'theft_stolen_name') c,
        _child(3, 'theft_stolen_name', 'Name of Stolen Property', 'text',
            config: {
              'type_pickers': {
                'Mobile and Electronic Instrument': {
                  'choices': ['Smartphones', 'Laptops', 'TV'],
                  'other': true,
                  'other_label': 'Other (type)',
                  'other_hint': 'Type the item (e.g. Printer)',
                },
              },
            }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Mobile and Electronic Instrument'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      expect(find.byKey(const ValueKey('by_type_cell_0_theft_stolen_name')),
          findsNothing);
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Smartphones'), findsOneWidget);
      expect(find.text('TV'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('animal_0_Laptops')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('animal_panel_0')), findsNothing);
      expect(find.text('Laptops'), findsOneWidget);
      expect((await run())[0]['theft_stolen_name'], 'Laptops');

      // Other: its own label and hint, saved as typed
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Other (type)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('animal_other_0')));
      await tester.pumpAndSettle();
      expect(find.text('Type the item (e.g. Printer)'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('animal_other_text_0')), 'Printer');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_stolen_name'], 'Printer');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a dropdown with type_pickers per_line 1: one item to a line; its '
        'Other label opens a box to type', (tester) async {
      final kids = [
        ..._children,
        _child(30, 'theft_vehicle_kind', 'Type of Vehicle', 'dropdown',
            dep: 'theft_types',
            depVal: 'Vehicle Theft',
            options: [
              'Bicycle',
              'Other Vehicle'
            ],
            config: {
              'type_pickers': {
                'Vehicle Theft': {
                  'choices': [
                    'Two Wheeler (Motorcycle / Scooter / Moped)',
                    'Bicycle',
                  ],
                  'per_line': 1,
                  'other': true,
                  'other_label': 'Other Vehicle',
                  'other_hint': 'Type the vehicle (e.g. Tractor)',
                },
              },
            }),
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
      ];
      final run = pumpR(
          tester,
          [
            {'theft_types': 'Vehicle Theft', 'theft_stolen_name': 'Activa'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      await tester.tap(find.byKey(const ValueKey('animal_open_0')));
      await tester.pumpAndSettle();
      final two = tester.getRect(find.byKey(const ValueKey(
          'animal_0_Two Wheeler (Motorcycle / Scooter / Moped)')));
      final bike =
          tester.getRect(find.byKey(const ValueKey('animal_0_Bicycle')));
      expect(bike.top, greaterThan(two.bottom - 1)); // one to a line
      expect(find.text('Other Vehicle'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('animal_other_0')));
      await tester.pumpAndSettle();
      expect(find.text('Type the vehicle (e.g. Tractor)'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('animal_other_text_0')), 'Tractor');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_vehicle_kind'], 'Tractor');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Totally / Partially recovered: one hides the other; the box reads '
        'Total and the date', (tester) async {
      final kids = [
        ..._children,
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
        _child(21, 'theft_recovered_date', 'Recovery Date', 'date',
            config: {'part': 'recovery'}),
        _child(22, 'theft_recovered_from', 'Recovered From', 'text',
            config: {'part': 'recovery'}),
        _child(23, 'theft_recovery_extent', 'Recovered', 'dropdown',
            config: {'part': 'recovery', 'extent': true},
            options: ['Total', 'Partial']),
        _child(26, 'theft_recovery_note', 'Recovered Details', 'text',
            config: {'part': 'recovery', 'extent_note': true}),
        _child(24, 'theft_return_to_owner', 'Returned to Owner', 'checkbox',
            config: {'part': 'recovery', 'return': true}),
      ];
      final run = pumpR(
          tester,
          [
            {...items[0], 'theft_recovered_date': '2026-11-30'}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Name'), findsOneWidget); // Recovered From's hint
      const total = ValueKey('drop_extent_0_Total');
      const partial = ValueKey('drop_extent_0_Partial');
      expect(find.byKey(total), findsOneWidget);
      expect(find.byKey(partial), findsOneWidget);

      const note = ValueKey('drop_cell_0_theft_recovery_note');
      expect(find.byKey(note), findsNothing);
      await tester.tap(find.byKey(partial));
      await tester.pumpAndSettle();
      expect(find.byKey(total), findsNothing);
      // Ticked: a box opens under it to type what was recovered
      expect(find.byKey(note), findsOneWidget);
      expect(find.text('Recovered value (₹)'), findsOneWidget);
      await tester.enterText(find.byKey(note), '2 of 3 bangles');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_recovery_note'], '2 of 3 bangles');
      await tester.tap(find.byKey(partial)); // untick: both again, box gone
      await tester.pumpAndSettle();
      expect(find.byKey(total), findsOneWidget);
      expect(find.byKey(note), findsNothing);
      expect((await run())[0]['theft_recovery_note'], isNull);
      await tester.tap(find.byKey(total));
      await tester.pumpAndSettle();
      expect(find.byKey(partial), findsNothing);
      // Totally recovered: the box under it takes the item's Value
      expect(find.text('₹62,000'), findsOneWidget);
      expect((await run())[0]['theft_recovery_note'], '₹62,000');

      await tester.tap(find.byKey(const ValueKey('by_type_recovered_close_0')));
      await tester.pumpAndSettle();
      expect(find.text('Recovery details'), findsNothing);
      expect(find.text('Total \u00b7 30 Nov'), findsOneWidget);
      final rows = await run();
      expect(rows[0]['theft_recovered'], isTrue);
      expect(rows[0]['theft_recovery_extent'], 'Total');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'saved as typed: × keeps the answers; clearing them all un-marks '
        'Recovered; Returned takes Other (type)', (tester) async {
      final kids = [
        ..._children,
        _child(20, 'theft_recovered', 'Recovered', 'checkbox',
            config: {'part': 'recovery'}),
        _child(21, 'theft_recovered_date', 'Recovery Date', 'date',
            config: {'part': 'recovery'}),
        _child(22, 'theft_recovered_from', 'Recovered From', 'text',
            config: {'part': 'recovery'}),
        _child(24, 'theft_return_to_owner', 'Returned to Owner', 'checkbox',
            config: {'part': 'recovery', 'return': true}),
        _child(25, 'theft_returned_other', 'Other (type)', 'text',
            config: {'part': 'recovery', 'return': true}),
      ];
      final run = pumpR(
          tester,
          [
            {...items[0]}
          ],
          recoveryOnly: false,
          kids: kids);
      await run();
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('drop_cell_0_theft_recovered_from')),
          'Accused house');
      await tester.pumpAndSettle();
      // × closes it and keeps what was typed
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_close_0')));
      await tester.pumpAndSettle();
      expect(find.text('Recovery details'), findsNothing);
      var rows = await run();
      expect(rows[0]['theft_recovered_from'], 'Accused house');
      expect(rows[0]['theft_recovered'], isTrue);
      // Emptied again: not recovered
      await tester.tap(find.byKey(const ValueKey('by_type_recovered_open_0')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('drop_cell_0_theft_recovered_from')), '');
      await tester.pumpAndSettle();
      expect((await run())[0]['theft_recovered'], isFalse);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // Returned works without Recovered; Other (type) is enough
      await tester.tap(find.byKey(const ValueKey('by_type_returned_open_0')));
      await tester.pumpAndSettle();
      expect(find.text('Returned to Owner'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('drop_cell_0_theft_returned_other')),
          'Court');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Court'), findsOneWidget);
      rows = await run();
      expect(rows[0]['theft_returned_other'], 'Court');

      // One answer at a time: Other filled hides Returned to Owner ...
      const ownerCell = ValueKey('drop_cell_0_theft_return_to_owner');
      const otherCell = ValueKey('drop_cell_0_theft_returned_other');
      await tester.tap(find.byKey(const ValueKey('by_type_returned_open_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(ownerCell), findsNothing);
      expect(find.byKey(otherCell), findsOneWidget);
      // ... emptied, both again; Owner ticked hides Other
      await tester.enterText(find.byKey(otherCell), '');
      await tester.pumpAndSettle();
      expect(find.byKey(ownerCell), findsOneWidget);
      await tester.tap(find.byKey(ownerCell));
      await tester.pumpAndSettle();
      expect(find.byKey(otherCell), findsNothing);
      expect(_isYes((await run())[0]['theft_return_to_owner']), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'many items: picker below the groups, one line per item that opens, '
        'groups fold', (tester) async {
      final run = pumpR(
          tester,
          [
            for (final name in ['Gold chain', 'Ring', 'Bangle'])
              {
                'theft_types': 'Precious Metal / Jewellery',
                'theft_stolen_name': name,
                'theft_ornament_value': '1000',
              },
          ],
          recoveryOnly: false);
      await run();
      const group = 'by_type_group_Precious Metal / Jewellery';
      // The picker comes after the groups
      expect(
          tester.getTopLeft(find.byKey(const ValueKey('by_type_pick'))).dy,
          greaterThan(
              tester.getBottomLeft(find.byKey(const ValueKey(group))).dy));
      // Closed items: one line each, no fields
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(ValueKey('by_type_summary_$i')), findsOneWidget);
      }
      expect(find.text('Ring'), findsOneWidget);
      expect(find.byKey(const ValueKey('by_type_cell_1_theft_stolen_name')),
          findsNothing);
      // Tapping a line opens that item only
      await tester.tap(find.byKey(const ValueKey('by_type_summary_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('by_type_cell_1_theft_stolen_name')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('by_type_summary_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('by_type_summary_1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('by_type_close_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('by_type_summary_1')), findsOneWidget);
      // The arrow folds the group away
      await tester.tap(find
          .byKey(const ValueKey('by_type_fold_Precious Metal / Jewellery')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('by_type_summary_0')), findsNothing);
      // Adding to it unfolds it, with the new item open
      await tester.tap(find
          .byKey(const ValueKey('by_type_add_row_Precious Metal / Jewellery')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('by_type_cell_3_theft_stolen_name')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('by_type_summary_0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('its own tab: every stolen item is a line, no Add or remove',
        (tester) async {
      await pumpR(tester, [
        for (final i in items) {...i}
      ])();
      expect(
          find.byKey(const ValueKey(
              'by_type_recovery_group_Precious Metal / Jewellery')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('by_type_recovery_group_Vehicle Theft')),
          findsOneWidget);
      // Locked name and stolen value come from the stolen item
      expect(find.text('Gold chain · Gold'), findsOneWidget);
      expect(find.text('Activa · MH31AB1234'), findsOneWidget);
      expect(find.text('₹62,000'), findsWidgets);
      expect(find.text('Recovered 0 of 2 · ₹0'), findsOneWidget);
      // Nothing to add or remove here, and no stolen-item fields to edit
      expect(find.byKey(const ValueKey('by_type_pick')), findsNothing);
      expect(find.text('Add'), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.byKey(const ValueKey('by_type_cell_0_theft_stolen_name')),
          findsNothing);
    });

    testWidgets('details wait for the Recovered tick; the summary counts it',
        (tester) async {
      final run = pumpR(tester, [
        for (final i in items) {...i}
      ]);
      await run();
      final from =
          find.byKey(const ValueKey('by_type_cell_0_theft_recovered_from'));
      expect(
          find
              .ancestor(of: from, matching: find.byType(IgnorePointer))
              .evaluate()
              .any((e) => (e.widget as IgnorePointer).ignoring),
          isTrue);

      await tester
          .tap(find.byKey(const ValueKey('by_type_cell_0_theft_recovered')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('by_type_cell_0_theft_recovered_value')),
          '62000');
      await tester.pumpAndSettle();
      final rows = await run();
      expect(rows[0]['theft_recovered'], isTrue);
      expect(rows[0]['theft_recovered_value'], '62000');
      // The stolen item's own answers are kept
      expect(rows[0]['theft_stolen_name'], 'Gold chain');
      expect(find.text('Recovered 1 of 2 · ₹62,000'), findsOneWidget);
    });

    testWidgets('no stolen items yet: says where they come from',
        (tester) async {
      await pumpR(tester, [])();
      expect(
          find.byKey(const ValueKey('by_type_recovery_empty')), findsOneWidget);
    });

    testWidgets(
        'a recovery_of field shows the source list and saves onto its rows',
        (tester) async {
      size(tester);
      const view = DynamicFieldDef(
        fieldDefId: 200,
        fieldKey: 'theft_recovered_view',
        fieldLabel: 'Recovered Property',
        fieldSource: 'custom',
        fieldType: 'repeating_group',
        isRequired: false,
        displayOrder: 2088,
        fieldConfig: {'layout': 'recovery_of', 'source': 'theft_stolen_props'},
      );
      final formValues = <String, dynamic>{
        'theft_stolen_props': [
          for (final i in items) {...i}
        ],
      };
      Map<String, dynamic>? sent;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DynamicControlFactory(
              fieldDef: view,
              allFields: [rList, ...rKids, view],
              formValues: formValues,
              onMultiFieldChanged: (m) => sent = m,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Gold chain · Gold'), findsOneWidget);
      await tester
          .tap(find.byKey(const ValueKey('by_type_cell_1_theft_recovered')));
      await tester.pumpAndSettle();
      final rows = sent!['theft_stolen_props'] as List;
      expect(rows[1]['theft_recovered'], isTrue);
      expect(rows[1]['theft_stolen_name'], 'Activa');
      expect(sent!.keys, ['theft_stolen_props']);
    });
  });

  testWidgets('Deceased Persons opens with one person, fields shown',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DynamicFieldDef kid(int id, String key, String label, String type) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'rd_deceased_persons',
        );
    List<Map<String, dynamic>>? sent;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicRepeatingGroupWidget(
            fieldDef: const DynamicFieldDef(
              fieldDefId: 2386,
              fieldKey: 'rd_deceased_persons',
              fieldLabel: 'Deceased Persons',
              fieldSource: 'custom',
              fieldType: 'repeating_group',
              isRequired: false,
              displayOrder: 2090,
            ),
            childFields: [
              kid(1, 'rd_deceased_name', 'Name', 'text'),
              kid(2, 'rd_deceased_age', 'Age', 'number'),
            ],
            value: null,
            onChanged: (rows) => sent = rows,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Deceased Person #1'), findsOneWidget);
    expect(find.textContaining('added yet'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Add Deceased Person'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Ramesh Patil');
    await tester.pumpAndSettle();
    expect(sent!.single['rd_deceased_name'], 'Ramesh Patil');
  });
  group('Person cards (card_columns)', () {
    DynamicFieldDef p(int id, String key, String label, String type,
            {String? dep, String? depVal}) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'rd_injured_persons',
          dependsOnFieldKey: dep,
          dependsOnValue: depVal,
        );
    final kids = [
      p(1, 'rd_injured_name', 'Name', 'text'),
      p(2, 'rd_injured_age', 'Age', 'number'),
      p(3, 'rd_injured_gender', 'Gender', 'text'),
      p(4, 'rd_injured_mobile', 'Mobile', 'text'),
      p(5, 'rd_injured_aadhaar', 'Aadhaar', 'text'),
      p(6, 'rd_injured_pan', 'PAN', 'text'),
      p(7, 'rd_injured_died', 'Person Died?', 'checkbox'),
      p(8, 'rd_injured_death_datetime', 'Date & Time of Death', 'text',
          dep: 'rd_injured_died', depVal: 'Yes'),
    ];
    const list = DynamicFieldDef(
      fieldDefId: 2373,
      fieldKey: 'rd_injured_persons',
      fieldLabel: 'Injured Persons',
      fieldSource: 'custom',
      fieldType: 'repeating_group',
      isRequired: false,
      displayOrder: 2070,
      fieldConfig: {'card_columns': 4},
    );

    Future<List<Map<String, dynamic>>> Function() pumpC(
        WidgetTester tester, dynamic value,
        {double width = 1200}) {
      var latest = <Map<String, dynamic>>[];
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final w = MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: DynamicRepeatingGroupWidget(
              fieldDef: list,
              childFields: kids,
              value: value,
              onChanged: (rows) => latest = rows,
            ),
          ),
        ),
      );
      return () async {
        await tester.pumpWidget(w);
        await tester.pumpAndSettle();
        return latest;
      };
    }

    double top(String key) =>
        tester0!.getTopLeft(find.byKey(ValueKey('card_cell_0_$key'))).dy;

    testWidgets('four fields per line; heading has the count and Add',
        (tester) async {
      tester0 = tester;
      await pumpC(tester, null)();
      // No heading of its own: the tab names the list
      expect(find.text('Injured Persons'), findsNothing);
      expect(find.text('1 person'), findsNothing);
      expect(find.byKey(const ValueKey('cards_add')), findsOneWidget);
      expect(find.text('Injured Person'), findsOneWidget);
      // Name, Age, Gender, Mobile on one line; Aadhaar, PAN on the next
      final line1 = top('rd_injured_name');
      for (final k in [
        'rd_injured_age',
        'rd_injured_gender',
        'rd_injured_mobile'
      ]) {
        expect(top(k), line1, reason: k);
      }
      expect(top('rd_injured_aadhaar'), greaterThan(line1));
      expect(top('rd_injured_pan'), top('rd_injured_aadhaar'));
      // The tick shows its whole label, on the PAN line
      expect(find.text('Person Died?'), findsOneWidget);
      final tile = tester
          .getRect(find.byKey(const ValueKey('card_check_0_rd_injured_died')));
      expect(tile.top, greaterThan(line1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ticking Person Died? saves Yes and opens the death field',
        (tester) async {
      tester0 = tester;
      final run = pumpC(tester, null);
      await run();
      expect(find.text('Date & Time of Death'), findsNothing);
      await tester
          .tap(find.byKey(const ValueKey('card_check_0_rd_injured_died')));
      await tester.pumpAndSettle();
      final rows = await run();
      expect(rows.single['rd_injured_died'], isTrue);
      expect(find.text('Date & Time of Death'), findsOneWidget);
    });

    testWidgets('Add in the heading adds a card; the bin removes it',
        (tester) async {
      tester0 = tester;
      final run = pumpC(tester, null);
      await run();
      await tester.tap(find.byKey(const ValueKey('cards_add')));
      await tester.pumpAndSettle();
      var rows = await run();
      expect(rows.length, 2);
      expect(find.byKey(const ValueKey('card_1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cards_remove_1')));
      await tester.pumpAndSettle();
      rows = await run();
      expect(rows.length, 1);
    });

    testWidgets('phone: two per line, nothing overflows', (tester) async {
      tester0 = tester;
      await pumpC(tester, null, width: 380)();
      expect(tester.takeException(), isNull);
      expect(top('rd_injured_age'), top('rd_injured_name'));
      expect(top('rd_injured_gender'), greaterThan(top('rd_injured_name')));
      expect(find.text('Person Died?'), findsOneWidget);
    });
  });
  testWidgets('Deceased card: Caste, Postmortem and Address on one line',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DynamicFieldDef d(int id, String key, String label, String type,
            {String? dep}) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'rd_deceased_persons',
          dependsOnFieldKey: dep,
          dependsOnValue: dep == null ? null : 'Yes',
        );
    final kids = [
      d(1, 'rd_deceased_name', 'Name', 'text'),
      d(2, 'rd_deceased_age', 'Age', 'number'),
      d(3, 'rd_deceased_gender', 'Gender', 'text'),
      d(4, 'rd_deceased_occupation', 'Occupation', 'text'),
      d(5, 'rd_deceased_mobile', 'Mobile', 'text'),
      d(6, 'rd_deceased_aadhaar', 'Aadhaar', 'text'),
      d(7, 'rd_deceased_pan', 'PAN', 'text'),
      d(8, 'rd_deceased_religion', 'Religion', 'text'),
      d(9, 'rd_deceased_caste', 'Caste', 'text'),
      d(10, 'rd_postmortem', 'Postmortem', 'checkbox'),
      d(11, 'rd_deceased_address', 'Address', 'textarea'),
      d(12, 'rd_postmortem_date', 'Postmortem Date', 'text',
          dep: 'rd_postmortem'),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: DynamicRepeatingGroupWidget(
            fieldDef: const DynamicFieldDef(
              fieldDefId: 2386,
              fieldKey: 'rd_deceased_persons',
              fieldLabel: 'Deceased Persons',
              fieldSource: 'custom',
              fieldType: 'repeating_group',
              isRequired: false,
              displayOrder: 2090,
              fieldConfig: {'card_columns': 4},
            ),
            childFields: kids,
            value: null,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    Rect r(String k) => tester.getRect(find.byKey(ValueKey('card_cell_0_$k')));
    final caste = r('rd_deceased_caste');
    final address = r('rd_deceased_address');
    final tick = tester
        .getRect(find.byKey(const ValueKey('card_check_0_rd_postmortem')));
    // Same line, in this order; Address two columns wide
    expect(address.top, caste.top);
    expect(tick.left, greaterThan(caste.right));
    expect(address.left, greaterThan(tick.right));
    expect(address.width, greaterThan(caste.width * 2));
    expect(find.text('Postmortem'), findsOneWidget);
    expect(find.text('Postmortem Date'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('card_check_0_rd_postmortem')));
    await tester.pumpAndSettle();
    expect(find.text('Postmortem Date'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  group('Ticks with their date & time (pairs_with)', () {
    DynamicFieldDef d(int id, String key, String label, String type,
            {String? dep, Map<String, dynamic>? config}) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'rd_deceased_persons',
          dependsOnFieldKey: dep,
          dependsOnValue: dep == null ? null : 'Yes',
          fieldConfig: config,
        );
    final kids = [
      d(1, 'rd_deceased_name', 'Name', 'text'),
      d(2, 'rd_deceased_age', 'Age', 'number'),
      d(3, 'rd_deceased_gender', 'Gender', 'text'),
      d(4, 'rd_deceased_mobile', 'Mobile', 'text'),
      d(5, 'rd_deceased_aadhaar', 'Aadhaar', 'text'),
      d(6, 'rd_deceased_pan', 'PAN', 'text'),
      d(7, 'rd_deceased_religion', 'Religion', 'text'),
      d(8, 'rd_deceased_caste', 'Caste', 'text'),
      d(9, 'rd_deceased_occupation', 'Occupation', 'text'),
      d(10, 'rd_deceased_address', 'Address', 'textarea',
          config: {'card_span': 3}),
      d(11, 'rd_postmortem', 'Postmortem', 'checkbox',
          config: {'pairs_with': 'rd_postmortem_date'}),
      d(12, 'rd_postmortem_date', 'Postmortem Date & Time', 'text',
          dep: 'rd_postmortem'),
      d(13, 'rd_pm_report_sent', 'Report Sent', 'checkbox',
          dep: 'rd_postmortem',
          config: {'pairs_with': 'rd_pm_report_sent_date'}),
      d(14, 'rd_pm_report_sent_date', 'Report Sent Date & Time', 'text',
          dep: 'rd_pm_report_sent'),
      d(15, 'rd_viscera_fsl', 'Viscera Sent to FSL', 'checkbox',
          dep: 'rd_postmortem', config: {'pairs_with': 'rd_viscera_fsl_date'}),
      d(16, 'rd_viscera_fsl_date', 'Viscera Sent Date & Time', 'text',
          dep: 'rd_viscera_fsl'),
      d(17, 'rd_fsl_report', 'FSL Report Received', 'checkbox',
          dep: 'rd_viscera_fsl', config: {'pairs_with': 'rd_fsl_report_date'}),
      d(18, 'rd_fsl_report_date', 'FSL Report Date & Time', 'text',
          dep: 'rd_fsl_report'),
    ];

    Future<List<Map<String, dynamic>>> Function() pumpD(
        WidgetTester tester, dynamic value) {
      var latest = <Map<String, dynamic>>[];
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final w = MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: DynamicRepeatingGroupWidget(
              fieldDef: const DynamicFieldDef(
                fieldDefId: 2386,
                fieldKey: 'rd_deceased_persons',
                fieldLabel: 'Deceased Persons',
                fieldSource: 'custom',
                fieldType: 'repeating_group',
                isRequired: false,
                displayOrder: 2090,
                fieldConfig: {'card_columns': 4},
              ),
              childFields: kids,
              value: value,
              onChanged: (rows) => latest = rows,
            ),
          ),
        ),
      );
      return () async {
        await tester.pumpWidget(w);
        await tester.pumpAndSettle();
        return latest;
      };
    }

    Rect cell(WidgetTester t, String k) =>
        t.getRect(find.byKey(ValueKey('card_cell_0_$k')));
    Rect tick(WidgetTester t, String k) =>
        t.getRect(find.byKey(ValueKey('card_check_0_$k')));

    testWidgets('the tick is the label line of its date box, which waits',
        (tester) async {
      final run = pumpD(tester, null);
      await run();
      // The date box shows (faded) before the tick, under its tick
      expect(find.byKey(const ValueKey('card_wait_0_rd_postmortem_date')),
          findsOneWidget);
      final t = tick(tester, 'rd_postmortem');
      final box = cell(tester, 'rd_postmortem_date');
      expect(box.top, greaterThan(t.top));
      expect(box.left, t.left);
      // Its own label is not drawn: the tick names it
      expect(find.text('Postmortem Date & Time'), findsNothing);
      // Not ticked: a lock line and how many fields the tick opens
      // (Report Sent, Viscera Sent to FSL, FSL Report Received)
      expect(find.text('Tick to unlock'), findsOneWidget);
      expect(find.text('+3 more'), findsOneWidget);
      // Report Sent waits for Postmortem
      expect(find.byKey(const ValueKey('card_check_0_rd_pm_report_sent')),
          findsNothing);

      await tester
          .tap(find.byKey(const ValueKey('card_check_0_rd_postmortem')));
      await tester.pumpAndSettle();
      final rows = await run();
      expect(rows.single['rd_postmortem'], isTrue);
      expect(find.byKey(const ValueKey('card_wait_0_rd_postmortem_date')),
          findsNothing);
      expect(find.byKey(const ValueKey('card_check_0_rd_pm_report_sent')),
          findsOneWidget);
      // Ticked: its badge goes. Report Sent opens nothing (no badge);
      // Viscera opens FSL Report Received
      expect(find.text('+3 more'), findsNothing);
      expect(find.byKey(const ValueKey('card_more_0_rd_pm_report_sent')),
          findsNothing);
      expect(find.text('+1 more'), findsOneWidget);
      // Tapping a locked line ticks its box
      await tester
          .tap(find.byKey(const ValueKey('card_wait_0_rd_viscera_fsl_date')));
      await tester.pumpAndSettle();
      expect((await run()).single['rd_viscera_fsl'], isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('four ticks with dates on one line; Address three columns',
        (tester) async {
      await pumpD(tester, [
        {'rd_postmortem': 'Yes', 'rd_viscera_fsl': 'Yes'}
      ])();
      final line = tick(tester, 'rd_postmortem').top;
      for (final k in [
        'rd_pm_report_sent',
        'rd_viscera_fsl',
        'rd_fsl_report'
      ]) {
        expect(tick(tester, k).top, line, reason: k);
      }
      // Line order Name, Age, Gender, Mobile
      expect(cell(tester, 'rd_deceased_mobile').top,
          cell(tester, 'rd_deceased_name').top);
      // Occupation then Address to the right edge (three columns)
      final occ = cell(tester, 'rd_deceased_occupation');
      final addr = cell(tester, 'rd_deceased_address');
      expect(addr.top, occ.top);
      expect(addr.width, greaterThan(occ.width * 2.9));
      // Boxes are the same height, with or without an end icon
      double boxH(String k) => tester
          .getSize(find
              .descendant(
                  of: find.byKey(ValueKey('card_cell_0_$k')),
                  matching: find.byType(InputDecorator))
              .first)
          .height;
      expect(boxH('rd_deceased_address'), boxH('rd_deceased_occupation'));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
      'Deceased card in three lines: Address one column beside Caste (card_span 1)',
      (tester) async {
    DynamicFieldDef d(int id, String key, String label, String type,
            {String? dep, Map<String, dynamic>? config}) =>
        DynamicFieldDef(
          fieldDefId: id,
          fieldKey: key,
          fieldLabel: label,
          fieldSource: 'custom',
          fieldType: type,
          isRequired: false,
          displayOrder: id,
          parentFieldKey: 'rd_deceased_persons',
          dependsOnFieldKey: dep,
          dependsOnValue: dep == null ? null : 'Yes',
          fieldConfig: config,
        );
    final kids = [
      d(1, 'rd_deceased_name', 'Name', 'text'),
      d(2, 'rd_deceased_age', 'Age', 'number'),
      d(3, 'rd_deceased_gender', 'Gender', 'text'),
      d(4, 'rd_deceased_mobile', 'Mobile', 'text'),
      d(5, 'rd_deceased_occupation', 'Occupation', 'text'),
      d(6, 'rd_deceased_religion', 'Religion', 'text'),
      d(7, 'rd_deceased_caste', 'Caste', 'text'),
      d(8, 'rd_deceased_address', 'Address', 'textarea',
          config: {'card_span': 1}),
      d(9, 'rd_postmortem', 'Postmortem', 'checkbox',
          config: {'pairs_with': 'rd_postmortem_date'}),
      d(10, 'rd_postmortem_date', 'Postmortem Date & Time', 'text',
          dep: 'rd_postmortem'),
      d(11, 'rd_pm_report_sent', 'Report Sent', 'checkbox',
          dep: 'rd_postmortem',
          config: {'pairs_with': 'rd_pm_report_sent_date'}),
      d(12, 'rd_pm_report_sent_date', 'Report Sent Date & Time', 'text',
          dep: 'rd_pm_report_sent'),
      d(13, 'rd_viscera_fsl', 'Viscera Sent to FSL', 'checkbox',
          dep: 'rd_postmortem', config: {'pairs_with': 'rd_viscera_fsl_date'}),
      d(14, 'rd_viscera_fsl_date', 'Viscera Sent Date & Time', 'text',
          dep: 'rd_viscera_fsl'),
      d(15, 'rd_fsl_report', 'FSL Report Received', 'checkbox',
          dep: 'rd_viscera_fsl', config: {'pairs_with': 'rd_fsl_report_date'}),
      d(16, 'rd_fsl_report_date', 'FSL Report Date & Time', 'text',
          dep: 'rd_fsl_report'),
    ];
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: DynamicRepeatingGroupWidget(
            fieldDef: const DynamicFieldDef(
              fieldDefId: 2386,
              fieldKey: 'rd_deceased_persons',
              fieldLabel: 'Deceased Persons',
              fieldSource: 'custom',
              fieldType: 'repeating_group',
              isRequired: false,
              displayOrder: 2090,
              fieldConfig: {'card_columns': 4},
            ),
            childFields: kids,
            value: const [
              {'rd_postmortem': 'Yes', 'rd_viscera_fsl': 'Yes'}
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    Rect cell(String k) =>
        tester.getRect(find.byKey(ValueKey('card_cell_0_$k')));
    Rect tick(String k) =>
        tester.getRect(find.byKey(ValueKey('card_check_0_$k')));
    final caste = cell('rd_deceased_caste');
    final addr = cell('rd_deceased_address');
    expect(addr.top, caste.top);
    expect(addr.width, closeTo(caste.width, 1));
    // Its hint stays on one line: the box is as high as Caste's
    double boxH(String k) => tester
        .getSize(find
            .descendant(
                of: find.byKey(ValueKey('card_cell_0_$k')),
                matching: find.byType(InputDecorator))
            .first)
        .height;
    expect(boxH('rd_deceased_address'), boxH('rd_deceased_caste'));
    // Tick fields are bordered tiles: a ticked one (date pill) and an
    // unticked one (lock pill) are the same height, level on their line
    double pillH(String k) =>
        tester.getSize(find.byKey(ValueKey('card_cell_0_$k'))).height;
    expect(pillH('rd_postmortem_date'), pillH('rd_fsl_report_date'));
    expect(cell('rd_postmortem_date').top, cell('rd_fsl_report_date').top);
    // A tile is exactly as high as a field (label and box): Caste's
    Rect tile(String k) =>
        tester.getRect(find.byKey(ValueKey('card_tile_0_$k')));
    expect(tile('rd_postmortem').height, closeTo(caste.height, 0.01));
    expect(tile('rd_fsl_report').height, closeTo(caste.height, 0.01));
    expect(find.text('Tick to unlock'), findsWidgets);
    expect(cell('rd_deceased_occupation').top, caste.top);
    // The four ticks make the third line, right under it
    final line = tick('rd_postmortem').top;
    expect(line, greaterThan(addr.bottom));
    for (final k in ['rd_pm_report_sent', 'rd_viscera_fsl', 'rd_fsl_report']) {
      expect(tick(k).top, line, reason: k);
    }
    expect(tester.takeException(), isNull);
  });
}

bool _isYes(dynamic v) =>
    v == true || const {"yes", "true"}.contains(v?.toString().toLowerCase());
