// lib/utils/police_rbac_helper.dart
// Centralized Role-Based Access Control (RBAC) engine for Maharashtra Police hierarchy.

import '../modules/core/models/base_record.dart';
import '../providers/auth_provider.dart';
import 'app_constants.dart';

enum PoliceRoleTier {
  /// Tier 1: PC, NPC, HC, ASI, PSI, API, regular PI (Non-incharge)
  regularOfficer,

  /// Tier 2: PI (Incharge) / Senior PI / SHO
  stationIncharge,

  /// Tier 3: ACP (Cities) / Dy. SP, SDPO, ASP (Districts)
  divisionHead,

  /// Tier 4: DCP, SP, Addl. CP, Addl. SP, Jt. CP, CP
  districtLeadership,

  /// Tier 5: IT Administrator / HQ Console
  superAdmin,
}

class PoliceRbacHelper {
  PoliceRbacHelper._();

  /// Returns the matching [PoliceRoleTier] for the logged-in officer.
  static PoliceRoleTier getTier(AuthProvider auth) {
    final role = auth.role.trim().toLowerCase();
    if (auth.isAdmin ||
        role == 'master_admin' ||
        role == 'state_super_admin' ||
        role == 'super_admin' ||
        role == 'admin') {
      return PoliceRoleTier.superAdmin;
    }

    if (role == 'district_admin' ||
        role == 'city_admin' ||
        role == 'sp' ||
        role == 'cp' ||
        role == 'dcp') {
      return PoliceRoleTier.districtLeadership;
    }

    if (role == 'division_admin') {
      return PoliceRoleTier.divisionHead;
    }

    final designation = auth.designation.trim().toLowerCase();

    // Tier 4: Top leadership (CP, Jt. CP, Addl. CP, DCP, SP, Addl. SP)
    if (SeniorOfficerRoles.isCpLevel(auth.designation) ||
        SeniorOfficerRoles.isSpLevel(auth.designation)) {
      if (designation != 'acp' &&
          designation != 'dy. sp' &&
          designation != 'dysp' &&
          designation != 'sdpo' &&
          designation != 'asp') {
        return PoliceRoleTier.districtLeadership;
      }
    }

    // Tier 3: Division heads (ACP, Dy. SP, SDPO, ASP)
    if (designation == 'acp' ||
        designation.contains('assistant commissioner') ||
        designation == 'dy. sp' ||
        designation == 'dysp' ||
        designation == 'sdpo' ||
        designation == 'asp' ||
        designation.contains('deputy superintendent') ||
        designation.contains('assistant superintendent')) {
      return PoliceRoleTier.divisionHead;
    }

    // Tier 2: Station in-charge (Sr. PI / SHO or marked in designation/role)
    if (designation == 'sr. pi' ||
        designation == 'senior police inspector' ||
        designation == 'senior pi' ||
        designation == 'pi' ||
        designation == 'police inspector' ||
        designation.contains('incharge') ||
        designation.contains('sho') ||
        role == 'station_admin' ||
        role == 'station_head' ||
        auth.isSupervisor) {
      return PoliceRoleTier.stationIncharge;
    }

    // Tier 1: Regular field officer / investigating officer
    return PoliceRoleTier.regularOfficer;
  }

  /// Returns true if the officer is above Police Station / Police Inspector (PL) level.
  /// (i.e. Division Heads: ACP/SDPO/Dy.SP, District Leadership: SP/DCP/CP, and Admins).
  static bool isAbovePlLevel(AuthProvider auth) {
    final tier = getTier(auth);
    return tier == PoliceRoleTier.divisionHead ||
        tier == PoliceRoleTier.districtLeadership ||
        tier == PoliceRoleTier.superAdmin;
  }

  /// Roles that head a police station (as the backend's STATION_ROLES). The
  /// role makes the head, whatever their rank: PI, API or PSI.
  static const stationHeadRoles = {
    'station_head',
    'station_admin',
    'pi',
    'sho'
  };

  /// Whether [auth] heads [stationName]: a station-head role, posted there
  /// (own station or an additional one). A blank [stationName] counts as
  /// theirs: the lists a head sees are already only their station's.
  static bool isStationHeadOf(String? stationName, AuthProvider auth) {
    if (!stationHeadRoles.contains(auth.roleId.trim().toLowerCase())) {
      return false;
    }
    final station = (stationName ?? '').trim().toLowerCase();
    if (station.isEmpty) return true;
    return [auth.stationName, ...auth.additionalStations]
        .any((s) => s.trim().toLowerCase() == station);
  }

  /// CORE RULE: the station head edits every record of their station; every
  /// other officer (PSI, ASI, HC, NPC, PC, ... and admins above the station)
  /// sees the station's records but edits only the ones they created.
  static bool canEditRecord(ModuleRecord record, AuthProvider auth) =>
      canEdit(record.createdBy, record.stationName, auth);

  /// [canEditRecord] for screens that hold a record as a map.
  static bool canEdit(
          String? createdBy, String? stationName, AuthProvider auth) =>
      isCreatedBy(createdBy, auth) || isStationHeadOf(stationName, auth);

  /// Only the creator deletes a record (the station head too).
  static bool canDeleteRecord(ModuleRecord record, AuthProvider auth) =>
      isCreatedBy(record.createdBy, auth);

  /// Whether [createdBy] (a case's `created_by`: the creator's uid, or their
  /// name on older records) is the signed-in officer. For screens that hold
  /// a case as a map instead of a [ModuleRecord].
  static bool isCreatedBy(String? createdBy, AuthProvider auth) =>
      isCreator(createdBy, uid: auth.uid, name: auth.displayName);

  /// The rule behind [isCreatedBy]: [createdBy] matches the officer's [uid],
  /// or their [name] (older records). Nobody owns a record with no creator,
  /// and the 'Officer' placeholder shown before a name loads matches nothing.
  static bool isCreator(String? createdBy,
      {required String uid, String name = ''}) {
    final creator = (createdBy ?? '').trim();
    if (creator.isEmpty) return false;
    final id = uid.trim();
    if (id.isNotEmpty && creator == id) return true;
    final n = name.trim().toLowerCase();
    return n.isNotEmpty && n != 'officer' && creator.toLowerCase() == n;
  }

  /// 🔔 Whether [auth] officer has authority to send reminders/directives to IOs.
  /// Allowed for: Station In-charge (Sr. PI), Division Heads (ACP / Dy. SP),
  /// District Leadership (DCP / SP / CP), and Admin.
  static bool canSendReminder(AuthProvider auth) {
    if (auth.isAdmin) return true;
    final tier = getTier(auth);
    return tier == PoliceRoleTier.stationIncharge ||
        tier == PoliceRoleTier.divisionHead ||
        tier == PoliceRoleTier.districtLeadership;
  }

  /// 🔄 Whether [auth] officer has authority to switch between police stations.
  /// Allowed for: ACP and above (ACP, Dy. SP, DCP, SP, CP) and Admin.
  static bool canSwitchStation(AuthProvider auth) {
    if (auth.isAdmin) return true;
    final tier = getTier(auth);
    return tier == PoliceRoleTier.divisionHead ||
        tier == PoliceRoleTier.districtLeadership;
  }

  /// User-facing label for the active role tier.
  static String getRoleLabel(PoliceRoleTier tier) {
    switch (tier) {
      case PoliceRoleTier.regularOfficer:
        return 'Investigating Officer';
      case PoliceRoleTier.stationIncharge:
        return 'Station In-charge';
      case PoliceRoleTier.divisionHead:
        return 'Division Head';
      case PoliceRoleTier.districtLeadership:
        return 'Executive Leadership';
      case PoliceRoleTier.superAdmin:
        return 'Super Admin';
    }
  }
}
