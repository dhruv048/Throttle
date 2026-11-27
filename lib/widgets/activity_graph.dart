import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../services/activity_period.dart';
import '../theme.dart';
import '../units.dart';

/// What the activity graph plots.
enum GraphMetric { distance, rides, climb, time }

/// A line over a filled area, a point per day, month or year of [stats].
/// Tap or drag along it to read any point; today's shows first.
class ActivityGraph extends StatefulWidget {
  const ActivityGraph({super.key, required this.stats, required this.metric});

  final PeriodStats stats;
  final GraphMetric metric;

  @override
  State<ActivityGraph> createState() => _ActivityGraphState();
}

class _ActivityGraphState extends State<ActivityGraph> {
  int? _selected;

  static const _height = 190.0;

  @override
  void didUpdateWidget(ActivityGraph old) {
    super.didUpdateWidget(old);
    if (old.stats.period != widget.stats.period) _selected = null;
  }

  double _value(PeriodBucket b, Units units) => switch (widget.metric) {
        GraphMetric.distance => units.distance(b.km),
        GraphMetric.rides => b.rides.toDouble(),
        GraphMetric.climb => b.climbM,
        GraphMetric.time => b.secs / 3600,
      };

  String _text(PeriodBucket b, Units units) => switch (widget.metric) {
        GraphMetric.distance => units.totalText(b.km),
        GraphMetric.rides => '${b.rides} ${b.rides == 1 ? 'ride' : 'rides'}',
        GraphMetric.climb => '${formatNumber(b.climbM.round())} m',
        GraphMetric.time => hoursMinutes(b.secs),
      };

  String get _unit => switch (widget.metric) {
        GraphMetric.distance => context.units.distanceUnit,
        GraphMetric.rides => '',
        GraphMetric.climb => 'm',
        GraphMetric.time => 'h',
      };

  void _pick(double dx, double width) {
    final n = widget.stats.buckets.length;
    final plot = width - _GraphPainter.axisWidth;
    final i = (dx / (plot / (n - 1))).round().clamp(0, widget.stats.current);
    if (i != _selected) setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    final units = context.units;
    final stats = widget.stats;
    final selected = (_selected ?? stats.current).clamp(0, stats.current);
    final bucket = stats.buckets[selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(selected == stats.current ? _now(stats.period) : bucket.label,
            style: const TextStyle(
                fontSize: 13, color: AppColors.mutedForeground)),
        const SizedBox(height: 2),
        Text(_text(bucket, units), style: displayStyle(size: 24)),
        const SizedBox(height: 14),
        SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _pick(d.localPosition.dx, box.maxWidth),
              child: CustomPaint(
                size: Size(box.maxWidth, _height),
                painter: _GraphPainter(
                  values: [for (final b in stats.buckets) _value(b, units)],
                  labels: [for (final b in stats.buckets) b.axisLabel],
                  current: stats.current,
                  selected: selected,
                  unit: _unit,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _now(ActivityPeriod p) => switch (p) {
        ActivityPeriod.week || ActivityPeriod.month => 'Today',
        ActivityPeriod.year || ActivityPeriod.all => 'This month',
      };
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.values,
    required this.labels,
    required this.current,
    required this.selected,
    required this.unit,
  });

  final List<double> values;
  final List<String> labels;
  final int current;
  final int selected;
  final String unit;

  /// Room on the right for the scale.
  static const axisWidth = 52.0;
  static const _bottom = 24.0;
  static const _top = 12.0;

  /// The scale's top: 1, 2, 2.5 or 5 times a power of ten.
  static double _niceCeil(double v) {
    if (v <= 0) return 1;
    final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (m * p >= v) return m * p;
    }
    return 10 * p;
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? formatNumber(v.round()) : v.toStringAsFixed(1);

  TextPainter _label(String text, {Color? color, FontWeight? weight}) =>
      TextPainter(
        text: TextSpan(
            text: text,
            style: monoStyle(
                size: 11,
                tracking: 0,
                weight: weight ?? FontWeight.w400,
                color: color)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final plot =
        Rect.fromLTRB(0, _top, size.width - axisWidth, size.height - _bottom);
    final top = _niceCeil(values.take(current + 1).fold(0.0, math.max));
    final n = values.length;
    final step = plot.width / (n - 1);
    Offset at(int i) => Offset(plot.left + i * step,
        plot.bottom - (values[i] / top).clamp(0.0, 1.0) * plot.height);

    // Scale: 0, half and top.
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = plot.bottom - f * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final t = _label('${_num(top * f)}${unit.isEmpty ? '' : ' $unit'}');
      t.paint(canvas, Offset(plot.right + 8, y - t.height / 2));
    }

    // Along the bottom.
    for (var i = 0; i < n; i++) {
      if (labels[i].isEmpty) continue;
      final t = _label(labels[i],
          color: i == selected ? AppColors.foreground : null,
          weight: i == selected ? FontWeight.w600 : null);
      final x = (plot.left + i * step - t.width / 2)
          .clamp(0.0, size.width - axisWidth + 8 - t.width);
      t.paint(canvas, Offset(x, plot.bottom + 8));
    }

    // The line and the area under it, up to today.
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= current; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(at(current).dx, plot.bottom)
      ..lineTo(at(0).dx, plot.bottom)
      ..close();
    canvas.drawPath(
        area, Paint()..color = AppColors.primary.withValues(alpha: 0.22));
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.primary,
    );

    // The picked point's line, behind the dots.
    final picked = at(selected);
    canvas.drawLine(
      Offset(picked.dx, plot.top - 4),
      Offset(picked.dx, plot.bottom),
      Paint()
        ..color = AppColors.foreground
        ..strokeWidth = 1.5,
    );

    final r = n > 16 ? 2.6 : 4.5;
    final fill = Paint()..color = Colors.white;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.primary;
    for (var i = 0; i <= current; i++) {
      // Many points: dots only where there's something.
      if (i == selected || n > 16 && values[i] == 0) continue;
      canvas.drawCircle(at(i), r, fill);
      canvas.drawCircle(at(i), r, ring);
    }
    canvas.drawCircle(
        picked, 13, Paint()..color = AppColors.primary.withValues(alpha: 0.25));
    canvas.drawCircle(picked, 6.5, Paint()..color = AppColors.primary);
  }

  @override
  bool shouldRepaint(_GraphPainter old) =>
      old.selected != selected ||
      old.current != current ||
      old.unit != unit ||
      !_same(old.values, values) ||
      !_same(old.labels, labels);

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
