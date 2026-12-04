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

  /// CORE RULE, for every role (officer up to admin): a case can be edited
  /// or deleted only by the officer who created it. Everyone else who can
  /// see the case gets it read-only, with no Edit or Delete button.
  static bool canEditRecord(ModuleRecord record, AuthProvider auth) =>
      isCreatedBy(record.createdBy, auth);

  /// Same rule as [canEditRecord]: only the creator deletes a case.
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
