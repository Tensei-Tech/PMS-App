import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/utils/app_constants.dart';
import 'package:khakhi_diary/utils/case_visibility.dart';

void main() {
  group('Admin roles see every case of their area', () {
    test('every admin role is in the list', () {
      for (final role in [
        'state_super_admin',
        'district_admin',
        'city_admin',
        'division_admin',
        'station_head',
      ]) {
        expect(CaseVisibility.adminRoles, contains(role), reason: role);
      }
      expect(CaseVisibility.adminRoles, isNot(contains('officer')));
    });

    test("a District Admin's 'SP/Addl. SP' is a senior SP-level rank", () {
      expect(SeniorOfficerRoles.canSwitchLocation('SP/Addl. SP'), isTrue);
      expect(SeniorOfficerRoles.isSpLevel('SP/Addl. SP'), isTrue);
      expect(
        CaseVisibility.resolveMode(
          designation: 'SP/Addl. SP',
          stationCaseViewGranted: false,
          isViewingOtherStation: false,
        ),
        CaseVisibilityMode.stationWide,
      );
    });

    test('ranks match without case, spaces or dots', () {
      expect(SeniorOfficerRoles.isCpLevel('Jt.CP'), isTrue);
      expect(SeniorOfficerRoles.isCpLevel('JT. CP'), isTrue);
      expect(SeniorOfficerRoles.isSpLevel('Addl.SP'), isTrue);
      expect(SeniorOfficerRoles.canSwitchLocation('HC'), isFalse);
    });

    test('a constable still sees only their own cases', () {
      expect(
        CaseVisibility.resolveMode(
          designation: 'PC',
          stationCaseViewGranted: false,
          isViewingOtherStation: false,
        ),
        CaseVisibilityMode.ownCasesOnly,
      );
    });
  });
}
