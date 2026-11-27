import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

/// A neon sign on a brick wall at night.
class NeonCard extends StatelessWidget {
  const NeonCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _pink = Color(0xFFFF3EA5);
  static const _blue = Color(0xFF3ED5FF);
  static const _amber = Color(0xFFFFB13E);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    TextStyle tube(String family, double size, Color glow) => gf(family, size,
            color: Color.lerp(glow, Colors.white, 0.65)!,
            shadows: [
              Shadow(color: glow, blurRadius: 4),
              Shadow(color: glow, blurRadius: 12),
              Shadow(color: glow.withValues(alpha: 0.8), blurRadius: 28),
            ]);
    final place = item.destination;
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _bricks(),
          mapPadding: const EdgeInsets.fromLTRB(40, 70, 40, 200),
        ),
        if (hasBackdrop(item, design))
          ColoredBox(color: const Color(0xFF070414).withValues(alpha: 0.72)),
        if (!map && item.hasTrack)
          Positioned(
            left: 50,
            right: 50,
            top: 60,
            height: 140,
            child: RouteArt(
                item: item,
                width: 2.6,
                color: const Color(0xFFD9FAFF),
                glow: _blue),
          ),
        Positioned(
          top: 20,
          left: 0,
          right: 0,
          child: Center(
            child: ThrottleMark(
                size: 15,
                color: Color.lerp(_amber, Colors.white, 0.65)!,
                accent: _amber,
                glow: _amber),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 196,
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(place,
                    maxLines: 1, style: tube('Yellowtail', 58, _pink)),
              ),
              const SizedBox(height: 6),
              Text('${n.distance} ${n.distanceUnit}',
                  style: tube('Righteous', 34, _blue)),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _sign(
                        'TOP ${n.top}', tube('Righteous', 15, _amber), _amber),
                    const SizedBox(width: 10),
                    _sign(n.time.toUpperCase(), tube('Righteous', 15, _pink),
                        _pink),
                    if (n.hasClimb) ...[
                      const SizedBox(width: 10),
                      _sign(
                          '${n.climb} M', tube('Righteous', 15, _blue), _blue),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: map ? 26 : 20,
          child: Center(
            child: Text(
                [
                  if (item.dateText != null) item.dateText!,
                  if (item.bikeText != null) item.bikeText!,
                ].join('  ·  ').toUpperCase(),
                style: gf('Inter', 8,
                    weight: FontWeight.w700,
                    spacing: 2,
                    color: Colors.white.withValues(alpha: 0.6))),
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }

  /// A small neon box sign.
  Widget _sign(String text, TextStyle style, Color glow) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: Color.lerp(glow, Colors.white, 0.5)!, width: 1.6),
          boxShadow: [
            BoxShadow(color: glow.withValues(alpha: 0.6), blurRadius: 10)
          ],
        ),
        child: Text(text, style: style),
      );

  Widget _bricks() => const Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Color(0xFF1A1016)),
          CustomPaint(painter: _BrickPainter()),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.1),
                radius: 1.0,
                colors: [Color(0x00000000), Color(0xCC000000)],
              ),
            ),
          ),
        ],
      );
}

class _BrickPainter extends CustomPainter {
  const _BrickPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const h = 18.0, w = 46.0;
    final rnd = math.Random(2);
    for (var row = 0; row * h < size.height; row++) {
      final shift = row.isEven ? 0.0 : w / 2;
      for (var x = -shift; x < size.width; x += w) {
        final shade = 0.85 + rnd.nextDouble() * 0.3;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 1.5, row * h + 1.5, w - 3, h - 3),
              const Radius.circular(1.5)),
          Paint()
            ..color = Color.fromRGBO((60 * shade).round(), (30 * shade).round(),
                (34 * shade).round(), 1),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
