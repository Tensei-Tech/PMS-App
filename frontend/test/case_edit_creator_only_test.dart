import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/modules/core/models/base_record.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/utils/police_rbac_helper.dart';

// An officer edits and deletes only the cases they created. The station head
// (PI, API or PSI: the role makes the head) also edits every case of their
// station, but deletes only their own.
class _Officer extends AuthProvider {
  _Officer(this._uid, this._role, {this.rank = 'PC'});
  final String _uid;
  final String _role;
  final String rank;
  @override
  String get uid => _uid;
  @override
  String get roleId => _role;
  @override
  String get designation => rank;
  @override
  String get stationName => 'Sadar Police Station';
  @override
  List<String> get additionalStations => const [];
}

ModuleRecord _case(
        {String createdBy = 'creator',
        String station = 'Sadar Police Station'}) =>
    ModuleRecord.fromMap({
      'id': 'c1',
      'title': 'CR 1',
      'created_by': createdBy,
      'station_name': station,
    });

void main() {
  group('The station head edits the whole station', () {
    for (final rank in ['PI', 'API', 'PSI']) {
      test('a $rank station head edits a case they did not create', () {
        final head = _Officer('head', 'station_head', rank: rank);
        expect(PoliceRbacHelper.canEditRecord(_case(), head), isTrue);
        expect(PoliceRbacHelper.canDeleteRecord(_case(), head), isFalse);
      });
    }

    test('but not a case of another station', () {
      final head = _Officer('head', 'station_head', rank: 'PI');
      expect(
          PoliceRbacHelper.canEditRecord(
              _case(station: 'Kothrud Police Station'), head),
          isFalse);
    });

    test('PSI to PC of the station edit only their own cases', () {
      for (final rank in ['PSI', 'ASI', 'HC', 'NPC', 'PC']) {
        final officer = _Officer('me', 'officer', rank: rank);
        expect(PoliceRbacHelper.canEditRecord(_case(), officer), isFalse,
            reason: rank);
        expect(PoliceRbacHelper.canEditRecord(_case(createdBy: 'me'), officer),
            isTrue,
            reason: rank);
        expect(
            PoliceRbacHelper.canDeleteRecord(_case(createdBy: 'me'), officer),
            isTrue,
            reason: rank);
      }
    });

    test('hub records held as maps follow the same rule', () {
      final head = _Officer('head', 'station_head');
      final pc = _Officer('me', 'officer');
      expect(PoliceRbacHelper.canEdit('creator', 'sadar police station', head),
          isTrue);
      expect(PoliceRbacHelper.canEdit('creator', 'Sadar Police Station', pc),
          isFalse);
      expect(
          PoliceRbacHelper.canEdit('me', 'Sadar Police Station', pc), isTrue);
    });
  });

  group('Only the creator edits or deletes a case', () {
    test('the creator, by uid', () {
      expect(PoliceRbacHelper.isCreator('uid-1', uid: 'uid-1'), isTrue);
      expect(PoliceRbacHelper.isCreator(' uid-1 ', uid: 'uid-1'), isTrue);
    });

    test('anyone else, whatever their role, is read-only', () {
      expect(PoliceRbacHelper.isCreator('uid-1', uid: 'uid-2'), isFalse);
      expect(
        PoliceRbacHelper.isCreator('uid-1',
            uid: 'nagpur-admin', name: 'Nagpur'),
        isFalse,
      );
    });

    test('older records that hold the creator name', () {
      expect(
        PoliceRbacHelper.isCreator('Ramesh Patil',
            uid: 'u', name: 'ramesh patil'),
        isTrue,
      );
    });

    test('a record with no creator belongs to nobody', () {
      expect(PoliceRbacHelper.isCreator('', uid: 'uid-1'), isFalse);
      expect(PoliceRbacHelper.isCreator(null, uid: 'uid-1'), isFalse);
      expect(PoliceRbacHelper.isCreator('', uid: ''), isFalse);
    });

    test("the 'Officer' name placeholder matches nothing", () {
      expect(
        PoliceRbacHelper.isCreator('Officer', uid: 'u', name: 'Officer'),
        isFalse,
      );
    });
  });
}
