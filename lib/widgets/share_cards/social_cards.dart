import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../format.dart';
import '../../models/models.dart';
import '../../theme.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _ink = Color(0xFF17181C);

/// The photo itself, blurred and dimmed, behind a card; else [plain].
Widget _blurredBackdrop(FeedItem item, ShareCardDesign design, Widget plain,
    {double dim = 0.45, double sigma = 18}) {
  if (!hasBackdrop(item, design)) return plain;
  return Stack(
    fit: StackFit.expand,
    children: [
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: ShareCardBackground(
            item: item,
            design: design,
            plain: plain,
            mapPadding: const EdgeInsets.all(30)),
      ),
      ColoredBox(color: Colors.black.withValues(alpha: dim)),
    ],
  );
}

/// A football game's gold player card: the top speed as the big rating,
/// six numbers in two columns.
class PlayerCard extends StatelessWidget {
  const PlayerCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _gold = [
    Color(0xFFFCEBA6),
    Color(0xFFE7C65E),
    Color(0xFFB98A2A),
    Color(0xFFF3D77C)
  ];
  static const _brown = Color(0xFF3B2A0C);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final facts = RideFacts.of(item);
    final map = showsMap(item, design);
    TextStyle g(double size, {FontWeight w = FontWeight.w800}) =>
        gf('Barlow Condensed', size, color: _brown, weight: w, height: 1);
    final stats = [
      (n.top, 'TOP'),
      (n.avg, 'AVG'),
      (n.distance, n.distanceUnit.toUpperCase()),
      (n.hasClimb ? n.climb : '—', 'CLB'),
      ('${(item.ride.movingTimeSecs / 60).round()}', 'MIN'),
      ('${facts.bends}', 'CRN'),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        _blurredBackdrop(
            item,
            design,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                    colors: [Color(0xFF2D3A55), Color(0xFF0B0F1A)]),
              ),
            ),
            dim: 0.55),
        Center(
          child: SizedBox(
            width: 272,
            height: 400,
            child: ClipPath(
              clipper: _ShieldClipper(),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _gold),
                ),
                child: Stack(
                  children: [
                    // The picture, top right, fading into the gold.
                    Positioned(
                      right: 0,
                      top: 30,
                      width: 190,
                      height: 190,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (r) => const RadialGradient(
                          colors: [
                            Colors.black,
                            Colors.black,
                            Colors.transparent
                          ],
                          stops: [0, 0.6, 1],
                        ).createShader(r),
                        child: CardMedia(
                            item: item,
                            design: design,
                            plain: _plain(),
                            mapPadding: const EdgeInsets.all(30)),
                      ),
                    ),
                    Positioned(
                      left: 28,
                      top: 48,
                      child: Column(
                        children: [
                          Text(n.top, style: g(58, w: FontWeight.w900)),
                          Text('TOP', style: g(18)),
                          Container(
                              width: 30,
                              height: 1.5,
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              color: _brown),
                          Icon(item.vehicleIcon, color: _brown, size: 24),
                          Container(
                              width: 30,
                              height: 1.5,
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              color: _brown),
                          Text(n.speedUnit.toUpperCase(), style: g(12)),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      top: 228,
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(item.riderText.toUpperCase(),
                                style: g(28, w: FontWeight.w900)),
                          ),
                          Container(
                              height: 1.5,
                              margin: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                              color: _brown.withValues(alpha: 0.5)),
                          Row(
                            children: [
                              for (final col in [
                                stats.sublist(0, 3),
                                stats.sublist(3)
                              ])
                                Expanded(
                                  child: Column(
                                    children: [
                                      for (final (v, l) in col)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 3),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              SizedBox(
                                                width: 46,
                                                child: Text(v,
                                                    textAlign: TextAlign.right,
                                                    style: g(21,
                                                        w: FontWeight.w900)),
                                              ),
                                              const SizedBox(width: 6),
                                              SizedBox(
                                                  width: 34,
                                                  child: Text(l,
                                                      style: g(16,
                                                          w: FontWeight.w500))),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const ThrottleMark(size: 10, color: _brown),
                        ],
                      ),
                    ),
                    if (map)
                      const Positioned(
                          right: 30,
                          top: 210,
                          child: OsmCredit(color: Color(0xAA3B2A0C))),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 6,
          child: Center(
            child: Text(item.headline.toUpperCase(),
                style: gf('Barlow Condensed', 10,
                    weight: FontWeight.w700,
                    color: Colors.white70,
                    spacing: 2)),
          ),
        ),
      ],
    );
  }

  Widget _plain() => !item.hasTrack
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.all(40),
          child: RouteArt(item: item, color: _brown, width: 3));
}

/// The outline of a gold player card: shoulders at the top, a point at the
/// bottom.
class _ShieldClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(w * 0.5, 0)
      ..quadraticBezierTo(w * 0.62, h * 0.04, w * 0.86, h * 0.03)
      ..quadraticBezierTo(w * 0.92, h * 0.06, w, h * 0.05)
      ..lineTo(w, h * 0.84)
      ..quadraticBezierTo(w * 0.98, h * 0.9, w * 0.78, h * 0.93)
      ..quadraticBezierTo(w * 0.58, h * 0.95, w * 0.5, h)
      ..quadraticBezierTo(w * 0.42, h * 0.95, w * 0.22, h * 0.93)
      ..quadraticBezierTo(w * 0.02, h * 0.9, 0, h * 0.84)
      ..lineTo(0, h * 0.05)
      ..quadraticBezierTo(w * 0.08, h * 0.06, w * 0.14, h * 0.03)
      ..quadraticBezierTo(w * 0.38, h * 0.04, w * 0.5, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// A phone's lock screen: the ride's start time as the clock, ring widgets
/// for the numbers, and the notification that the ride was saved.
class LockScreenCard extends StatelessWidget {
  const LockScreenCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final t = item.startedLocal;
    Widget ring(String value, String label, double fraction) => Column(
          children: [
            SizedBox.square(
              dimension: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                      size: const Size.square(52),
                      painter: _MiniRing(fraction)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value,
                            style: gf('Inter', 13, weight: FontWeight.w700))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(label,
                style: gf('Inter', 8,
                    weight: FontWeight.w600, color: Colors.white70)),
          ],
        );
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF243B6B),
                  Color(0xFF7B3F8C),
                  Color(0xFFE8794A)
                ],
              ),
            ),
          ),
          mapPadding: const EdgeInsets.fromLTRB(40, 200, 40, 120),
        ),
        lightMapWash(item, design, alpha: 0.4),
        scrim([0.45, 0.1, 0, 0.35], stops: const [0, 0.35, 0.6, 1]),
        Positioned(
          top: 10,
          left: 22,
          right: 22,
          child: Row(
            children: [
              Text(t == null ? '' : clockTime(t),
                  style: gf('Inter', 10, weight: FontWeight.w600)),
              const Spacer(),
              const Icon(Icons.signal_cellular_alt,
                  color: Colors.white, size: 12),
              const SizedBox(width: 4),
              const Icon(Icons.battery_5_bar, color: Colors.white, size: 13),
            ],
          ),
        ),
        Positioned(
          top: 40,
          left: 0,
          right: 0,
          child: Column(
            children: [
              const Icon(Icons.lock, color: Colors.white, size: 14),
              const SizedBox(height: 6),
              if (t != null)
                Text('${dayNames[t.weekday - 1]} ${t.day} ${monthName(t)}',
                    style: gf('Inter', 15,
                        weight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.9))),
              Text(
                  t == null
                      ? '--:--'
                      : clockTime(t).replaceFirst(RegExp(r'^0'), ''),
                  style: gf('Inter', 84,
                      weight: FontWeight.w700, spacing: -3, height: 1.05)),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ring(n.distance, n.distanceUnit,
                      (item.ride.distanceKm / 100).clamp(0.05, 1.0)),
                  const SizedBox(width: 18),
                  ring(n.top, n.speedUnit,
                      (item.ride.maxSpeedKmh / 120).clamp(0.05, 1.0)),
                  const SizedBox(width: 18),
                  ring(
                      n.hasClimb ? n.climb : n.avg,
                      n.hasClimb ? 'm up' : 'avg',
                      n.hasClimb
                          ? (item.ride.elevationM / 1500).clamp(0.05, 1.0)
                          : 0.4),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: map ? 70 : 64,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                color: Colors.white.withValues(alpha: 0.22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          color: _ink, borderRadius: BorderRadius.circular(8)),
                      child: Center(
                          child: Icon(item.vehicleIcon,
                              color: AppColors.primary, size: 20)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const ThrottleMark(size: 9),
                              const Spacer(),
                              Text('now',
                                  style:
                                      gf('Inter', 9.5, color: Colors.white70)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text('Ride saved: ${item.headline}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  gf('Inter', 11.5, weight: FontWeight.w700)),
                          const SizedBox(height: 1),
                          Text(
                              '${n.distance} ${n.distanceUnit} in ${n.time}. Top speed ${n.top} ${n.speedUnit}.',
                              maxLines: 2,
                              style: gf('Inter', 10.5,
                                  color: Colors.white.withValues(alpha: 0.9),
                                  height: 1.25)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 34,
          right: 34,
          bottom: map ? 24 : 18,
          child: Row(
            children: [
              _round(Icons.flashlight_on),
              const Spacer(),
              _round(Icons.photo_camera),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: map ? 14 : 8,
          child: Center(
            child: Container(
                width: 110,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(2))),
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 2, child: OsmCredit()),
      ],
    );
  }

  Widget _round(IconData icon) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 18),
      );
}

class _MiniRing extends CustomPainter {
  _MiniRing(this.fraction);

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..color = Colors.white.withValues(alpha: 0.25));
    canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * fraction,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _MiniRing old) => old.fraction != fraction;
}

/// "Your ride, wrapped": loud colours, big claims, fun comparisons.
class WrappedCard extends StatelessWidget {
  const WrappedCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _lime = Color(0xFFCDF564);
  static const _violet = Color(0xFF4100F5);
  static const _pink = Color(0xFFF573A0);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    final backdrop = hasBackdrop(item, design);
    TextStyle b(double size, {Color c = _ink}) =>
        gf('Bricolage Grotesque', size,
            weight: FontWeight.w800, color: c, height: 0.95, spacing: -0.5);
    final fact = r.elevationM >= 150
        ? 'You climbed ${(r.elevationM / 330).toStringAsFixed(1)} Eiffel Towers.'
        : r.distanceKm >= 21
            ? "That's ${(r.distanceKm / 42.195).toStringAsFixed(1)} marathons. On wheels."
            : 'Every kilometre counts.';
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _lime),
        // Loud shapes.
        Positioned(
            right: -70,
            top: -40,
            child: Container(
                width: 220,
                height: 220,
                decoration: const BoxDecoration(
                    color: _violet, shape: BoxShape.circle))),
        Positioned(
            left: -50,
            bottom: 70,
            child: Container(
                width: 150,
                height: 150,
                decoration:
                    const BoxDecoration(color: _pink, shape: BoxShape.circle))),
        const Positioned.fill(child: CustomPaint(painter: _Squiggle(_ink))),
        if (backdrop)
          Positioned(
            right: 22,
            top: 40,
            width: 132,
            height: 160,
            child: Transform.rotate(
              angle: 0.06,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: _ink, width: 3),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CardMedia(
                        item: item,
                        design: design,
                        plain: const SizedBox(),
                        mapPadding: const EdgeInsets.all(14)),
                    if (map)
                      const Positioned(
                          right: 2,
                          bottom: 1,
                          child: OsmCredit(color: Color(0xAA000000))),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          left: 22,
          top: 22,
          child: Row(
            children: [
              const ThrottleMark(size: 11, color: _ink),
              Text('  WRAPPED', style: b(12, c: _violet)),
            ],
          ),
        ),
        Positioned(
          left: 22,
          right: backdrop ? 164 : 22,
          top: 60,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You rode', style: b(22)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(n.distance, style: b(96)),
              ),
              Text(n.distanceWord, style: b(22)),
            ],
          ),
        ),
        Positioned(
          left: 22,
          right: 22,
          top: 238,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                decoration: BoxDecoration(
                    color: _ink, borderRadius: BorderRadius.circular(40)),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: 'Top speed ', style: b(17, c: _lime)),
                  TextSpan(
                      text: '${n.top} ${n.speedUnit}',
                      style: b(17, c: Colors.white)),
                ])),
              ),
              const SizedBox(height: 10),
              Text(fact, style: b(24, c: _violet)),
            ],
          ),
        ),
        Positioned(
          left: 22,
          right: 22,
          bottom: map ? 26 : 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                    '${item.headline}${r.endPlace != null ? '\nto ${r.endPlace}' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: b(15)),
              ),
              Text('${n.time}\n${item.dateText ?? ''}',
                  textAlign: TextAlign.right, style: b(13)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Squiggle extends CustomPainter {
  const _Squiggle(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(size.width * 0.55, size.height * 0.55);
    for (var i = 0; i < 6; i++) {
      final x = size.width * 0.55 + i * 22.0;
      path.quadraticBezierTo(x + 11, size.height * 0.55 + (i.isEven ? -14 : 14),
          x + 22, size.height * 0.55);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A bento box of tiles: the picture, the distance, the top speed, the
/// speed trace, the times, the bike.
class BentoCard extends StatelessWidget {
  const BentoCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final facts = RideFacts.of(item);
    final map = showsMap(item, design);
    final start = item.startedLocal, end = item.endedLocal;
    TextStyle g(double size,
            {Color c = _ink, FontWeight w = FontWeight.w700}) =>
        gf('Space Grotesk', size, color: c, weight: w, height: 1.05);
    Widget tile(Widget child,
            {Color color = Colors.white,
            EdgeInsets pad = const EdgeInsets.all(12)}) =>
        Container(
          padding: pad,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
    Widget label(String s, {Color c = const Color(0x99000000)}) =>
        Text(s.toUpperCase(),
            style: gf('Space Grotesk', 8,
                weight: FontWeight.w700, color: c, spacing: 1));
    const gap = 8.0;
    return Container(
      color: const Color(0xFFEAE7E1),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Expanded(
            flex: 2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 2,
                  child: tile(
                    pad: EdgeInsets.zero,
                    Stack(
                      fit: StackFit.expand,
                      children: [
                        CardMedia(
                          item: item,
                          design: design,
                          plain: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: Color(0xFF1E2230)),
                              if (item.hasTrack)
                                Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: RouteArt(
                                        item: item,
                                        width: 3,
                                        heat: heatColors,
                                        glow: heatColors[1])),
                            ],
                          ),
                          mapPadding: const EdgeInsets.all(20),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 70,
                          child: scrim([0, 0.6]),
                        ),
                        Positioned(
                          left: 10,
                          bottom: 10,
                          right: 10,
                          child: Text(item.headline,
                              maxLines: 2,
                              style: g(15, c: Colors.white).copyWith(
                                  shadows: const [
                                    Shadow(color: Colors.black54, blurRadius: 8)
                                  ])),
                        ),
                        if (map)
                          const Positioned(
                              right: 6,
                              top: 4,
                              child: OsmCredit(color: Color(0xAA000000))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: gap),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: tile(
                          color: AppColors.primary,
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              label('Distance', c: Colors.white70),
                              const Spacer(),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(n.distance,
                                    style: g(34, c: Colors.white)),
                              ),
                              Text(n.distanceUnit,
                                  style: g(12, c: Colors.white70)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: gap),
                      Expanded(
                        child: tile(
                          color: _ink,
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              label('Top speed', c: Colors.white54),
                              const Spacer(),
                              Text(n.top, style: g(34, c: Colors.white)),
                              Text(n.speedUnit, style: g(12, c: heatColors[1])),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: gap),
          Expanded(
            flex: 2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Expanded(
                        child: tile(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  label(facts.hasElevs ? 'Altitude' : 'Speed'),
                                  const Spacer(),
                                  Text(
                                      facts.hasElevs
                                          ? '${n.climb} m up'
                                          : 'avg ${n.avg} ${n.speedUnit}',
                                      style: g(10)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: facts.hasTrack &&
                                        (facts.hasElevs || facts.hasSpeeds)
                                    ? CustomPaint(
                                        size: Size.infinite,
                                        painter: ProfilePainter(
                                          facts.hasElevs
                                              ? facts.elevs!
                                              : facts.speeds!,
                                          xs: facts.hasElevs
                                              ? facts.cumKm
                                              : facts.cumKm.sublist(1),
                                          line: AppColors.primary,
                                          width: 2,
                                          fillGradient: [
                                            AppColors.primary
                                                .withValues(alpha: 0.3),
                                            AppColors.primary
                                                .withValues(alpha: 0)
                                          ],
                                        ),
                                      )
                                    : Center(
                                        child: Text(
                                            '${n.avg} ${n.speedUnit} avg',
                                            style: g(20))),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: gap),
                      Expanded(
                        child: tile(
                          color: const Color(0xFFD9F2E6),
                          Row(
                            children: [
                              Icon(item.vehicleIcon, size: 26, color: _ink),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.bikeText ?? 'Throttle rider',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: g(14)),
                                    Text(item.riderText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: g(10, w: FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: gap),
                Expanded(
                  child: tile(
                    color: const Color(0xFFF6E7B4),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Moving time'),
                        const SizedBox(height: 4),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(n.time, style: g(24))),
                        const Spacer(),
                        if (start != null && end != null) ...[
                          Text(clockTime(start), style: g(13)),
                          Container(
                              width: 2,
                              height: 12,
                              margin: const EdgeInsets.only(left: 6),
                              color: _ink.withValues(alpha: 0.3)),
                          Text(clockTime(end), style: g(13)),
                          const SizedBox(height: 6),
                        ],
                        Text(item.dateText ?? '',
                            style: g(9, w: FontWeight.w500)),
                        const SizedBox(height: 6),
                        const ThrottleMark(size: 9, color: _ink),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A game's achievement pop-up: a medal for the ride's best feat, the
/// others as chips.
class UnlockedCard extends StatelessWidget {
  const UnlockedCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final t = item.startedLocal;
    final feats = <(String, String, IconData, Color)>[
      if (r.maxSpeedKmh >= 80)
        (
          'Speed Demon',
          'Hit ${n.top} ${n.speedUnit}',
          Icons.bolt,
          const Color(0xFFFFC83D)
        ),
      if (r.elevationM >= 500)
        (
          'Cloud Chaser',
          'Climbed ${n.climb} m in one ride',
          Icons.terrain,
          const Color(0xFF8FD3FF)
        ),
      if (r.distanceKm >= 100)
        (
          'Century Rider',
          '${n.distance} ${n.distanceUnit} in one go',
          Icons.route,
          const Color(0xFFB8F27C)
        ),
      if (t != null && t.hour >= 4 && t.hour < 7)
        (
          'Early Bird',
          'On the road by ${clockTime(t)}',
          Icons.wb_twilight,
          const Color(0xFFFFA25C)
        ),
      if (t != null && (t.hour >= 21 || t.hour < 4))
        (
          'Night Owl',
          'Out riding at ${clockTime(t)}',
          Icons.nightlight_round,
          const Color(0xFFC7A6FF)
        ),
      if (RideFacts.of(item).bends >= 15)
        (
          'Corner Carver',
          '${RideFacts.of(item).bends} corners taken',
          Icons.turn_slight_right,
          const Color(0xFFFF8FB1)
        ),
      (
        'Road Tripper',
        '${n.distance} ${n.distanceUnit} ridden',
        item.vehicleIcon,
        const Color(0xFFE5E5E5)
      ),
    ];
    final main = feats.first;
    final rest = feats.skip(1).take(3).toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        _blurredBackdrop(
            item,
            design,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                    center: Alignment(0, -0.3),
                    colors: [Color(0xFF2F2A45), Color(0xFF0C0B12)]),
              ),
            ),
            dim: 0.55,
            sigma: 10),
        Positioned(
          left: 0,
          right: 0,
          top: 80,
          height: 300,
          child: CustomPaint(
              painter: SparklePainter(
                  color: main.$4.withValues(alpha: 0.6),
                  count: 18,
                  seed: 4,
                  maxSize: 7)),
        ),
        Positioned(
          top: 20,
          left: 18,
          right: 18,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration:
                      BoxDecoration(color: main.$4, shape: BoxShape.circle),
                  child: const Icon(Icons.emoji_events, size: 17, color: _ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ACHIEVEMENT UNLOCKED',
                          style: gf('Inter', 7.5,
                              weight: FontWeight.w800,
                              spacing: 1.4,
                              color: Colors.white60)),
                      Text(main.$1,
                          style: gf('Inter', 13, weight: FontWeight.w800)),
                    ],
                  ),
                ),
                const ThrottleMark(size: 8, color: Colors.white70),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 92,
          child: Column(
            children: [
              SizedBox.square(
                dimension: 160,
                child: CustomPaint(
                  painter: _Medal(main.$4),
                  child: Center(child: Icon(main.$3, size: 64, color: _ink)),
                ),
              ),
              const SizedBox(height: 14),
              Text(main.$1.toUpperCase(),
                  style: gf('Russo One', 30, color: main.$4)),
              const SizedBox(height: 4),
              Text(main.$2,
                  style: gf('Inter', 13,
                      weight: FontWeight.w600, color: Colors.white70)),
            ],
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 22,
          child: Column(
            children: [
              if (rest.isNotEmpty) ...[
                Text('ALSO UNLOCKED',
                    style: gf('Inter', 7.5,
                        weight: FontWeight.w800,
                        spacing: 1.6,
                        color: Colors.white54)),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final f in rest)
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border:
                              Border.all(color: f.$4.withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(f.$3, size: 13, color: f.$4),
                            const SizedBox(width: 5),
                            Text(f.$1,
                                style:
                                    gf('Inter', 10, weight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Text(
                  '${item.headline}  ·  ${n.distance} ${n.distanceUnit}  ·  ${n.time}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Inter', 9.5,
                      weight: FontWeight.w600, color: Colors.white60)),
            ],
          ),
        ),
        if (showsMap(item, design))
          const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }
}

/// A medal: a scalloped rim in [color] around a darker face.
class _Medal extends CustomPainter {
  _Medal(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    final rim = Path();
    const points = 24;
    for (var i = 0; i <= points * 2; i++) {
      final a = i / (points * 2) * math.pi * 2;
      final rr = i.isEven ? r * 0.92 : r * 0.84;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? rim.moveTo(p.dx, p.dy) : rim.lineTo(p.dx, p.dy);
    }
    rim.close();
    canvas.drawPath(rim, Paint()..color = color);
    canvas.drawCircle(
        c,
        r * 0.7,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: [
              Color.lerp(color, Colors.white, 0.5)!,
              color,
              Color.lerp(color, Colors.black, 0.25)!
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r * 0.7)));
    canvas.drawCircle(
        c,
        r * 0.7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(covariant _Medal old) => old.color != color;
}

/// A round badge: the picture in a circle with the ride's name and numbers
/// set round it.
class OrbitCard extends StatelessWidget {
  const OrbitCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _cream = Color(0xFFF2EADB);

  /// [text] repeated as many whole times as fit round a circle of
  /// [radius].
  static String _ring(String text, TextStyle style, double radius) {
    final w = (TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr)
          ..layout())
        .width;
    final times = math.max(1, (2 * math.pi * radius * 0.97 / w).floor());
    return List.filled(times, text).join();
  }

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final outerStyle = gf('Archivo Black', 14, color: _ink, spacing: 1.5);
    final innerStyle =
        gf('Space Mono', 10, weight: FontWeight.w700, color: AppColors.primary);
    final outer = _ring(
        '${item.headline}  ·  ${item.dateText ?? ''}  ·  '.toUpperCase(),
        outerStyle,
        146);
    final inner = _ring(
        '${n.distance} ${n.distanceUnit}  ·  ${n.time}  ·  top ${n.top} ${n.speedUnit}  ·  '
            .toUpperCase(),
        innerStyle,
        122);
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _cream),
        CustomPaint(painter: GrainPainter(opacity: 0.05, density: 0.12)),
        Positioned(
          left: 0,
          right: 0,
          top: 46,
          child: Center(
            child: SizedBox.square(
              dimension: 312,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size.square(312),
                    painter: CircleTextPainter(outer, outerStyle,
                        radius: 146, spread: math.pi * 2 * 0.985),
                  ),
                  CustomPaint(
                    size: const Size.square(312),
                    painter: CircleTextPainter(inner, innerStyle,
                        radius: 120, spread: math.pi * 2 * 0.985),
                  ),
                  Container(
                    width: 212,
                    height: 212,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink, width: 3),
                    ),
                    padding: const EdgeInsets.all(5),
                    child: ClipOval(
                      child: CardMedia(
                        item: item,
                        design: design,
                        plain: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: AppColors.primary),
                            if (item.hasTrack)
                              Padding(
                                  padding: const EdgeInsets.all(40),
                                  child: RouteArt(
                                      item: item, width: 3.4, color: _cream)),
                          ],
                        ),
                        mapPadding: const EdgeInsets.all(40),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 0,
          right: 0,
          child: const Center(child: ThrottleMark(size: 12, color: _ink)),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: map ? 28 : 22,
          child: Row(
            children: [
              for (final (v, l) in [
                (n.distance, n.distanceUnit),
                (n.top, '${n.speedUnit} top'),
                (
                  n.hasClimb ? n.climb : n.avg,
                  n.hasClimb ? 'm climbed' : '${n.speedUnit} avg'
                ),
              ])
                Expanded(
                  child: Column(
                    children: [
                      Text(v, style: gf('Archivo Black', 22, color: _ink)),
                      Text(l.toUpperCase(),
                          style: gf('Space Mono', 7.5,
                              weight: FontWeight.w700,
                              color: _ink.withValues(alpha: 0.6))),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (map)
          const Positioned(
              right: 8,
              bottom: 4,
              child: OsmCredit(color: Color(0x99000000), onMap: false)),
      ],
    );
  }
}
