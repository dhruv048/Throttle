import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../format.dart';
import '../../models/geo.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../units.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';
import '../track_shape.dart';

const _ink = Color(0xFF1A1C22);

/// The climb as a mountain range: the altitude profile in layers, the
/// summit flagged, and how much was climbed in huge type.
class AltitudeCard extends StatelessWidget {
  const AltitudeCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final facts = RideFacts.of(item);
    final map = showsMap(item, design);
    final backdrop = hasBackdrop(item, design);
    final big = n.hasClimb
        ? '${formatNumber(item.ride.elevationM.round())} m'
        : '${n.distance} ${n.distanceUnit}';
    final label = gf('Inter', 8.5,
        weight: FontWeight.w700,
        spacing: 2,
        color: Colors.white.withValues(alpha: 0.8));
    final peak = facts.maxAltM;
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _sky(),
          mapPadding: const EdgeInsets.fromLTRB(30, 160, 30, 200),
        ),
        if (backdrop)
          scrim([0.65, 0.25, 0, 0], stops: const [0, 0.35, 0.55, 1]),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 236,
          child: CustomPaint(
            painter: _Mountains(
              elevs: facts.elevs,
              xs: facts.hasElevs ? facts.cumKm : null,
              seed: item.ride.id.hashCode,
              label: gf('Inter', 9, weight: FontWeight.w700),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ThrottleMark(size: 12),
                  const Spacer(),
                  if (item.dateText != null)
                    Text(item.dateText!.toUpperCase(), style: label),
                ],
              ),
              const SizedBox(height: 22),
              Text(n.hasClimb ? 'CLIMBED' : 'RIDDEN', style: label),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(big, style: gf('Anton', 84, height: 1.1)),
              ),
              Text(
                  peak != null
                      ? 'to ${formatNumber(peak.round())} m at the top · ${item.headline}'
                      : item.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Inter', 11,
                      weight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.85))),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: map ? 24 : 18,
          child: Row(
            children: [
              for (final (v, l) in [
                ('${n.distance} ${n.distanceUnit}', 'DISTANCE'),
                (n.time, 'TIME'),
                ('${n.top} ${n.speedUnit}', 'TOP SPEED'),
              ])
                Expanded(
                  child: StatBlock(
                    label: l,
                    value: v,
                    valueStyle: gf('Anton', 20),
                    labelStyle: gf('Inter', 7,
                        weight: FontWeight.w700,
                        spacing: 1.4,
                        color: Colors.white60),
                  ),
                ),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }

  Widget _sky() => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1C2541), Color(0xFF5C4D7D), Color(0xFFF2A65A)],
            stops: [0, 0.5, 0.85],
          ),
        ),
      );
}

/// Layered ridges: the real altitude profile in front (or made-up ridges
/// without one), paler copies behind it, the summit flagged.
class _Mountains extends CustomPainter {
  _Mountains(
      {required this.elevs,
      required this.xs,
      required this.seed,
      required this.label});

  final List<double>? elevs;
  final List<double>? xs;
  final int seed;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 18.0, floorY = 150.0;
    List<Offset> profile(
        List<double> v, List<double>? x, double lift, double squash) {
      final lo = v.reduce(math.min), hi = v.reduce(math.max);
      final span = math.max(hi - lo, 1.0);
      return [
        for (var i = 0; i < v.length; i++)
          Offset(
            x == null
                ? i / (v.length - 1) * size.width
                : (x[i] - x.first) / (x.last - x.first) * size.width,
            floorY - lift - (v[i] - lo) / span * (floorY - top - lift) * squash,
          ),
      ];
    }

    final rnd = math.Random(seed);
    List<double> ridge(int n, double rough) {
      final phase = rnd.nextDouble() * 6;
      return [
        for (var i = 0; i < n; i++)
          math.sin(i / n * 5 + phase) * 0.6 +
              math.sin(i / n * 13 + phase * 2) * 0.25 * rough +
              math.sin(i / n * 31 + phase) * 0.1 * rough
      ];
    }

    void fill(List<Offset> pts, Color color) {
      final path = Path()..moveTo(0, size.height);
      for (final p in pts) {
        path.lineTo(p.dx, p.dy);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    fill(profile(ridge(60, 1), null, 70, 0.6),
        const Color(0xFF5A4E78).withValues(alpha: 0.7));
    fill(profile(ridge(60, 1.5), null, 45, 0.55),
        const Color(0xFF332C4A).withValues(alpha: 0.9));
    final raw = elevs == null
        ? profile(ridge(120, 2), null, 0, 0.7)
        : profile(elevs!, xs, 0, 1);
    // Keep the ends (and the summit flag) off the edges.
    final front = [
      for (final p in raw)
        Offset(16 + p.dx / size.width * (size.width - 32), p.dy)
    ];
    fill([
      Offset(0, front.first.dy),
      ...front,
      Offset(size.width, front.last.dy)
    ], const Color(0xFF12111C));
    canvas.drawPath(
        Path()..addPolygon(front, false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round
          ..color = AppColors.primary);
    if (elevs != null) {
      // The summit.
      var ti = 0;
      for (var i = 1; i < front.length; i++) {
        if (front[i].dy < front[ti].dy) ti = i;
      }
      final p = front[ti];
      final pole = Paint()
        ..color = Colors.white
        ..strokeWidth = 1.4;
      canvas.drawLine(p, p - const Offset(0, 22), pole);
      canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - 22)
            ..lineTo(p.dx + 13, p.dy - 18)
            ..lineTo(p.dx, p.dy - 14)
            ..close(),
          Paint()..color = AppColors.primary);
      final tp = TextPainter(
          text: TextSpan(
              text: '${formatNumber(elevs!.reduce(math.max).round())} m',
              style: label),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(
          canvas,
          Offset((p.dx - tp.width / 2).clamp(4, size.width - tp.width - 4),
              p.dy - 38));
    }
  }

  @override
  bool shouldRepaint(covariant _Mountains old) => !identical(old.elevs, elevs);
}

/// An engineering drawing of the route: dimensioned, labelled, with a
/// title block.
class BlueprintCard extends StatelessWidget {
  const BlueprintCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _blue = Color(0xFF1D4E89);
  static const _line = Color(0xFFEAF2FF);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final units = context.units;
    final backdrop = hasBackdrop(item, design);
    final map = showsMap(item, design);
    TextStyle mono(double size,
            {Color c = _line, FontWeight w = FontWeight.w400}) =>
        gf('IBM Plex Mono', size, color: c, weight: w, height: 1.2);
    final t = item.startedLocal, e = item.endedLocal;
    String date(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
    Widget cell(String label, String value, {int flex = 1, bool big = false}) =>
        Expanded(
          flex: flex,
          child: Container(
            padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
            decoration: BoxDecoration(
                border: Border.all(
                    color: _line.withValues(alpha: 0.8), width: 0.8)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: mono(5.5, c: _line.withValues(alpha: 0.7))),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      maxLines: 1,
                      style: mono(big ? 13 : 9, w: FontWeight.w600)),
                ),
              ],
            ),
          ),
        );
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _blue),
        const CustomPaint(painter: _BlueGrid()),
        Positioned(
          left: 18,
          top: 16,
          child: Text('RIDE GEOMETRY — FIG. 1',
              style: mono(9, w: FontWeight.w600)),
        ),
        if (backdrop)
          Positioned(
            right: 18,
            top: 16,
            width: 92,
            height: 70,
            child: Container(
              decoration:
                  BoxDecoration(border: Border.all(color: _line, width: 1)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CardMedia(
                      item: item,
                      design: design,
                      plain: const SizedBox(),
                      filter: duotone(
                          const Color(0xFF0E2A4D), const Color(0xFFD6E6FF)),
                      mapPadding: const EdgeInsets.all(8)),
                  Positioned(
                      left: 3,
                      top: 1,
                      child:
                          Text('FIG. 2', style: mono(6, w: FontWeight.w700))),
                  if (map)
                    Positioned(
                        right: 2,
                        bottom: 0,
                        child: Text('© OpenStreetMap', style: mono(5))),
                ],
              ),
            ),
          ),
        Positioned(
          left: 18,
          right: 18,
          top: backdrop ? 96 : 50,
          bottom: 116,
          child: CustomPaint(
            painter: _BlueprintDrawing(
              track: item.points,
              line: _line,
              text: mono(8, w: FontWeight.w600),
              small: mono(7),
              units: units,
              startLabel:
                  'A  ${(r.startPlace ?? 'START').toUpperCase()}${t == null ? '' : '  ${clockTime(t)}'}',
              endLabel:
                  'B  ${(r.endPlace ?? 'FINISH').toUpperCase()}${e == null ? '' : '  ${clockTime(e)}'}',
              fallback: '${n.distance} ${n.distanceUnit.toUpperCase()}',
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          height: 92,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cell('PROJECT', item.headline.toUpperCase(), flex: 3),
                    Expanded(
                      flex: 2,
                      child: Container(
                        decoration: BoxDecoration(
                            border: Border.all(
                                color: _line.withValues(alpha: 0.8),
                                width: 0.8)),
                        alignment: Alignment.center,
                        child: const ThrottleMark(
                            size: 12, color: _line, accent: _line),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cell('DRAWN BY', item.riderText.toUpperCase(), flex: 2),
                    cell('MACHINE', (item.bikeText ?? '—').toUpperCase(),
                        flex: 2),
                    cell('DATE', t == null ? '—' : date(t)),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cell('LENGTH',
                        '${n.distance} ${n.distanceUnit.toUpperCase()}'),
                    cell('TIME', hms(r.movingTimeSecs)),
                    cell('V MAX', '${n.top} ${n.speedUnit.toUpperCase()}'),
                    cell('CLIMB', '${n.climb} M'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BlueGrid extends CustomPainter {
  const _BlueGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final minor = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 0.5;
    final major = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 0.8;
    for (var x = 0.0; x <= size.width; x += 12) {
      canvas.drawLine(
          Offset(x, 0), Offset(x, size.height), (x % 60 == 0) ? major : minor);
    }
    for (var y = 0.0; y <= size.height; y += 12) {
      canvas.drawLine(
          Offset(0, y), Offset(size.width, y), (y % 60 == 0) ? major : minor);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BlueprintDrawing extends CustomPainter {
  _BlueprintDrawing({
    required this.track,
    required this.line,
    required this.text,
    required this.small,
    required this.units,
    required this.startLabel,
    required this.endLabel,
    required this.fallback,
  });

  final List<TrackPoint> track;
  final Color line;
  final TextStyle text;
  final TextStyle small;
  final Units units;
  final String startLabel;
  final String endLabel;
  final String fallback;

  void _label(Canvas canvas, String s, Offset at, TextStyle style,
      {bool centre = true, bool vertical = false}) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)
      ..layout();
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (vertical) canvas.rotate(-math.pi / 2);
    tp.paint(
        canvas,
        centre
            ? Offset(-tp.width / 2, -tp.height / 2)
            : Offset(0, -tp.height / 2));
    canvas.restore();
  }

  void _dimension(Canvas canvas, Offset a, Offset b, String label,
      {required bool vertical}) {
    final paint = Paint()
      ..color = line
      ..strokeWidth = 0.9;
    canvas.drawLine(a, b, paint);
    final d = (b - a) / (b - a).distance;
    final n = Offset(-d.dy, d.dx);
    for (final (p, dir) in [(a, d), (b, -d)]) {
      canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy)
            ..lineTo((p + dir * 7 + n * 2.5).dx, (p + dir * 7 + n * 2.5).dy)
            ..lineTo((p + dir * 7 - n * 2.5).dx, (p + dir * 7 - n * 2.5).dy)
            ..close(),
          Paint()..color = line);
    }
    final mid = (a + b) / 2;
    final tp = TextPainter(
        text: TextSpan(text: label, style: small),
        textDirection: TextDirection.ltr)
      ..layout();
    final pad = Rect.fromCenter(
        center: mid,
        width: vertical ? tp.height + 4 : tp.width + 8,
        height: vertical ? tp.width + 8 : tp.height + 2);
    canvas.drawRect(pad, Paint()..color = BlueprintCard._blue);
    _label(canvas, label, mid, small, vertical: vertical);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = line
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    if (track.length < 2) {
      final a = Offset(30, size.height / 2),
          b = Offset(size.width - 30, size.height / 2);
      canvas.drawLine(a, b, stroke);
      _dimension(
          canvas, a + const Offset(0, 30), b + const Offset(0, 30), fallback,
          vertical: false);
      return;
    }
    final sampled = downsampleTrack(track, 300);
    final pts = fitTrack(sampled, size,
        padding: const EdgeInsets.fromLTRB(16, 30, 40, 40));
    var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    // Real extents of the route, in the rider's units.
    var minLat = track.first.lat,
        maxLat = minLat,
        minLng = track.first.lng,
        maxLng = minLng;
    for (final p in track) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    final widthKm = (maxLng - minLng) *
        111.32 *
        math.cos((minLat + maxLat) / 2 * math.pi / 180);
    final heightKm = (maxLat - minLat) * 110.57;
    String fmt(double km) =>
        '${units.distance(km).toStringAsFixed(1)} ${units.distanceUnit.toUpperCase()}';
    // Bounding box, dashed.
    final box = Rect.fromLTRB(minX, minY, maxX, maxY);
    final dash = Paint()
      ..color = line.withValues(alpha: 0.5)
      ..strokeWidth = 0.7;
    void dashed(Offset a, Offset b) {
      final len = (b - a).distance;
      final d = (b - a) / len;
      for (var s = 0.0; s < len; s += 7) {
        canvas.drawLine(a + d * s, a + d * math.min(s + 3.5, len), dash);
      }
    }

    dashed(box.topLeft, box.topRight);
    dashed(box.bottomLeft, box.bottomRight);
    dashed(box.topLeft, box.bottomLeft);
    dashed(box.topRight, box.bottomRight);
    if (box.width > 30) {
      _dimension(canvas, Offset(box.left, box.bottom + 18),
          Offset(box.right, box.bottom + 18), fmt(widthKm),
          vertical: false);
    }
    if (box.height > 30) {
      _dimension(canvas, Offset(box.right + 20, box.top),
          Offset(box.right + 20, box.bottom), fmt(heightKm),
          vertical: true);
    }
    canvas.drawPath(Path()..addPolygon(pts, false), stroke);
    // A and B.
    canvas.drawCircle(pts.first, 5, Paint()..color = BlueprintCard._blue);
    canvas.drawCircle(pts.first, 5, stroke..strokeWidth = 1.6);
    canvas.drawRect(Rect.fromCenter(center: pts.last, width: 9, height: 9),
        Paint()..color = line);
    void callout(Offset p, String s, bool up) {
      final to = Offset(
          p.dx.clamp(10, size.width - 10),
          up
              ? math.max(8, box.top - 14)
              : math.min(size.height - 6, p.dy + 22));
      final leader = Paint()
        ..color = line
        ..strokeWidth = 0.8;
      canvas.drawLine(p, to, leader);
      final tp = TextPainter(
          text: TextSpan(text: s, style: text),
          textDirection: TextDirection.ltr)
        ..layout();
      final x = (to.dx - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(x, up ? to.dy - tp.height - 2 : to.dy + 2));
    }

    callout(pts.first, startLabel, pts.first.dy < pts.last.dy);
    callout(pts.last, endLabel, pts.last.dy <= pts.first.dy);
  }

  @override
  bool shouldRepaint(covariant _BlueprintDrawing old) =>
      !identical(old.track, track);
}

/// The route as a metro line: straightened to 45° angles, a station every
/// few kilometres with the time the rider passed it.
class MetroCard extends StatelessWidget {
  const MetroCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _paper = Color(0xFFF7F6F1);
  static const _line = AppColors.primary;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final facts = RideFacts.of(item);
    final units = context.units;
    final backdrop = hasBackdrop(item, design);
    final map = showsMap(item, design);
    final total = units.distance(r.distanceKm);
    final step = niceStep(total, 5);
    final stations = <(double, String)>[
      for (var d = step; d < total - step * 0.4; d += step)
        (
          d / total,
          '${d.round()} ${units.distanceUnit}'
              '${facts.timeAt(d / total) == null ? '' : ' · ${clockTime(facts.timeAt(d / total)!.toLocal())}'}'
        ),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _paper),
        if (backdrop)
          Positioned(
            left: 16,
            right: 16,
            top: 62,
            height: 112,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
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
                        right: 4,
                        bottom: 2,
                        child: OsmCredit(color: Color(0xAA000000))),
                ],
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: 16,
          child: Row(
            children: [
              const _Roundel(),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${shortPlace(r.startPlace ?? 'Start')} – ${shortPlace(r.endPlace ?? 'Finish')} line',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gf('Inter', 14,
                            weight: FontWeight.w800, color: _ink)),
                    Text(item.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gf('Inter', 9.5,
                            weight: FontWeight.w500,
                            color: _ink.withValues(alpha: 0.6))),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: backdrop ? 186 : 70,
          bottom: 60,
          child: CustomPaint(
            painter: _MetroPainter(
              track: item.points,
              stations: stations,
              start: shortPlace(r.startPlace ?? 'Start').toUpperCase(),
              end: shortPlace(r.endPlace ?? 'Finish').toUpperCase(),
              label: gf('Inter', 8, weight: FontWeight.w600, color: _ink),
              terminal: gf('Inter', 10, weight: FontWeight.w800, color: _ink),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Row(
            children: [
              Container(
                  width: 26,
                  height: 6,
                  decoration: BoxDecoration(
                      color: _line, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    '${n.distance} ${n.distanceUnit}  ·  ${n.time}  ·  top ${n.top} ${n.speedUnit}  ·  ${stations.length} stops',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        gf('Inter', 9.5, weight: FontWeight.w600, color: _ink)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A transit roundel: a ring with a bar across it bearing the name.
class _Roundel extends StatelessWidget {
  const _Roundel();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 80,
        height: 36,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: MetroCard._line, width: 7),
              ),
            ),
            Container(
              width: 80,
              height: 13,
              color: const Color(0xFF1D3F8F),
              alignment: Alignment.center,
              child: const ThrottleMark(size: 8),
            ),
          ],
        ),
      );
}

class _MetroPainter extends CustomPainter {
  _MetroPainter({
    required this.track,
    required this.stations,
    required this.start,
    required this.end,
    required this.label,
    required this.terminal,
  });

  final List<TrackPoint> track;
  final List<(double, String)> stations;
  final String start;
  final String end;
  final TextStyle label;
  final TextStyle terminal;

  List<Offset> _diagram(Rect box) {
    if (track.length < 2) return [box.centerLeft, box.centerRight];
    final raw = fitTrack(downsampleTrack(track, 300), const Size(1000, 1000));
    final key = simplifyLine(raw, 45);
    final out = <Offset>[key.first];
    for (var i = 1; i < key.length; i++) {
      final d = key[i] - key[i - 1];
      final a =
          (math.atan2(d.dy, d.dx) / (math.pi / 4)).round() * (math.pi / 4);
      out.add(out.last + Offset(math.cos(a), math.sin(a)) * d.distance);
    }
    return fitPoints(out, box);
  }

  Offset _along(List<Offset> pts, double f) {
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      total += (pts[i] - pts[i - 1]).distance;
    }
    var want = total * f;
    for (var i = 1; i < pts.length; i++) {
      final seg = (pts[i] - pts[i - 1]).distance;
      if (want <= seg) {
        return Offset.lerp(pts[i - 1], pts[i], seg == 0 ? 0 : want / seg)!;
      }
      want -= seg;
    }
    return pts.last;
  }

  (Offset, Offset) _directionAt(List<Offset> pts, double f) {
    final a = _along(pts, math.max(0, f - 0.01)),
        b = _along(pts, math.min(1, f + 0.01));
    final d = b - a;
    final len = d.distance == 0 ? 1 : d.distance;
    return (d / len.toDouble(), Offset(-d.dy, d.dx) / len.toDouble());
  }

  void _text(Canvas canvas, String s, Offset anchor, Offset normal,
      TextStyle style, Size size) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)
      ..layout();
    var p = anchor + normal * 12;
    // Place the text away from the line along the normal.
    var x = normal.dx < -0.3
        ? p.dx - tp.width
        : normal.dx > 0.3
            ? p.dx
            : p.dx - tp.width / 2;
    var y = normal.dy < -0.3
        ? p.dy - tp.height
        : normal.dy > 0.3
            ? p.dy
            : p.dy - tp.height / 2;
    x = x.clamp(0.0, size.width - tp.width);
    y = y.clamp(0.0, size.height - tp.height);
    final bg = Rect.fromLTWH(x - 2, y - 1, tp.width + 4, tp.height + 2);
    canvas.drawRRect(RRect.fromRectAndRadius(bg, const Radius.circular(2)),
        Paint()..color = MetroCard._paper.withValues(alpha: 0.9));
    tp.paint(canvas, Offset(x, y));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(36);
    final pts = _diagram(box);
    canvas.drawPath(
        Path()..addPolygon(pts, false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = MetroCard._line);
    for (final (i, (f, s)) in stations.indexed) {
      final p = _along(pts, f);
      final (_, normal) = _directionAt(pts, f);
      canvas.drawCircle(p, 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(
          p,
          5.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..color = _ink);
      _text(canvas, s, p, i.isEven ? normal : -normal, label, size);
    }
    for (final (p, name, f) in [
      (pts.first, start, 0.0),
      (pts.last, end, 1.0)
    ]) {
      canvas.drawCircle(p, 9, Paint()..color = Colors.white);
      canvas.drawCircle(
          p,
          9,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = _ink);
      final (dir, _) = _directionAt(pts, f);
      _text(canvas, name, p, f == 0 ? -dir : dir, terminal, size);
    }
  }

  @override
  bool shouldRepaint(covariant _MetroPainter old) =>
      !identical(old.track, track);
}
