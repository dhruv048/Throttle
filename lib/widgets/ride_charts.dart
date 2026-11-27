import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../models/models.dart';
import '../pro/pro.dart';
import '../pro/upgrade.dart';
import '../services/ride_profile.dart';
import '../theme.dart';
import '../units.dart';
import 'ui.dart';

/// A ride's speed over its elevation, along the road ridden. Tap or drag
/// across either to read both at that point; the two move together.
/// Nothing when the track is too short (or has no times) to chart.
///
/// Throttle Pro: free riders see them blurred, with "Upgrade to unlock".
class RideCharts extends ConsumerWidget {
  const RideCharts({super.key, required this.points});

  final List<TrackPoint> points;

  /// Whether [points] make a chart at all.
  static bool canChart(List<TrackPoint> points) =>
      RideProfile.of(points, stretches: 8) != null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isProProvider)) return _Charts(points: points);
    // Free: the titles show, the graphs are blurred; a tap anywhere asks to
    // upgrade.
    return Semantics(
      button: true,
      label: Pro.salesOpen
          ? 'Speed and elevation charts. Upgrade to unlock.'
          : 'Speed and elevation charts. Coming with Pro.',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showUpgradeSheet(context, ProFeature.charts),
        child: IgnorePointer(child: _Charts(points: points, locked: true)),
      ),
    );
  }
}

/// "Upgrade to unlock", over a locked graph.
class _UnlockPill extends StatelessWidget {
  const _UnlockPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.night,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 14,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, size: 16, color: AppColors.primary),
          const SizedBox(width: 8),
          Text(Pro.salesOpen ? 'Upgrade to unlock' : 'Coming with Pro',
              style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
          const SizedBox(width: 8),
          const ProBadge(size: 10),
        ],
      ),
    );
  }
}

class _Charts extends StatefulWidget {
  const _Charts({required this.points, this.locked = false});

  final List<TrackPoint> points;

  /// Free rider: titles only; the graphs blurred, no numbers.
  final bool locked;

  @override
  State<_Charts> createState() => _RideChartsState();
}

class _RideChartsState extends State<_Charts> {
  late RideProfile? _profile = RideProfile.of(widget.points);

  /// The stretch being read; null when not touched.
  int? _at;

  static const _speedColor = AppColors.primary;
  static const _elevColor = Color(0xFF5B7FA6);

  @override
  void didUpdateWidget(_Charts old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points) &&
        old.points.length != widget.points.length) {
      _profile = RideProfile.of(widget.points);
      _at = null;
    }
  }

  void _touch(double dx, double width) {
    final n = _profile!.km.length;
    final i = (dx / width * n).floor().clamp(0, n - 1);
    if (i != _at) setState(() => _at = i);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (profile == null) return const SizedBox.shrink();
    final units = context.units;
    final at = _at;
    final speeds = [for (final s in profile.speedKmh) units.speed(s)];
    final top = speeds.reduce(math.max);
    final locked = widget.locked;
    // Free riders' tracks are saved without altitudes; locked, a gentle
    // stand-in shows (it's blurred either way).
    final elev = profile.elevM ??
        (locked
            ? [
                for (var i = 0; i < profile.km.length; i++)
                  1000 + 40 * math.sin(i / profile.km.length * math.pi * 2.5),
              ]
            : null);

    Widget chart(List<double> ys, Color color, {required double floor}) =>
        SizedBox(
          height: 96,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _touch(d.localPosition.dx, box.maxWidth),
              onHorizontalDragStart: (d) =>
                  _touch(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _touch(d.localPosition.dx, box.maxWidth),
              onHorizontalDragEnd: (_) => setState(() => _at = null),
              onTapUp: (_) => setState(() => _at = null),
              child: locked
                  // Clearly a graph, but not readable.
                  ? ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                      child: CustomPaint(
                        size: Size(box.maxWidth, 96),
                        painter: _AreaPainter(ys, color, floor: floor),
                      ),
                    )
                  : CustomPaint(
                      size: Size(box.maxWidth, 96),
                      painter: _AreaPainter(ys, color, floor: floor, at: at),
                    ),
            ),
          ),
        );

    final where = at == null
        ? null
        : '${units.fixed(profile.km[at], 1)} ${units.distanceUnit}';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (locked) ...[
            Text('Speed and elevation chart', style: displayStyle(size: 17)),
            const SizedBox(height: 12),
          ],
          _Header(
            label: 'Speed',
            color: _speedColor,
            value: locked
                ? null
                : at == null
                    ? 'top ${top.round()} ${units.speedUnit}'
                    : '${speeds[at].round()} ${units.speedUnit} · $where',
          ),
          const SizedBox(height: 8),
          locked
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    chart(speeds, _speedColor, floor: 0),
                    const _UnlockPill(),
                  ],
                )
              : chart(speeds, _speedColor, floor: 0),
          if (elev != null) ...[
            const SizedBox(height: 16),
            _Header(
              label: 'Elevation',
              color: _elevColor,
              value: locked
                  ? null
                  : at == null
                      ? '${formatNumber(elev.reduce(math.min).round())}–'
                          '${formatNumber(elev.reduce(math.max).round())} m'
                      : '${formatNumber(elev[at].round())} m · $where',
            ),
            const SizedBox(height: 8),
            chart(elev, _elevColor,
                // Some ground under the lowest point, so a flat ride
                // doesn't look like a cliff.
                floor: elev.reduce(math.min) -
                    math.max(
                        10,
                        (elev.reduce(math.max) - elev.reduce(math.min)) *
                            0.25)),
          ],
          if (!locked) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text('0', style: monoStyle(size: 10, tracking: 0)),
                const Spacer(),
                Text(units.shortText(profile.totalKm),
                    style: monoStyle(size: 10, tracking: 0)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.label, required this.color, this.value});

  final String label;
  final Color color;

  /// Null when locked: a PRO badge instead.
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        LabelMono(label),
        const Spacer(),
        if (value case final value?)
          Text(value,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()]))
        else
          const ProBadge(size: 9),
      ],
    );
  }
}

/// A line over a soft fill, with a hairline and dot at [at].
class _AreaPainter extends CustomPainter {
  _AreaPainter(this.ys, this.color, {required this.floor, this.at});

  final List<double> ys;
  final Color color;
  final double floor;
  final int? at;

  @override
  void paint(Canvas canvas, Size size) {
    if (ys.length < 2) return;
    final high = ys.reduce(math.max);
    final span = math.max(1e-6, high - floor);
    const pad = 4.0;
    Offset point(int i) => Offset(
          i / (ys.length - 1) * size.width,
          pad + (1 - (ys[i] - floor) / span) * (size.height - pad * 2),
        );

    // Faint rule at the top value, and the ground line.
    final rule = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - 0.5),
        Offset(size.width, size.height - 0.5), rule);
    canvas.drawLine(const Offset(0, pad), Offset(size.width, pad),
        rule..color = AppColors.border.withValues(alpha: 0.6));

    final line = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < ys.length; i++) {
      // Smooth through midpoints, so the line doesn't look jagged.
      final a = point(i - 1), b = point(i);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      line.quadraticBezierTo(a.dx, a.dy, mid.dx, mid.dy);
    }
    final end = point(ys.length - 1);
    line.lineTo(end.dx, end.dy);

    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.02)
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final i = at;
    if (i != null) {
      final p = point(i);
      canvas.drawLine(
          Offset(p.dx, 0),
          Offset(p.dx, size.height),
          Paint()
            ..color = AppColors.foreground.withValues(alpha: 0.35)
            ..strokeWidth = 1);
      canvas.drawCircle(p, 5, Paint()..color = Colors.white);
      canvas.drawCircle(
          p,
          5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
    }
  }

  @override
  bool shouldRepaint(_AreaPainter old) =>
      old.at != at || !identical(old.ys, ys) || old.color != color;
}
