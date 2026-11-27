import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _ink = Color(0xFF242424);

/// The surface a print lies on: the photo itself, blurred and dimmed; else
/// kraft paper.
Widget _surface(FeedItem item, ShareCardDesign design) {
  if (showsPhoto(item, design)) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: ShareCardBackground(
            item: item,
            design: design,
            plain: const SizedBox(),
            mapPadding: EdgeInsets.zero,
          ),
        ),
        ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
      ],
    );
  }
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Color(0xFFC49A6C)),
      CustomPaint(painter: GrainPainter(opacity: 0.12, density: 0.2)),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 1.0,
            colors: [Color(0x00000000), Color(0x55000000)],
          ),
        ),
      ),
    ],
  );
}

/// A Polaroid taped down, the ride's name written on it, a sticky note of
/// numbers beside.
class PolaroidCard extends StatelessWidget {
  const PolaroidCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final hand = gf('Caveat', 21, weight: FontWeight.w600, color: _ink);
    return Stack(
      fit: StackFit.expand,
      children: [
        _surface(item, design),
        Positioned(
          left: 34,
          top: 26,
          width: 252,
          height: 300,
          child: Transform.rotate(
            angle: -0.05,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFBFAF6),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(2, 8)),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              child: Column(
                children: [
                  SizedBox(
                    height: 224,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CardMedia(
                          item: item,
                          design: design,
                          plain: _shot(),
                          mapPadding: const EdgeInsets.all(22),
                        ),
                        if (map)
                          const Positioned(
                              right: 3,
                              bottom: 1,
                              child: OsmCredit(color: Color(0x99000000))),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(item.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: hand.copyWith(fontSize: 27)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 120,
          top: 14,
          child: Transform.rotate(
            angle: -0.1,
            child: Container(
                width: 86, height: 24, color: const Color(0xC8EFE6CF)),
          ),
        ),
        Positioned(
          right: 18,
          bottom: 14,
          child: Transform.rotate(
            angle: 0.07,
            child: Container(
              width: 132,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE27A),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(1, 4)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${n.distance} ${n.distanceUnit}', style: hand),
                  Text('top ${n.top} ${n.speedUnit}!',
                      style: hand.copyWith(color: const Color(0xFFC7361B))),
                  Text(n.time, style: hand),
                  if (n.hasClimb) Text('${n.climb} m up', style: hand),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 22,
          bottom: 26,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ThrottleMark(size: 12),
              if (item.dateText != null) ...[
                const SizedBox(height: 4),
                Text(item.dateText!,
                    style: gf('Caveat', 18, color: Colors.white)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// A dawn sky with the route across it, when there's no photo.
  Widget _shot() => Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF6C8FC7),
                  Color(0xFFF2B07B),
                  Color(0xFFF7D9A8)
                ],
              ),
            ),
          ),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(26),
              child: RouteArt(item: item, width: 3, shadow: true),
            ),
        ],
      );
}

/// A strip of 35mm film on a light table: the photo, then the route.
class FilmStripCard extends StatelessWidget {
  const FilmStripCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _table = Color(0xFFF2EFE8);
  static const _base = Color(0xFF1D1713);
  static const _edge = Color(0xFFF08A2C);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final edge = gf('Share Tech Mono', 8.5, color: _edge, spacing: 1.5);
    final t = item.startedLocal;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 1.0,
              colors: [Color(0xFFFFFFFF), _table],
            ),
          ),
        ),
        Positioned(
          left: 34,
          right: 34,
          top: -20,
          bottom: -20,
          child: Transform.rotate(
            angle: 0.03,
            child: Container(
              color: _base,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _SprocketPainter(_table)),
                  // Edge printing, down the left side.
                  Positioned(
                    left: 21,
                    top: 40,
                    bottom: 40,
                    child: RotatedBox(
                      quarterTurns: 1,
                      child: Row(
                        children: [
                          const ThrottleMark(
                              size: 7, color: _edge, accent: _edge),
                          Text('  400TX', style: edge),
                          const Spacer(),
                          Text('14', style: edge),
                          const Spacer(),
                          Text('${n.distance}${n.distanceUnit.toUpperCase()}',
                              style: edge),
                          const Spacer(),
                          Text('15A', style: edge),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 36,
                    right: 36,
                    top: 46,
                    height: 220,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CardMedia(
                          item: item,
                          design: design,
                          plain: _frame(n, showStats: false),
                          mapPadding: const EdgeInsets.all(20),
                        ),
                        if (map)
                          const Positioned(
                              right: 3, bottom: 1, child: OsmCredit()),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 36,
                    right: 36,
                    top: 278,
                    height: 160,
                    child: _frame(n, showStats: true),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 6,
          bottom: 12,
          child: RotatedBox(
            quarterTurns: 3,
            child: Text(
                t == null
                    ? item.headline
                    : '${item.headline}  ·  ${item.dateText}',
                style: gf('Caveat', 16, color: _ink.withValues(alpha: 0.75))),
          ),
        ),
      ],
    );
  }

  /// A frame of the route on dark, with the camera's data imprint.
  Widget _frame(CardNumbers n, {required bool showStats}) => Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2E3640), Color(0xFF141619)],
              ),
            ),
          ),
          if (item.hasTrack)
            Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, showStats ? 50 : 16),
              child: RouteArt(
                  item: item,
                  width: 2.6,
                  color: const Color(0xFFFFE6C2),
                  glow: _edge),
            ),
          if (showStats)
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.headline.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: gf('Share Tech Mono', 10,
                                color: Colors.white.withValues(alpha: 0.85))),
                        const SizedBox(height: 2),
                        Text(
                            '${n.distance}${n.distanceUnit.toUpperCase()}  '
                            '${hms(item.ride.movingTimeSecs)}',
                            style: gf('Share Tech Mono', 17,
                                color: _edge,
                                shadows: const [
                                  Shadow(color: _edge, blurRadius: 6)
                                ])),
                      ],
                    ),
                  ),
                  Text('TOP ${n.top}',
                      style: gf('Share Tech Mono', 17,
                          color: _edge,
                          shadows: const [
                            Shadow(color: _edge, blurRadius: 6)
                          ])),
                ],
              ),
            ),
        ],
      );
}

/// Sprocket holes down both edges of a film strip, showing [hole] through.
class _SprocketPainter extends CustomPainter {
  const _SprocketPainter(this.hole);

  final Color hole;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = hole;
    for (var y = 6.0; y < size.height; y += 17) {
      for (final x in [5.0, size.width - 15]) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, 10, 11), const Radius.circular(2)),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SprocketPainter old) => old.hole != hole;
}

/// A vintage road-race poster: the picture leaning into the turn, a number
/// plate, slanted capitals.
class RacePosterCard extends StatelessWidget {
  const RacePosterCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _paper = Color(0xFFF2E8D5);
  static const _red = Color(0xFFC8102E);
  static const _navy = Color(0xFF0B2545);
  static const _yellow = Color(0xFFFFC20E);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final skew = Matrix4.skewX(-0.18);
    final title = item.destination.toUpperCase();
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _paper),
        CustomPaint(
            painter: HalftonePainter(
                color: _navy.withValues(alpha: 0.12),
                spacing: 6,
                maxRadius: 2.2,
                from: Alignment.center,
                to: Alignment.bottomCenter)),
        const CustomPaint(painter: _SpeedLines(_red)),
        Positioned(
          top: 16,
          left: 20,
          right: 20,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      const ThrottleMark(size: 19, color: _navy, accent: _red),
                      Text('  ROAD CLASSIC',
                          style: gf('Anton', 22, color: _red)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (item.startedLocal != null)
                Text('${item.startedLocal!.year}',
                    style: gf('Anton', 22, color: _navy)),
            ],
          ),
        ),
        Positioned(
          left: 34,
          right: 30,
          top: 56,
          height: 212,
          child: Transform(
            transform: skew,
            alignment: Alignment.center,
            child: Container(
              decoration:
                  BoxDecoration(border: Border.all(color: _navy, width: 3)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CardMedia(
                    item: item,
                    design: design,
                    plain: _plain(),
                    mapPadding: const EdgeInsets.all(24),
                  ),
                  if (map)
                    const Positioned(
                        right: 4,
                        bottom: 2,
                        child: OsmCredit(color: Color(0xCC000000))),
                ],
              ),
            ),
          ),
        ),
        // The number plate: the top speed.
        Positioned(
          right: 18,
          top: 222,
          child: Container(
            width: 104,
            height: 74,
            decoration: BoxDecoration(
              color: _yellow,
              borderRadius: const BorderRadius.all(Radius.elliptical(52, 37)),
              border: Border.all(color: _navy, width: 3),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(n.top, style: gf('Anton', 38, color: _navy, height: 1)),
                Text('${n.speedUnit.toUpperCase()} TOP',
                    style:
                        gf('Inter', 7, weight: FontWeight.w800, color: _navy)),
              ],
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          top: 290,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Transform(
                transform: skew,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(title,
                      maxLines: 1,
                      style: gf('Anton', 58, color: _red, height: 1.05)),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                  [
                    '${n.distance} ${n.distanceUnit} course',
                    if (n.hasClimb) '${n.climb} m of climb',
                    n.time,
                  ].join('  ·  ').toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Anton', 15, color: _navy, spacing: 0.4)),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: _navy,
            padding: EdgeInsets.fromLTRB(20, 9, 20, map ? 14 : 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                  [
                    if (item.riderText.isNotEmpty)
                      'Ridden by ${item.riderText}',
                    if (item.bikeText != null) item.bikeText!,
                    if (item.dateText != null) item.dateText!,
                  ].join('  ·  ').toUpperCase(),
                  style: gf('Anton', 13, color: _yellow, spacing: 0.8)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: _navy),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(26),
              child: RouteArt(item: item, color: _yellow, width: 3.6),
            ),
          if (!item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(20),
              child: DistanceFill(item,
                  style: gf('Anton', 120, color: _yellow, height: 1.1)),
            ),
        ],
      );
}

class _SpeedLines extends CustomPainter {
  const _SpeedLines(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..strokeCap = StrokeCap.round;
    final rnd = math.Random(5);
    for (var i = 0; i < 9; i++) {
      final y = 70 + i * 21.0 + rnd.nextDouble() * 8;
      final len = 30 + rnd.nextDouble() * 60;
      canvas.drawLine(Offset(4, y), Offset(4 + len, y),
          paint..strokeWidth = 2 + rnd.nextDouble() * 2);
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedLines old) => false;
}
