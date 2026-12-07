// Sidebar "Switch Policestation": only CP- and SP-level officers get it;
// station-level ranks (PSI, API, PI, Sr. PI) do not.
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/utils/app_constants.dart';

void main() {
  test('station-level ranks do not get Switch Policestation', () {
    for (final d in ['PSI', 'API', 'PI', 'Sr. PI', 'HC', 'PC', '']) {
      expect(SeniorOfficerRoles.showsStationSwitcher(d), isFalse, reason: d);
    }
  });

  test('CP and SP level officers keep Switch Policestation', () {
    for (final d in [
      'CP',
      'Jt. CP',
      'DCP',
      'ACP',
      'SP',
      'Addl. SP',
      'Dy. SP'
    ]) {
      expect(SeniorOfficerRoles.showsStationSwitcher(d), isTrue, reason: d);
    }
  });
}
