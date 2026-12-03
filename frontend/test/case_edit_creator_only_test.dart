import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/utils/police_rbac_helper.dart';

// Every role, officer to admin: Edit and Delete show only on the cases the
// signed-in officer created.
void main() {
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
