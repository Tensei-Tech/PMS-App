// lib/screens/pms_splash_screen.dart
// Animated splash shown when the app opens, while the sign-in is checked.
// Three styles:
//   shieldDraw  – a gold line draws the shield, then "Police" /
//                 "Management" / "System" rise word by word, one per line.
//   beaconDrop  – red and blue beacon lights flash, the badge drops in.
//   wordsMerge  – "Safe", "Swift", "Secure" fly in and become the badge.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';

enum SplashStyle { shieldDraw, beaconDrop, wordsMerge }

/// The splash style the app shows. Change this one line to switch styles.
const SplashStyle kAppSplashStyle = SplashStyle.shieldDraw;

/// Reads a style name, such as the `?splash=` web link value
/// (`shield`, `beacon` or `words`). Unknown values give [fallback].
SplashStyle splashStyleFrom(
  String? value, {
  SplashStyle fallback = kAppSplashStyle,
}) {
  switch ((value ?? '').trim().toLowerCase()) {
    case 'shield':
    case 'shielddraw':
    case 'j':
      return SplashStyle.shieldDraw;
    case 'beacon':
    case 'beacondrop':
    case 'k':
      return SplashStyle.beaconDrop;
    case 'words':
    case 'wordsmerge':
    case 'l':
      return SplashStyle.wordsMerge;
    default:
      return fallback;
  }
}

/// The splash style for this launch: the `?splash=` link value on web,
/// otherwise [kAppSplashStyle].
SplashStyle launchSplashStyle() {
  try {
    return splashStyleFrom(Uri.base.queryParameters['splash']);
  } catch (_) {
    return kAppSplashStyle;
  }
}

/// The shield outline used by the PMS logo (same shape as [AppLogo]).
Path pmsShieldPath(Size size) {
  final w = size.width;
  final h = size.height;
  return Path()
    ..moveTo(w * 0.5, h * 0.05)
    ..quadraticBezierTo(w * 0.85, h * 0.05, w * 0.95, h * 0.15)
    ..lineTo(w * 0.95, h * 0.5)
    ..quadraticBezierTo(w * 0.95, h * 0.85, w * 0.5, h * 0.98)
    ..quadraticBezierTo(w * 0.05, h * 0.85, w * 0.05, h * 0.5)
    ..lineTo(w * 0.05, h * 0.15)
    ..quadraticBezierTo(w * 0.15, h * 0.05, w * 0.5, h * 0.05)
    ..close();
}

class PmsSplashScreen extends StatefulWidget {
  final SplashStyle style;

  /// Called once the animation has played.
  final VoidCallback? onFinished;

  final Duration duration;

  const PmsSplashScreen({
    super.key,
    this.style = kAppSplashStyle,
    this.onFinished,
    this.duration = const Duration(milliseconds: 3200),
  });

  @override
  State<PmsSplashScreen> createState() => _PmsSplashScreenState();
}

class _PmsSplashScreenState extends State<PmsSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    // Respect "reduce motion": show the final frame and move on quickly.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
      Future<void>.delayed(const Duration(milliseconds: 600), _finish);
    } else {
      _c.forward();
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tagline = AppLocalizations.of(context)?.safeSwiftSecure ??
        'Safe • Swift • Secure';
    return Scaffold(
      key: const Key('pms-splash'),
      backgroundColor: widget.style == SplashStyle.beaconDrop
          ? AppColors.navyDark
          : AppColors.navyMid,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          switch (widget.style) {
            case SplashStyle.shieldDraw:
              return _ShieldDraw(t: t, tagline: tagline);
            case SplashStyle.beaconDrop:
              return _BeaconDrop(t: t);
            case SplashStyle.wordsMerge:
              return _WordsMerge(t: t, tagline: tagline);
          }
        },
      ),
    );
  }
}

// ── helpers ──────────────────────────────────────────────────────────────

/// Progress of [t] inside the window [start]..[end], eased by [curve].
double _seg(double t, double start, double end,
    [Curve curve = Curves.easeOut]) {
  if (t <= start) return 0;
  if (t >= end) return 1;
  return curve.transform((t - start) / (end - start));
}

/// Fades and slides a child up as [p] goes 0 → 1.
Widget _rise(double p, Widget child, {double dy = 14}) => Opacity(
      opacity: p.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, (1 - p) * dy), child: child),
    );

TextStyle _title(double size) => GoogleFonts.poppins(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      letterSpacing: size * 0.18,
    );

TextStyle _sub(Color color) => GoogleFonts.poppins(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: color,
      letterSpacing: 0.4,
    );

const _lavender = Color(0xFFC5CAE9);

// ── J4 · the shield draws itself ─────────────────────────────────────────
//
// Built to match the approved J4 design: a pointed gold shield draws itself,
// fills navy, a sharp gold star pops in, then "Police" / "Management" /
// "System" rise one word per line (all white), the tagline, the gold loading
// bar and the "Maharashtra Police" footer.

/// The J4 shield outline, in a 100 x 110 box (pointed top, curved base).
Path j4ShieldPath(Size size) {
  final sx = size.width / 100;
  final sy = size.height / 110;
  return Path()
    ..moveTo(50 * sx, 6 * sy)
    ..lineTo(90 * sx, 20 * sy)
    ..lineTo(90 * sx, 52 * sy)
    ..cubicTo(90 * sx, 78 * sy, 72 * sx, 96 * sy, 50 * sx, 104 * sy)
    ..cubicTo(28 * sx, 96 * sy, 10 * sx, 78 * sy, 10 * sx, 52 * sy)
    ..lineTo(10 * sx, 20 * sy)
    ..close();
}

/// The J4 five-point star, in the same 100 x 110 box.
Path j4StarPath(Size size) {
  final sx = size.width / 100;
  final sy = size.height / 110;
  const pts = [
    [50.0, 34.0],
    [55.5, 45.5],
    [68.0, 47.0],
    [58.8, 55.6],
    [61.2, 68.0],
    [50.0, 61.8],
    [38.8, 68.0],
    [41.2, 55.6],
    [32.0, 47.0],
    [44.5, 45.5],
  ];
  final path = Path()..moveTo(pts[0][0] * sx, pts[0][1] * sy);
  for (final pt in pts.skip(1)) {
    path.lineTo(pt[0] * sx, pt[1] * sy);
  }
  return path..close();
}

class _ShieldDraw extends StatelessWidget {
  final double t;
  final String tagline;
  const _ShieldDraw({required this.t, required this.tagline});

  static const _footer = Color(0xFF9FA8DA);

  @override
  Widget build(BuildContext context) {
    // Phases follow the design's timeline, scaled to the splash length.
    final draw = _seg(t, 0.00, 0.30, Curves.easeOut);
    final fill = _seg(t, 0.28, 0.40);
    final star = _seg(t, 0.37, 0.49, Curves.easeOutBack);
    final tag = _seg(t, 0.65, 0.79);
    final bar = _seg(t, 0.67, 1.00, Curves.easeInOut);
    final foot = _seg(t, 0.72, 0.86);

    final nameStyle = GoogleFonts.poppins(
      fontSize: 29,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      height: 1.25,
    );
    Widget word(String text, int i) => _rise(
          _seg(t, 0.465 + i * 0.035, 0.58 + i * 0.035),
          Text(text, style: nameStyle, textAlign: TextAlign.center),
          dy: 12,
        );

    return Stack(
      children: [
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 56),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  key: const Key('pms-splash-shield'),
                  width: 120,
                  height: 132,
                  child: CustomPaint(
                    painter: _ShieldDrawPainter(
                      draw: draw,
                      fill: fill,
                      star: star,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Column(
                  key: const Key('pms-splash-title'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    word('Police', 0),
                    word('Management', 1),
                    word('System', 2),
                  ],
                ),
                const SizedBox(height: 14),
                _rise(
                  tag,
                  Text(
                    tagline,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: _lavender,
                    ),
                  ),
                  dy: 12,
                ),
                const SizedBox(height: 26),
                Container(
                  key: const Key('pms-splash-bar'),
                  width: 132,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: AppColors.navyLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: bar,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.goldPrimary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Opacity(
                opacity: foot,
                child: Text(
                  'Maharashtra Police',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: _footer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ShieldDrawPainter extends CustomPainter {
  final double draw;
  final double fill;
  final double star;
  _ShieldDrawPainter({
    required this.draw,
    required this.fill,
    required this.star,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shield = j4ShieldPath(size);
    if (fill > 0) {
      canvas.drawPath(
        shield,
        Paint()..color = AppColors.navyDark.withValues(alpha: fill),
      );
    }
    if (draw > 0) {
      final stroke = Paint()
        ..color = AppColors.goldPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.04
        ..strokeJoin = StrokeJoin.round;
      for (final metric in shield.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * draw), stroke);
      }
    }
    if (star > 0) {
      // The star pops in from its own centre, with a small overshoot.
      final c = Offset(size.width * 0.5, size.height * 52 / 110);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(star);
      canvas.translate(-c.dx, -c.dy);
      canvas.drawPath(
        j4StarPath(size),
        Paint()..color = AppColors.goldPrimary,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ShieldDrawPainter old) =>
      old.draw != draw || old.fill != fill || old.star != star;
}

// ── K · beacon lights and badge drop ─────────────────────────────────────

class _BeaconDrop extends StatelessWidget {
  final double t;
  const _BeaconDrop({required this.t});

  static const _red = Color(0xFFD50000);
  static const _blue = Color(0xFF1565C0);

  @override
  Widget build(BuildContext context) {
    final drop = _seg(t, 0.12, 0.50, Curves.bounceOut);
    final title = _seg(t, 0.50, 0.65);
    final motto = _seg(t, 0.60, 0.75);
    final foot = _seg(t, 0.70, 0.85);
    // The beacons flash for the first ~70% of the splash, then stay steady.
    final flashing = t < 0.7;
    final phase = (t * 14).floor().isEven;
    final left = flashing ? (phase ? _red : _blue) : _red;
    final right = flashing ? (phase ? _blue : _red) : _blue;
    final height = MediaQuery.sizeOf(context).height;

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Row(
            children: [
              Expanded(child: Container(height: 8, color: left)),
              Expanded(child: Container(height: 8, color: right)),
            ],
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: Offset(0, -(1 - drop) * height * 0.6),
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    color: AppColors.goldPrimary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 5),
                  ),
                  alignment: Alignment.center,
                  child: const AppLogo(size: 92),
                ),
              ),
              const SizedBox(height: 22),
              _rise(title, Text('PMS', style: _title(32))),
              const SizedBox(height: 6),
              _rise(
                motto,
                Text(
                  'सद्रक्षणाय खलनिग्रहणाय',
                  style: _sub(AppColors.goldLight).copyWith(fontSize: 15),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 28,
          left: 0,
          right: 0,
          child: _rise(
            foot,
            Text(
              'Maharashtra Police',
              textAlign: TextAlign.center,
              style: _sub(const Color(0xFF9FA8DA)).copyWith(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}

// ── L · three words become the badge ─────────────────────────────────────

class _WordsMerge extends StatelessWidget {
  final double t;
  final String tagline;
  const _WordsMerge({required this.t, required this.tagline});

  @override
  Widget build(BuildContext context) {
    final words = tagline
        .split('•')
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty)
        .toList();
    // Start points around the badge, kept inside a phone-width screen.
    final width = MediaQuery.sizeOf(context).width;
    final dx = math.min(115.0, width / 2 - 60);
    final starts = [Offset(-dx, -130), Offset(dx, -85), const Offset(0, 160)];
    final badge = _seg(t, 0.50, 0.72, Curves.elasticOut);
    final text = _seg(t, 0.70, 0.86);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 150,
            height: 150,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                for (var i = 0; i < words.length && i < 3; i++)
                  _flyingWord(words[i], starts[i], i),
                Transform.scale(
                  scale: badge,
                  child: Container(
                    width: 136,
                    height: 136,
                    decoration: BoxDecoration(
                      color: AppColors.navyDark,
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: AppColors.goldPrimary, width: 4),
                    ),
                    alignment: Alignment.center,
                    child: const AppLogo(size: 96),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _rise(
            text,
            Text(
              'Police Management System',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 4),
          _rise(text, Text(tagline, style: _sub(_lavender))),
        ],
      ),
    );
  }

  Widget _flyingWord(String word, Offset from, int i) {
    final start = 0.04 + i * 0.06;
    final appear = _seg(t, start, start + 0.10);
    final fly = _seg(t, start + 0.12, 0.56, Curves.easeInCubic);
    final gone = _seg(t, 0.50, 0.58);
    final opacity = math.min(appear, 1 - gone).clamp(0.0, 1.0);
    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset.lerp(from, Offset.zero, fly)!,
        child: Transform.scale(
          scale: 1 - 0.6 * fly,
          child: Text(
            word,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.goldLight,
            ),
          ),
        ),
      ),
    );
  }
}
