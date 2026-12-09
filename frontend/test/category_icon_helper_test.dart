import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/screens/form_i_v_selection_screen.dart';
import 'package:khakhi_diary/utils/app_constants.dart';
import 'package:khakhi_diary/utils/category_icon_helper.dart';

void main() {
  group('CategoryIconHelper crime icon mappings', () {
    test('murder category variants resolve to assets/icons/murder.svg', () {
      const variants = [
        'murder',
        'attempt to murder',
        'att to murder',
        'murder/attempt to murder',
        'Murder',
        'Attempt to Murder',
      ];
      for (final v in variants) {
        expect(CategoryIconHelper.getSvgPath(v), 'assets/icons/murder.svg',
            reason: 'Failed for variant: $v');
      }
    });

    test('dacoity category variants resolve to assets/icons/dacoity.svg', () {
      const variants = [
        'dacoity',
        'decoity',
        'pro of dacoity',
        'pro of decoity',
        'dacoity/robbery',
        'Dacoity',
      ];
      for (final v in variants) {
        expect(CategoryIconHelper.getSvgPath(v), 'assets/icons/dacoity.svg',
            reason: 'Failed for variant: $v');
      }
    });

    test(
        'chain snatching and chain robbery variants resolve to assets/icons/chain_snatching.svg',
        () {
      const variants = [
        'chain snatching',
        'chainsnatching',
        'chain snatch',
        'chain robbery',
        'chain robery',
        'Chain Snatching',
        'Chain Robbery',
      ];
      for (final v in variants) {
        expect(CategoryIconHelper.getSvgPath(v),
            'assets/icons/chain_snatching.svg',
            reason: 'Failed for variant: $v');
      }
    });

    test('all resolved SVG asset files physically exist on disk', () {
      const categories = [
        'murder',
        'dacoity',
        'chain snatching',
        'theft',
        'hurt',
        'missing',
        'elearning',
        'E-Learning',
        'nafis',
        'Fingerprint',
        'NAFIS/Fingerprint',
        'hbt',
        'House Breaking',
        'riot',
        'Riot',
        'it act',
        'COIN',
        'DAR/IRAD',
        'IRADDAR',
        'cheating',
        'Cheating',
        'Cheating/CBT',
        'cbt',
      ];
      for (final cat in categories) {
        final path = CategoryIconHelper.getSvgPath(cat);
        expect(path, isNotNull, reason: 'Expected SVG path for $cat');
        final file = File(path!);
        expect(file.existsSync(), isTrue,
            reason: 'Expected $path to exist on disk');
      }
    });

    test(
        'ServiceData.dashboardTools maps fingerprint, elearning, and DAR/IRAD SVGs',
        () {
      final nafis =
          ServiceData.dashboardTools.firstWhere((t) => t.moduleKey == 'nafis');
      final elearning = ServiceData.dashboardTools
          .firstWhere((t) => t.moduleKey == 'elearning');
      final dar =
          ServiceData.dashboardTools.firstWhere((t) => t.moduleKey == 'dar');
      expect(nafis.assetPath, 'assets/icons/fingerprint.svg');
      expect(elearning.assetPath, 'assets/icons/elearning.svg');
      expect(dar.assetPath, 'assets/icons/IRADDAR.svg');
    });

    testWidgets('new and updated SVG icons render cleanly without exceptions',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                CategoryIconHelper.buildWidget('e-learning',
                    color: Colors.indigo),
                CategoryIconHelper.buildWidget('nafis', color: Colors.indigo),
                CategoryIconHelper.buildWidget('hbt', color: Colors.indigo),
                CategoryIconHelper.buildWidget('it act', color: Colors.indigo),
                CategoryIconHelper.buildWidget('riot', color: Colors.indigo),
                CategoryIconHelper.buildWidget('coin', color: Colors.indigo),
                CategoryIconHelper.buildWidget('dar/irad',
                    color: Colors.indigo),
                CategoryIconHelper.buildWidget('cheating',
                    color: Colors.indigo),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(8));
    });

    testWidgets(
        'CategoryGridCard scales icon badge cleanly to fill wide and compact card slots',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 260,
                  height: 82,
                  child: CategoryGridCard(
                    category: 'Cheating',
                    rawCategory: 'Cheating',
                    icon: Icons.description_rounded,
                    count: 2,
                    isAll: false,
                    onTap: () {},
                  ),
                ),
                SizedBox(
                  width: 112,
                  height: 76,
                  child: CategoryGridCard(
                    category: 'Theft',
                    rawCategory: 'Theft',
                    icon: Icons.security_rounded,
                    count: 1,
                    isAll: false,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final svgs = find.byType(SvgPicture);
      expect(svgs, findsNWidgets(2));
      final wideIcon = tester.getSize(svgs.at(0));
      final compactIcon = tester.getSize(svgs.at(1));
      expect(wideIcon.height, greaterThanOrEqualTo(33));
      expect(wideIcon.height, lessThanOrEqualTo(36));
      expect(compactIcon.height, greaterThanOrEqualTo(20));
    });
  });
}
