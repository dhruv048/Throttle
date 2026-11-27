import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _ink = Color(0xFF242424);

/// A wall calendar: the photo above, the month below with the ride's day
/// circled in red marker.
class CalendarCard extends StatelessWidget {
  const CalendarCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _red = Color(0xFFD7352B);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final t = item.startedLocal ?? DateTime.now();
    final first = DateTime(t.year, t.month, 1);
    final offset = first.weekday - 1;
    final days = DateTime(t.year, t.month + 1, 0).day;
    final rows = ((offset + days) / 7).ceil();
    const cellH = 21.0;
    TextStyle g(double size,
            {Color c = _ink, FontWeight w = FontWeight.w600}) =>
        gf('Bricolage Grotesque', size, weight: w, color: c, height: 1);

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFFE6E1D6)),
        Positioned(
          left: 22,
          right: 22,
          top: 22,
          bottom: 18,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 6)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 186,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CardMedia(
                        item: item,
                        design: design,
                        plain: _plain(),
                        mapPadding: const EdgeInsets.all(20),
                      ),
                      if (map)
                        const Positioned(
                            right: 3,
                            bottom: 1,
                            child: OsmCredit(color: Color(0x99000000))),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(monthName(t),
                                  style: g(26, w: FontWeight.w800)),
                              const SizedBox(width: 8),
                              Text('${t.year}',
                                  style: g(26, c: _red, w: FontWeight.w300)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const ThrottleMark(size: 8, color: _ink),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                            Expanded(
                              child: Center(
                                child: Text(d,
                                    style: g(8.5,
                                        c: _ink.withValues(alpha: 0.5),
                                        w: FontWeight.w700)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (var row = 0; row < rows; row++)
                        SizedBox(
                          height: cellH,
                          child: Row(
                            children: [
                              for (var col = 0; col < 7; col++)
                                Expanded(
                                  child: _day(row * 7 + col - offset + 1, days,
                                      t.day, col >= 5, g),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${item.ride.endPlace ?? item.headline}! ${n.distance} ${n.distanceUnit}, '
                      'top ${n.top} ${n.speedUnit}, ${n.time}',
                      maxLines: 1,
                      style: gf('Caveat', 21,
                          weight: FontWeight.w700, color: _red),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Wire binding along the top.
        Positioned(
          left: 40,
          right: 40,
          top: 14,
          height: 18,
          child: CustomPaint(painter: _Binding()),
        ),
      ],
    );
  }

  Widget _day(int day, int days, int today, bool weekend,
      TextStyle Function(double, {Color c, FontWeight w}) g) {
    if (day < 1 || day > days) return const SizedBox();
    final text = Text('$day',
        style: g(10.5,
            c: day == today
                ? _red
                : (weekend ? _ink.withValues(alpha: 0.55) : _ink),
            w: day == today ? FontWeight.w800 : FontWeight.w500));
    if (day != today) return Center(child: text);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        const Positioned(
          left: -2,
          right: -2,
          top: -5,
          bottom: -5,
          child: CustomPaint(painter: _MarkerRing(_red)),
        ),
        text,
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF2B3A55)),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(22),
              child: RouteArt(
                  item: item, width: 3, color: const Color(0xFFFFD6A5)),
            ),
          if (!item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(20),
              child: DistanceFill(item,
                  style: gf('Bricolage Grotesque', 90,
                      weight: FontWeight.w800, color: const Color(0xFFFFD6A5))),
            ),
        ],
      );
}

/// A hand-drawn loop of red marker: two slightly different ellipses.
class _MarkerRing extends CustomPainter {
  const _MarkerRing(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.9);
    final rect = Offset.zero & size;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.15);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawArc(rect, 0.2, math.pi * 1.95, false, paint);
    canvas.drawArc(rect.inflate(1.5).shift(const Offset(1, -1)), 0.9,
        math.pi * 1.4, false, paint..strokeWidth = 1.2);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkerRing old) => false;
}

class _Binding extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = const Color(0xFF8E9096);
    final hole = Paint()..color = const Color(0xFF3A3B40);
    for (var x = 4.0; x < size.width; x += 12) {
      canvas.drawCircle(Offset(x + 3, size.height - 3), 2.2, hole);
      canvas.drawArc(Rect.fromLTWH(x, 0, 6, size.height - 2), math.pi, math.pi,
          false, ring);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
