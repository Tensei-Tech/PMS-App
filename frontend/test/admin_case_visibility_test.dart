import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/modules/core/models/base_record.dart';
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

    test('PC to ASI and PSI to PI see their whole station', () {
      for (final rank in ['PC', 'NPC', 'HC', 'PN', 'ASI', 'PSI', 'API', 'PI']) {
        expect(
          CaseVisibility.resolveMode(
            designation: rank,
            stationCaseViewGranted: false,
            isViewingOtherStation: false,
          ),
          CaseVisibilityMode.stationWide,
          reason: rank,
        );
      }
    });

    ModuleRecord murder(String station) => ModuleRecord(
          id: '1',
          moduleKey: 'form_1_5',
          title: 'Murder',
          caseNumber: '1/2026',
          description: '',
          complainant: '',
          accused: '',
          location: '',
          incidentDate: DateTime(2026, 12, 1),
          priority: 'High',
          status: 'Open',
          assignedOfficer: '',
          createdBy: 'station-head-uid',
          stationName: station,
        );

    test("an HC sees the station head's case of their own station", () {
      final visible = CaseVisibility.filterRecords(
        [murder('Kamptee Police Station'), murder('Other Police Station')],
        uid: 'hc-uid',
        mode: CaseVisibility.resolveMode(
          designation: 'HC',
          stationCaseViewGranted: false,
          isViewingOtherStation: false,
        ),
        stationName: 'Kamptee Police Station',
      );
      expect(visible.map((r) => r.stationName), ['Kamptee Police Station']);
    });
  });
}
