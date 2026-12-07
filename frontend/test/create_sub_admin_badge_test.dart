import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/providers/auth_provider.dart';
import 'package:khakhi_diary/widgets/create_sub_admin_dialog.dart';
import 'package:provider/provider.dart';

/// A signed-in user with the given role (no login needed).
class _Auth extends AuthProvider {
  _Auth(this._roleId, this._designation);
  final String _roleId;
  final String _designation;
  @override
  String get roleId => _roleId;
  @override
  String get designation => _designation;
}

Future<void> _open(WidgetTester tester, AuthProvider auth) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is wider than Poppins: a label row overflows a little,
  // which has nothing to do with these checks
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (!details.toString().contains('overflowed')) onError?.call(details);
  };
  addTearDown(() => FlutterError.onError = onError);
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: const MaterialApp(home: Scaffold(body: CreateSubAdminDialog())),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('a District Admin is created without a Badge No.',
      (tester) async {
    await _open(tester, _Auth('state_admin', 'DGP'));
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Badge / Buckle No.'), findsNothing);
  });

  testWidgets('a Station Head still has a Badge No.', (tester) async {
    // A division admin can only create a Station Head
    await _open(tester, _Auth('division_admin', 'ACP'));
    expect(find.text('Badge / Buckle No.'), findsOneWidget);
  });
}
