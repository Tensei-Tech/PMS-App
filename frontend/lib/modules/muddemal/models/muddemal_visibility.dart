// Which Muddemal records an officer may see: the same police station
// hierarchy as the case pages (CaseVisibility). PC, NPC, HC, PN and ASI see
// only their own cases unless granted station view; PSI and above, senior
// officers and admins see every case of their station or area.

import '../../../providers/auth_provider.dart';
import '../../../utils/case_visibility.dart';
import 'muddemal_models.dart';

class MuddemalVisibility {
  MuddemalVisibility._();

  static bool _sameStation(AuthProvider auth, String station) {
    final active = auth.activeStation.trim().toLowerCase();
    if (auth.isSupervisor || active.isEmpty || active == 'all') return true;
    final s = station.trim().toLowerCase();
    return s.isEmpty || s == active;
  }

  static bool _isOwn(AuthProvider auth, Iterable<String?> uids, String? io) {
    final uid = auth.uid.trim();
    if (uid.isNotEmpty && uids.any((u) => (u ?? '').trim() == uid)) {
      return true;
    }
    final name = auth.displayName.trim().toLowerCase();
    return name.isNotEmpty && (io ?? '').trim().toLowerCase() == name;
  }

  static bool _ownOnly(AuthProvider auth) =>
      CaseVisibility.resolveFor(auth) == CaseVisibilityMode.ownCasesOnly;

  /// A property: its station, then (own-cases ranks) whether its case is the
  /// officer's: IO, assigned officer or creator
  static bool property(AuthProvider auth, MuddemalPropertyItem p) {
    if (!_sameStation(auth, p.stationName)) return false;
    if (!_ownOnly(auth)) return true;
    final uids = p.raw['case_officer_uids'];
    return _isOwn(
        auth, uids is List ? uids.map((u) => '$u') : const [], p.ioName);
  }

  /// A register, for the Add Property form's register picker
  static bool register(AuthProvider auth, MuddemalRegisterHeader r) {
    if (!_sameStation(auth, r.stationName)) return false;
    if (!_ownOnly(auth)) return true;
    return _isOwn(auth, [r.ioId], r.ioName);
  }
}
