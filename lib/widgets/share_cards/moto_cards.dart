import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme.dart';
import '../../units.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

/// Race telemetry: the speed trace with the top speed and average marked,
/// sector times coloured like a timing screen, and a track map.
class TelemetryCard extends StatelessWidget {
  const TelemetryCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _bg = Color(0xFF0D0F13);
  static const _purple = Color(0xFFB14EFF);
  static const _green = Color(0xFF2ECC71);
  static const _yellow = Color(0xFFF4D03F);
  static const _dim = Color(0xFF8A919E);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final facts = RideFacts.of(item);
    final photo = showsPhoto(item, design);
    final map = showsMap(item, design);
    final units = context.units;
    TextStyle cp(double size,
            {Color c = Colors.white, FontWeight w = FontWeight.w600}) =>
        gf('Chakra Petch', size, color: c, weight: w);
    final sectors = facts.sectorSecs(3);
    final best =
        sectors == null ? -1 : sectors.indexOf(sectors.reduce(math.min));
    final worst =
        sectors == null ? -1 : sectors.indexOf(sectors.reduce(math.max));

    return Stack(
      fit: StackFit.expand,
      children: [
        if (photo) ...[
          ShareCardBackground(
              item: item,
              design: design,
              plain: const SizedBox(),
              mapPadding: EdgeInsets.zero),
          ColoredBox(color: _bg.withValues(alpha: 0.8)),
        ] else
          const ColoredBox(color: _bg),
        const CustomPaint(painter: _CarbonPainter()),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(width: 4, height: 30, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const ThrottleMark(size: 10),
                            Text('  TELEMETRY', style: cp(11, c: _dim)),
                          ],
                        ),
                        Text(item.headline.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: cp(15, w: FontWeight.w700)),
                      ],
                    ),
                  ),
                  if (facts.hasTrack)
                    Container(
                      width: 92,
                      height: 66,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        border: Border.all(color: Colors.white24),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (map)
                            CardMedia(
                                item: item,
                                design: design,
                                plain: const SizedBox(),
                                mapPadding: const EdgeInsets.all(8))
                          else
                            RouteArt(
                                item: item,
                                width: 2,
                                heat: heatColors,
                                padding: const EdgeInsets.all(8)),
                          Positioned(
                              left: 4,
                              top: 2,
                              child: Text('TRACK', style: cp(6.5, c: _dim))),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('SPEED', style: cp(8, c: _dim)),
                  Text(
                      '  ${n.speedUnit.toUpperCase()} / ${n.distanceUnit.toUpperCase()}',
                      style: cp(8, c: _dim.withValues(alpha: 0.6))),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 150,
                child: facts.hasSpeeds
                    ? CustomPaint(
                        painter: _SpeedTrace(
                          speeds: [
                            for (final s in facts.speeds!) units.speed(s)
                          ],
                          xs: facts.cumKm.sublist(1),
                          avg: units.speed(item.ride.avgSpeedKmh),
                          top: units.speed(item.ride.maxSpeedKmh),
                          label: cp(8, c: _dim),
                          topLabel: cp(11, w: FontWeight.w700),
                        ),
                      )
                    : Center(
                        child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(n.top,
                              style:
                                  cp(96, c: heatColors[2], w: FontWeight.w700)),
                          Text('TOP ${n.speedUnit.toUpperCase()}',
                              style: cp(12, c: _dim)),
                        ],
                      )),
              ),
              if (facts.hasElevs) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('ALT', style: cp(8, c: _dim)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 26,
                        child: CustomPaint(
                          painter: ProfilePainter(facts.elevs!,
                              xs: facts.cumKm,
                              line: Colors.white54,
                              width: 1,
                              fill: Colors.white12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${facts.maxAltM!.round()} m', style: cp(8, c: _dim)),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              if (sectors != null)
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: (i == best
                                    ? _purple
                                    : i == worst
                                        ? _yellow
                                        : _green)
                                .withValues(alpha: 0.18),
                            border: Border(
                              top: BorderSide(
                                  color: i == best
                                      ? _purple
                                      : i == worst
                                          ? _yellow
                                          : _green,
                                  width: 3),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text('S${i + 1}', style: cp(8, c: _dim)),
                              Text(hms(sectors[i]),
                                  style: cp(15, w: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              const Spacer(),
              Row(
                children: [
                  for (final (l, v, u, c) in [
                    ('DIST', n.distance, n.distanceUnit, Colors.white),
                    ('TIME', hms(item.ride.movingTimeSecs), '', Colors.white),
                    ('AVG', n.avg, n.speedUnit, Colors.white),
                    ('TOP', n.top, n.speedUnit, heatColors[2]),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: StatBlock(
                          label: l,
                          value: v,
                          unit: u.isEmpty ? null : u,
                          labelFirst: true,
                          valueStyle: cp(20, c: c, w: FontWeight.w700),
                          unitStyle: cp(9, c: _dim),
                          labelStyle: cp(8, c: _dim),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 2, child: OsmCredit()),
      ],
    );
  }
}

class _CarbonPainter extends CustomPainter {
  const _CarbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.025);
    const s = 6.0;
    for (var y = 0.0; y < size.height; y += s) {
      for (var x = 0.0; x < size.width; x += s) {
        if (((x + y) / s).round().isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, s, s / 2), paint);
        } else {
          canvas.drawRect(Rect.fromLTWH(x, y + s / 2, s / 2, s / 2), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Speed against distance, coloured by speed, with gridlines, the average
/// as a dashed line and the top speed flagged.
class _SpeedTrace extends CustomPainter {
  _SpeedTrace({
    required this.speeds,
    required this.xs,
    required this.avg,
    required this.top,
    required this.label,
    required this.topLabel,
  });

  final List<double> speeds;
  final List<double> xs;
  final double avg;

  /// The ride's recorded top speed, which the smoothed trace can fall a
  /// little short of.
  final double top;
  final TextStyle label;
  final TextStyle topLabel;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 22.0;
    final w = size.width - left, h = size.height;
    final scale = (math.max(top, speeds.reduce(math.max)) / 20).ceil() * 20.0;
    double y(double v) => h - v / scale * h;
    double x(int i) => left + (xs[i] - xs.first) / (xs.last - xs.first) * w;
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var v = 0.0; v <= scale; v += scale <= 100 ? 20 : 40) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      final tp = TextPainter(
          text: TextSpan(text: '${v.round()}', style: label),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(0, y(v) - tp.height / 2));
    }
    final heat = normalisedSpeeds(speeds);
    final fill = Path()..moveTo(x(0), h);
    for (var i = 0; i < speeds.length; i++) {
      fill.lineTo(x(i), y(speeds[i]));
    }
    fill
      ..lineTo(x(speeds.length - 1), h)
      ..close();
    canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              heatColors[2].withValues(alpha: 0.35),
              heatColors[0].withValues(alpha: 0.02)
            ],
          ).createShader(Offset.zero & size));
    final line = Paint()
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < speeds.length - 1; i++) {
      canvas.drawLine(
          Offset(x(i), y(speeds[i])),
          Offset(x(i + 1), y(speeds[i + 1])),
          line..color = lerpColors(heatColors, heat[i]));
    }
    // Average.
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var dx = left; dx < size.width; dx += 8) {
      canvas.drawLine(Offset(dx, y(avg)), Offset(dx + 4, y(avg)), dash);
    }
    final avgTp = TextPainter(
        text: TextSpan(
            text: 'AVG ${avg.round()}',
            style: label.copyWith(color: Colors.white70)),
        textDirection: TextDirection.ltr)
      ..layout();
    avgTp.paint(
        canvas, Offset(size.width - avgTp.width, y(avg) - avgTp.height - 1));
    // Top speed.
    var ti = 0;
    for (var i = 1; i < speeds.length; i++) {
      if (speeds[i] > speeds[ti]) ti = i;
    }
    final p = Offset(x(ti), y(speeds[ti]));
    canvas.drawCircle(p, 4, Paint()..color = Colors.white);
    final tp = TextPainter(
        text: TextSpan(text: 'TOP ${top.round()}', style: topLabel),
        textDirection: TextDirection.ltr)
      ..layout();
    final boxX =
        (p.dx - tp.width / 2 - 5).clamp(left, size.width - tp.width - 10);
    final box = Rect.fromLTWH(
        boxX, math.max(0, p.dy - tp.height - 12), tp.width + 10, tp.height + 4);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)),
        Paint()..color = heatColors[2]);
    tp.paint(canvas, box.topLeft + const Offset(5, 2));
  }

  @override
  bool shouldRepaint(covariant _SpeedTrace old) =>
      !identical(old.speeds, speeds);
}

/// A motorcycle club's back patch on a leather vest: a top rocker, the
/// centre patch with the route, a bottom rocker with the destination.
class PatchCard extends StatelessWidget {
  const PatchCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _patch = Color(0xFF111111);
  static const _thread = Color(0xFFF2E6C9);
  static const _red = Color(0xFFB3261E);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final rocker = gf('Black Ops One', 22, color: _thread, spacing: 1);
    final destination = item.destination.toUpperCase();
    final t = item.startedLocal;
    return Stack(
      fit: StackFit.expand,
      children: [
        const _Leather(),
        // Rockers.
        CustomPaint(
          painter: _RockerPainter(
            top: 'THROTTLE RIDERS',
            bottom: destination,
            style: rocker,
            fill: _patch,
            border: _red,
            thread: _thread,
          ),
        ),
        // Centre patch: the photo, map or route in a stitched circle.
        Positioned(
          left: 0,
          right: 0,
          top: 112,
          child: Center(
            child: Container(
              width: 176,
              height: 176,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _patch,
                border: Border.all(color: _red, width: 7),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0xAA000000),
                      blurRadius: 6,
                      offset: Offset(0, 4)),
                ],
              ),
              padding: const EdgeInsets.all(5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipOval(
                    child: CardMedia(
                      item: item,
                      design: design,
                      plain: _plain(),
                      filter: showsPhoto(item, design)
                          ? greyscale(contrast: 1.3)
                          : null,
                      mapPadding: const EdgeInsets.all(30),
                    ),
                  ),
                  const CustomPaint(painter: _StitchRing(_thread)),
                ],
              ),
            ),
          ),
        ),
        // Side patches, below the bottom rocker.
        Positioned(
          left: 0,
          right: 0,
          top: 372,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _sidePatch('${n.distance} ${n.distanceUnit.toUpperCase()}'),
              const SizedBox(width: 10),
              _sidePatch('${n.top} ${n.speedUnit.toUpperCase()}'),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 14,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              color: const Color(0xFFE9E2D0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ThrottleMark(size: 6.5, color: _patch),
                  Text(
                      '  ·  ${n.time.toUpperCase()}'
                      '${t == null ? '' : '  ·  ${t.day}.${t.month}.${t.year % 100}'}',
                      style: gf('Inter', 7,
                          weight: FontWeight.w600,
                          color: _patch,
                          spacing: 1.2)),
                ],
              ),
            ),
          ),
        ),
        if (showsMap(item, design))
          const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }

  Widget _sidePatch(String text) => Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: BoxDecoration(
          color: _patch,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _red, width: 3),
          boxShadow: const [
            BoxShadow(
                color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 3))
          ],
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            border:
                Border.all(color: _thread.withValues(alpha: 0.6), width: 0.8),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(text, style: gf('Black Ops One', 15, color: _thread)),
        ),
      );

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: _patch),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(30),
              child: RouteArt(item: item, width: 3.4, color: _thread),
            ),
          if (!item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(28),
              child: DistanceFill(item,
                  style: gf('Black Ops One', 60, color: _thread)),
            ),
        ],
      );
}

class _Leather extends StatelessWidget {
  const _Leather();

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.3, -0.5),
                radius: 1.3,
                colors: [Color(0xFF3A2F2A), Color(0xFF1A1513)],
              ),
            ),
          ),
          CustomPaint(
              painter: GrainPainter(opacity: 0.1, density: 0.3, seed: 12)),
        ],
      );
}

/// Arched rockers above and below the centre patch, with stitched edges and
/// lettering along the arc.
class _RockerPainter extends CustomPainter {
  _RockerPainter({
    required this.top,
    required this.bottom,
    required this.style,
    required this.fill,
    required this.border,
    required this.thread,
  });

  final String top;
  final String bottom;
  final TextStyle style;
  final Color fill;
  final Color border;
  final Color thread;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, 200);
    _rocker(canvas, c, 150, 108, true, top);
    _rocker(canvas, c, 150, 108, false, bottom);
  }

  void _rocker(Canvas canvas, Offset c, double outer, double inner, bool up,
      String text) {
    const sweep = math.pi * 0.62;
    final start = up ? -math.pi / 2 - sweep / 2 : math.pi / 2 - sweep / 2;
    final path = Path()
      ..arcTo(Rect.fromCircle(center: c, radius: outer), start, sweep, true)
      ..arcTo(Rect.fromCircle(center: c, radius: inner), start + sweep, -sweep,
          false)
      ..close();
    canvas.drawShadow(path, Colors.black, 6, false);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = border);
    // Stitching just inside the edge.
    final stitch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = thread.withValues(alpha: 0.7);
    for (final r in [outer - 6, inner + 6]) {
      final arc = Path()
        ..arcTo(Rect.fromCircle(center: c, radius: r), start + 0.03,
            sweep - 0.06, true);
      for (final m in arc.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 6) {
          canvas.drawPath(m.extractPath(d, d + 3), stitch);
        }
      }
    }
    final mid = (outer + inner) / 2;
    canvas.save();
    canvas.translate(c.dx - mid, c.dy - mid);
    final fitted = _fit(text, mid * sweep * 0.86);
    CircleTextPainter(text, fitted,
            radius: mid - fitted.fontSize! * 0.35,
            startAngle: up ? 0 : math.pi,
            bottom: !up)
        .paint(canvas, Size(mid * 2, mid * 2));
    canvas.restore();
  }

  /// [style], shrunk until [text] fits along [length].
  TextStyle _fit(String text, double length) {
    var s = style;
    for (var i = 0; i < 10; i++) {
      final tp = TextPainter(
          text: TextSpan(text: text, style: s),
          textDirection: TextDirection.ltr)
        ..layout();
      if (tp.width <= length) break;
      s = s.copyWith(fontSize: s.fontSize! * 0.9);
    }
    return s;
  }

  @override
  bool shouldRepaint(covariant _RockerPainter old) =>
      old.top != top || old.bottom != bottom;
}

class _StitchRing extends CustomPainter {
  const _StitchRing(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 4;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.8);
    final ring = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    for (final m in ring.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
