// Font preload: never throws and gives up after its time limit, so a slow
// or offline network can't keep the app from opening.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:khakhi_diary/utils/font_preloader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('returns without throwing when the fonts cannot load', () async {
    final watch = Stopwatch()..start();
    await preloadAppFonts(timeout: const Duration(milliseconds: 300));
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('covers the weights the app draws', () {
    expect(preloadedFontWeights.length, 5);
  });
}
