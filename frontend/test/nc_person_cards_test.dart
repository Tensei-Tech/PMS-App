// test/nc_person_cards_test.dart
// N.C. Complainant as a compact person card, three fields per line
// (migration 0256: field_config card_columns 3 on nc_complainants; Address
// card_span 2, after Aadhaar).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:khakhi_diary/widgets/dynamic_form/dynamic_control_factory.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_field_model.dart';

DynamicFieldDef _f(int id, String key, String label, String type,
        {String? parent, Map<String, dynamic>? cfg}) =>
    DynamicFieldDef(
      fieldDefId: id,
      fieldKey: key,
      fieldLabel: label,
      fieldSource: 'custom',
      fieldType: type,
      isRequired: false,
      displayOrder: id,
      parentFieldKey: parent,
      fieldConfig: cfg,
    );

DynamicFieldDef _k(int id, String key, String label, String type,
        {Map<String, dynamic>? cfg}) =>
    _f(id, key, label, type, parent: 'nc_complainants', cfg: cfg);

final _list = _f(50, 'nc_complainants', 'Complainant', 'repeating_group',
    cfg: {'card_columns': 3});
final _kids = [
  _k(51, 'nc_cmp_name', 'Name', 'text'),
  _k(52, 'nc_cmp_age', 'Age', 'number'),
  _k(53, 'nc_cmp_gender', 'Gender', 'text'),
  _k(54, 'nc_cmp_cast', 'Caste', 'text'),
  _k(55, 'nc_cmp_profession', 'Profession', 'text'),
  _k(56, 'nc_cmp_mobile', 'Mobile Number', 'mobile'),
  // As 0256 leaves them: Aadhaar, then Address across two columns
  _k(57, 'nc_cmp_aadhaar', 'Aadhar Card Number', 'text'),
  _k(58, 'nc_cmp_address', 'Address', 'textarea', cfg: {'card_span': 2}),
];

void main() {
  testWidgets('Complainant card: three fields per line on a wide screen',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicControlFactory(
            fieldDef: _list,
            value: const [
              {'nc_cmp_name': 'Suresh K'},
            ],
            allFields: [_list, ..._kids],
            formValues: const {},
            onChanged: (_) {},
            onMultiFieldChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    double top(String label) =>
        tester.getTopLeft(find.text(label, findRichText: true).first).dy;
    double left(String label) =>
        tester.getTopLeft(find.text(label, findRichText: true).first).dx;

    // Line 1: Name | Age | Gender
    for (final l in ['Age', 'Gender']) {
      expect(top(l), top('Name'), reason: l);
    }
    expect(left('Name') < left('Age'), isTrue);
    expect(left('Age') < left('Gender'), isTrue);
    // Line 2: Caste | Profession | Mobile Number, columns under line 1
    expect(top('Caste'), greaterThan(top('Name')));
    for (final l in ['Profession', 'Mobile Number']) {
      expect(top(l), top('Caste'), reason: l);
    }
    expect(left('Caste'), closeTo(left('Name'), 1));
    expect(left('Profession'), closeTo(left('Age'), 1));
    expect(left('Mobile Number'), closeTo(left('Gender'), 1));
    // Line 3: Aadhaar | Address, the address in the last two columns
    expect(top('Aadhar Card Number'), greaterThan(top('Caste')));
    expect(top('Address'), top('Aadhar Card Number'));
    expect(left('Aadhar Card Number'), closeTo(left('Name'), 1));
    expect(left('Address'), closeTo(left('Age'), 1));
  });

  nonApplicantTests();
}

// Non Applicant as 0257 leaves it: open from the start, four per line,
// Address one column
DynamicFieldDef _n(int id, String key, String label, String type,
        {Map<String, dynamic>? cfg}) =>
    _f(id, key, label, type, parent: 'nc_non_applicants', cfg: cfg);

final _naList = _f(60, 'nc_non_applicants', 'Non Applicant', 'repeating_group',
    cfg: {'card_columns': 4, 'start_with_one_row': true});
final _naKids = [
  _n(61, 'nc_na_name', 'Name', 'text'),
  _n(62, 'nc_na_age', 'Age', 'number'),
  _n(63, 'nc_na_gender', 'Gender', 'text'),
  _n(64, 'nc_na_cast', 'Caste', 'text'),
  _n(65, 'nc_na_profession', 'Profession', 'text'),
  _n(66, 'nc_na_mobile', 'Mobile Number', 'mobile'),
  _n(67, 'nc_na_aadhaar', 'Aadhar Card Number', 'text'),
  _n(68, 'nc_na_address', 'Address', 'textarea', cfg: {'card_span': 1}),
];

void nonApplicantTests() {
  testWidgets(
      'Non Applicant: the first card is open without Add, four per line',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DynamicControlFactory(
            fieldDef: _naList,
            value: const [], // a new N.C.: nothing saved yet
            allFields: [_naList, ..._naKids],
            formValues: const {},
            onChanged: (_) {},
            onMultiFieldChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    double top(String label) =>
        tester.getTopLeft(find.text(label, findRichText: true).first).dy;
    double left(String label) =>
        tester.getTopLeft(find.text(label, findRichText: true).first).dx;

    // Open from the start: its fields show, no "added yet" message
    expect(find.textContaining('added yet'), findsNothing);
    expect(find.text('Name', findRichText: true), findsOneWidget);
    // Line 1: Name | Age | Gender | Caste
    for (final l in ['Age', 'Gender', 'Caste']) {
      expect(top(l), top('Name'), reason: l);
    }
    // Line 2: Profession | Mobile Number | Aadhaar | Address, under line 1
    expect(top('Profession'), greaterThan(top('Name')));
    for (final l in ['Mobile Number', 'Aadhar Card Number', 'Address']) {
      expect(top(l), top('Profession'), reason: l);
    }
    expect(left('Profession'), closeTo(left('Name'), 1));
    expect(left('Mobile Number'), closeTo(left('Age'), 1));
    expect(left('Aadhar Card Number'), closeTo(left('Gender'), 1));
    expect(left('Address'), closeTo(left('Caste'), 1));
  });
}
