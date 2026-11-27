/// What the ride cards share: numbers worked out from a ride's track, fonts,
/// and the painters and effects several styles draw with.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../format.dart';
import '../../models/geo.dart';
import '../../models/models.dart';
import '../../units.dart';
import '../../theme.dart';
import '../skeleton.dart';
import '../track_shape.dart';
import '../tracked_route_map.dart';
import 'design.dart';

/// A Google font by its name on fonts.google.com ("Anton", "Space Mono").
TextStyle gf(
  String family,
  double size, {
  Color color = Colors.white,
  FontWeight? weight,
  double height = 1,
  double? spacing,
  FontStyle? style,
  List<Shadow>? shadows,
  Paint? foreground,
}) =>
    // Inter comes with the app (every weight under one family), so it
    // needn't be fetched.
    (family == 'Inter' ? _bundled : GoogleFonts.getFont)(
      family,
      fontSize: size,
      color: foreground == null ? color : null,
      foreground: foreground,
      fontWeight: weight,
      height: height,
      letterSpacing: spacing,
      fontStyle: style,
      shadows: shadows,
    );

/// [GoogleFonts.getFont]'s signature, for a font bundled with the app.
TextStyle _bundled(
  String family, {
  double? fontSize,
  Color? color,
  Paint? foreground,
  FontWeight? fontWeight,
  double? height,
  double? letterSpacing,
  FontStyle? fontStyle,
  List<Shadow>? shadows,
}) =>
    TextStyle(
      fontFamily: family,
      fontSize: fontSize,
      color: color,
      foreground: foreground,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
      fontStyle: fontStyle,
      shadows: shadows,
    );

/// "1h 30m", "45m".
String hm(int secs) {
  final m = (secs / 60).round();
  if (m < 60) return '${m == 0 && secs > 0 ? 1 : m}m';
  return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

/// "1:30:00", "12:05".
String hms(int secs) {
  final h = secs ~/ 3600, m = secs % 3600 ~/ 60, s = secs % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// "October".
String monthName(DateTime t) => monthNames[t.month - 1];

/// Ride numbers the cards draw from beyond the ride's own totals, worked out
/// once per ride from its track.
class RideFacts {
  RideFacts._(this.item) {
    final raw = item.points;
    pts = raw.length < 2 ? const [] : downsampleTrack(raw, 500);
    var d = 0.0;
    cumKm = [
      for (var i = 0; i < pts.length; i++)
        d += i == 0 ? 0 : metresBetween(pts[i - 1], pts[i]) / 1000,
    ];
    speeds = pts.length < 2 ? null : trackSpeedsKmh(pts);
    final e = [for (final p in pts) p.elev];
    if (pts.length >= 2 && e.every((x) => x != null)) {
      final xs = e.cast<double>();
      elevs = [
        for (var i = 0; i < xs.length; i++)
          mean(xs.sublist(math.max(0, i - 3), math.min(xs.length, i + 4))),
      ];
    } else {
      elevs = null;
    }
    bends = pts.length >= 2 ? _countBends() : 0;
  }

  factory RideFacts.of(FeedItem item) => _cache[item] ??= RideFacts._(item);
  static final _cache = Expando<RideFacts>();

  final FeedItem item;

  /// The track, at most 500 points.
  late final List<TrackPoint> pts;

  /// How far along the track each of [pts] is, in km (as the track measures
  /// it, which can differ a little from the ride's distance).
  late final List<double> cumKm;

  /// Speed on each stretch between [pts], km/h; null without times.
  late final List<double>? speeds;

  /// Altitude at each of [pts], smoothed, metres; null without altitudes.
  late final List<double>? elevs;

  /// Corners: places the road turned sharply.
  late final int bends;

  bool get hasTrack => pts.length >= 2;
  bool get hasSpeeds => speeds != null && speeds!.isNotEmpty;
  bool get hasElevs => elevs != null;

  double? get maxAltM => elevs?.reduce(math.max);

  /// Seconds to ride each of [n] equal stretches of the track; null without
  /// times.
  List<int>? sectorSecs(int n) {
    if (!hasTrack || pts.any((p) => p.t == null) || cumKm.last <= 0) {
      return null;
    }
    final marks = [for (var k = 0; k <= n; k++) timeAt(k / n)!];
    return [
      for (var k = 0; k < n; k++) marks[k + 1].difference(marks[k]).inSeconds,
    ];
  }

  /// When the rider was [fraction] (0–1) of the way along the track; null
  /// without times.
  DateTime? timeAt(double fraction) {
    if (!hasTrack || pts.any((p) => p.t == null)) return null;
    final km = cumKm.last * fraction.clamp(0.0, 1.0);
    var i = 1;
    while (i < cumKm.length - 1 && cumKm[i] < km) {
      i++;
    }
    final a = cumKm[i - 1], b = cumKm[i];
    final f = b > a ? ((km - a) / (b - a)).clamp(0.0, 1.0) : 0.0;
    final ta = pts[i - 1].t!, tb = pts[i].t!;
    return ta.add(tb.difference(ta) * f);
  }

  int _countBends() {
    // Headings every ~120 m, and a corner wherever they swing hard.
    final step = 0.12;
    final samples = <TrackPoint>[pts.first];
    var next = step;
    for (var i = 1; i < pts.length; i++) {
      if (cumKm[i] >= next) {
        samples.add(pts[i]);
        next = cumKm[i] + step;
      }
    }
    if (samples.length < 3) return 0;
    var count = 0;
    var cooling = 0;
    for (var i = 2; i < samples.length; i++) {
      final a = _bearing(samples[i - 2], samples[i - 1]);
      final b = _bearing(samples[i - 1], samples[i]);
      var turn = (b - a).abs() % 360;
      if (turn > 180) turn = 360 - turn;
      if (cooling > 0) {
        cooling--;
      } else if (turn > 40) {
        count++;
        cooling = 1;
      }
    }
    return count;
  }
}

double _bearing(TrackPoint a, TrackPoint b) {
  final p1 = a.lat * math.pi / 180, p2 = b.lat * math.pi / 180;
  final dl = (b.lng - a.lng) * math.pi / 180;
  final y = math.sin(dl) * math.cos(p2);
  final x =
      math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

/// The numbers every card prints, in the rider's units.
class CardNumbers {
  CardNumbers(this.item, this.units);

  final FeedItem item;
  final Units units;

  RideRecord get r => item.ride;

  /// "42.4".
  String get distance => units.short(r.distanceKm);

  /// "km".
  String get distanceUnit => units.distanceUnit;

  /// "kilometres", "miles".
  String get distanceWord => units == Units.metric ? 'kilometres' : 'miles';

  /// "72".
  String get top => '${units.speed(r.maxSpeedKmh).round()}';

  /// "28".
  String get avg => '${units.speed(r.avgSpeedKmh).round()}';

  /// "km/h".
  String get speedUnit => units.speedUnit;

  /// "1h 30m".
  String get time => hm(r.movingTimeSecs);

  /// "820".
  String get climb => formatNumber(r.elevationM.round());
  bool get hasClimb => r.elevationM >= 1;
}

extension CardNumbersOf on BuildContext {
  /// The ride's numbers in this rider's units.
  CardNumbers numbers(FeedItem item) => CardNumbers(item, units);
}

/// The route's shape, fitted into the space it's given: a line in [color],
/// with an optional casing, glow and end dots; coloured by speed with
/// [heat].
class RoutePainter extends CustomPainter {
  RoutePainter(
    this.track, {
    this.color = Colors.white,
    this.width = 3,
    this.padding = const EdgeInsets.all(12),
    this.casing,
    this.glow,
    this.shadow = false,
    this.startDot,
    this.endDot,
    this.heat,
    this.dash,
  });

  final List<TrackPoint> track;
  final Color color;
  final double width;
  final EdgeInsets padding;
  final Color? casing;
  final Color? glow;
  final bool shadow;
  final Color? startDot;
  final Color? endDot;

  /// Colours from slow to fast; needs times on the track.
  final List<Color>? heat;

  /// Dash length; null for a solid line.
  final double? dash;

  @override
  void paint(Canvas canvas, Size size) {
    if (track.length < 2) return;
    final sampled = downsampleTrack(track, 400);
    final pts = fitTrack(sampled, size, padding: padding);
    final path = Path()..addPolygon(pts, false);
    Paint stroke(double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (shadow) {
      canvas.drawPath(
          path.shift(const Offset(0, 2)),
          stroke(width * 2.4)
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    }
    if (glow != null) {
      canvas.drawPath(
          path,
          stroke(width * 5)
            ..color = glow!.withValues(alpha: glow!.a * 0.45)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 3));
      canvas.drawPath(
          path,
          stroke(width * 2)
            ..color = glow!.withValues(alpha: glow!.a * 0.6)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, width));
    }
    if (casing != null) {
      canvas.drawPath(path, stroke(width * 2.2)..color = casing!);
    }
    final speeds = heat == null ? null : trackSpeedsKmh(sampled);
    if (heat != null) {
      final h = _normalise(speeds, pts.length - 1);
      for (var i = 0; i < pts.length - 1; i++) {
        canvas.drawLine(
            pts[i], pts[i + 1], stroke(width)..color = lerpColors(heat!, h[i]));
      }
    } else if (dash != null) {
      for (final metric in path.computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += dash! * 2) {
          canvas.drawPath(
              metric.extractPath(d, d + dash!), stroke(width)..color = color);
        }
      }
    } else {
      canvas.drawPath(path, stroke(width)..color = color);
    }
    if (startDot != null) {
      canvas.drawCircle(pts.first, width * 1.5, Paint()..color = startDot!);
    }
    if (endDot != null) {
      canvas.drawCircle(pts.last, width * 1.7, Paint()..color = endDot!);
      canvas.drawCircle(
          pts.last, width * 0.7, Paint()..color = casing ?? Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant RoutePainter old) =>
      !identical(old.track, track) || old.color != color;
}

/// [speeds] scaled 0 (slow) to 1 (fast), ignoring the extremes; a ramp from
/// start to finish without them.
List<double> _normalise(List<double>? speeds, int n) {
  if (speeds == null || speeds.isEmpty) {
    return [for (var i = 0; i < n; i++) n <= 1 ? 0.5 : i / (n - 1)];
  }
  final sorted = [...speeds]..sort();
  final lo = sorted[(sorted.length * 0.08).floor()];
  final hi =
      sorted[math.min(sorted.length - 1, (sorted.length * 0.96).floor())];
  return [
    for (final s in speeds)
      hi > lo ? ((s - lo) / (hi - lo)).clamp(0.0, 1.0) : 0.5
  ];
}

/// Speeds scaled 0 (slow) to 1 (fast).
List<double> normalisedSpeeds(List<double> speeds) =>
    _normalise(speeds, speeds.length);

/// The colour [t] (0–1) of the way along [colors].
Color lerpColors(List<Color> colors, double t) {
  if (colors.length == 1) return colors.first;
  final x = t.clamp(0.0, 1.0) * (colors.length - 1);
  final i = math.min(x.floor(), colors.length - 2);
  return Color.lerp(colors[i], colors[i + 1], x - i)!;
}

/// A line chart of [values] against [xs] (e.g. altitude against distance),
/// filled underneath.
class ProfilePainter extends CustomPainter {
  ProfilePainter(
    this.values, {
    this.xs,
    this.line = Colors.white,
    this.width = 2,
    this.fill,
    this.fillGradient,
    this.heat,
    this.floor,
    this.padTop = 0.1,
    this.marker,
  });

  final List<double> values;
  final List<double>? xs;
  final Color line;
  final double width;
  final Color? fill;
  final List<Color>? fillGradient;

  /// Colour the line by its own value, low to high.
  final List<Color>? heat;

  /// The value at the bottom edge; else a little under the lowest.
  final double? floor;
  final double padTop;

  /// Where to mark the highest point.
  final Color? marker;

  List<Offset> points(Size size) {
    if (values.length < 2) return const [];
    final lo = floor ?? values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = math.max(hi - lo, 1e-6);
    final x0 = xs?.first ?? 0.0;
    final x1 = xs?.last ?? (values.length - 1).toDouble();
    return [
      for (var i = 0; i < values.length; i++)
        Offset(
          ((xs?[i] ?? i.toDouble()) - x0) /
              math.max(x1 - x0, 1e-6) *
              size.width,
          size.height - (values[i] - lo) / span * size.height * (1 - padTop),
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pts = points(size);
    if (pts.isEmpty) return;
    final path = Path()..addPolygon(pts, false);
    if (fill != null || fillGradient != null) {
      final area = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      final paint = Paint();
      if (fillGradient != null) {
        paint.shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: fillGradient!,
        ).createShader(Offset.zero & size);
      } else {
        paint.color = fill!;
      }
      canvas.drawPath(area, paint);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (heat != null) {
      final lo = values.reduce(math.min), hi = values.reduce(math.max);
      for (var i = 0; i < pts.length - 1; i++) {
        final f = hi > lo ? (values[i] - lo) / (hi - lo) : 0.5;
        canvas.drawLine(
            pts[i], pts[i + 1], stroke..color = lerpColors(heat!, f));
      }
    } else if (width > 0) {
      canvas.drawPath(path, stroke..color = line);
    }
    if (marker != null) {
      var top = 0;
      for (var i = 1; i < values.length; i++) {
        if (values[i] > values[top]) top = i;
      }
      canvas.drawCircle(pts[top], width * 2.4, Paint()..color = marker!);
      canvas.drawCircle(pts[top], width, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant ProfilePainter old) =>
      !identical(old.values, values) || old.line != line;
}

/// Film grain: fine light and dark specks, the same every time.
class GrainPainter extends CustomPainter {
  GrainPainter({this.opacity = 0.08, this.density = 0.08, this.seed = 1});

  final double opacity;

  /// Specks per square logical pixel.
  final double density;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final n = (size.width * size.height * density).round();
    final light = Float32List(n), dark = Float32List(n);
    var li = 0, di = 0;
    for (var i = 0; i < n ~/ 2; i++) {
      final x = rnd.nextDouble() * size.width,
          y = rnd.nextDouble() * size.height;
      if (rnd.nextBool()) {
        light[li++] = x;
        light[li++] = y;
      } else {
        dark[di++] = x;
        dark[di++] = y;
      }
    }
    final paint = Paint()
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;
    canvas.drawRawPoints(ui.PointMode.points, light.sublist(0, li),
        paint..color = Colors.white.withValues(alpha: opacity));
    canvas.drawRawPoints(ui.PointMode.points, dark.sublist(0, di),
        paint..color = Colors.black.withValues(alpha: opacity * 1.2));
  }

  @override
  bool shouldRepaint(covariant GrainPainter old) =>
      old.opacity != opacity || old.seed != seed;
}

/// A grid of dots growing from nothing at [from] to [maxRadius] at [to]:
/// a print's halftone.
class HalftonePainter extends CustomPainter {
  HalftonePainter({
    required this.color,
    this.spacing = 7,
    this.maxRadius = 3,
    this.from = Alignment.topCenter,
    this.to = Alignment.bottomCenter,
    this.angle = math.pi / 4,
  });

  final Color color;
  final double spacing;
  final double maxRadius;
  final Alignment from;
  final Alignment to;
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final a = from.alongSize(size), b = to.alongSize(size);
    final ab = b - a;
    final len2 = ab.distanceSquared;
    final paint = Paint()..color = color;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final diag = size.longestSide * 1.5;
    final c = size.center(Offset.zero);
    final cosA = math.cos(angle), sinA = math.sin(angle);
    for (var u = -diag; u < diag; u += spacing) {
      for (var v = -diag; v < diag; v += spacing) {
        final p = c + Offset(u * cosA - v * sinA, u * sinA + v * cosA);
        if (p.dx < -spacing ||
            p.dy < -spacing ||
            p.dx > size.width + spacing ||
            p.dy > size.height + spacing) {
          continue;
        }
        final t = len2 == 0
            ? 1.0
            : (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2)
                .clamp(0.0, 1.0);
        final r = maxRadius * t;
        if (r > 0.2) canvas.drawCircle(p, r, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HalftonePainter old) => old.color != color;
}

/// [child] (opaque text or shapes) cut out of a [color] fill, showing what's
/// behind through it.
class Knockout extends StatelessWidget {
  const Knockout(
      {super.key,
      this.color = Colors.black,
      this.gradient,
      required this.child});

  final Color color;

  /// Fill with this instead of [color].
  final Gradient? gradient;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcOut,
        shaderCallback: (rect) =>
            (gradient ?? LinearGradient(colors: [color, color]))
                .createShader(rect),
        // A wash too faint to see, so the fill covers the whole box and not
        // only where the child painted.
        child: ColoredBox(color: const Color(0x01000000), child: child),
      );
}

/// Text set round a circle, starting at [startAngle] (radians, 0 = top),
/// reading clockwise; or anticlockwise along the bottom with [bottom].
class CircleTextPainter extends CustomPainter {
  CircleTextPainter(this.text, this.style,
      {this.radius, this.startAngle = 0, this.bottom = false, this.spread});

  final String text;
  final TextStyle style;
  final double? radius;
  final double startAngle;
  final bool bottom;

  /// Spread the letters evenly over this many radians.
  final double? spread;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = radius ?? size.shortestSide / 2;
    final glyphs = [
      for (final ch in text.characters)
        TextPainter(
            text: TextSpan(text: ch, style: style),
            textDirection: TextDirection.ltr)
          ..layout(),
    ];
    final total = glyphs.fold(0.0, (a, g) => a + g.width);
    final gap = spread == null || glyphs.length < 2
        ? 0.0
        : (spread! * r - total) / (glyphs.length - 1);
    final arc = total + gap * (glyphs.length - 1);
    // Centred on startAngle.
    var a = startAngle - (bottom ? -1 : 1) * arc / r / 2;
    for (final g in glyphs) {
      final half = g.width / 2 / r;
      a += bottom ? -half : half;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a + (bottom ? math.pi : 0));
      canvas.translate(0, bottom ? r - g.height * 0.2 : -r - g.height * 0.8);
      g.paint(canvas, Offset(-g.width / 2, 0));
      canvas.restore();
      a += (bottom ? -1 : 1) * (half + gap / r);
    }
  }

  @override
  bool shouldRepaint(covariant CircleTextPainter old) =>
      old.text != text || old.style != style;
}

/// A colour matrix mapping dark to [dark] and light to [light].
ColorFilter duotone(Color dark, Color light) {
  List<double> row(double d, double l) {
    final k = (l - d) / 255 * 255;
    return [k * 0.2126 / 255, k * 0.7152 / 255, k * 0.0722 / 255, 0, d];
  }

  return ColorFilter.matrix([
    ...row(dark.r * 255, light.r * 255),
    ...row(dark.g * 255, light.g * 255),
    ...row(dark.b * 255, light.b * 255),
    0,
    0,
    0,
    1,
    0,
  ]);
}

/// Black and white, with a little extra [contrast].
ColorFilter greyscale({double contrast = 1.15}) {
  final k = contrast;
  final o = 128 * (1 - k);
  return ColorFilter.matrix([
    0.2126 * k, 0.7152 * k, 0.0722 * k, 0, o, //
    0.2126 * k, 0.7152 * k, 0.0722 * k, 0, o,
    0.2126 * k, 0.7152 * k, 0.0722 * k, 0, o,
    0, 0, 0, 1, 0,
  ]);
}

/// A vertical scrim: black at [alphas] at evenly spread (or [stops]) points
/// top to bottom.
Widget scrim(List<double> alphas,
        {List<double>? stops, Color color = Colors.black}) =>
    IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [for (final a in alphas) color.withValues(alpha: a)],
            stops: stops,
          ),
        ),
      ),
    );

/// The card's photo or map in a box of its own (a frame, a window), with
/// [plain] when there's neither.
class CardMedia extends StatelessWidget {
  const CardMedia({
    super.key,
    required this.item,
    required this.design,
    required this.plain,
    this.mapPadding = const EdgeInsets.all(28),
    this.filter,
  });

  final FeedItem item;
  final ShareCardDesign design;
  final Widget plain;
  final EdgeInsets mapPadding;
  final ColorFilter? filter;

  @override
  Widget build(BuildContext context) {
    Widget media = ShareCardBackground(
      item: item,
      design: design,
      plain: plain,
      mapPadding: mapPadding,
    );
    if (filter != null) {
      media = ColorFiltered(colorFilter: filter!, child: media);
    }
    return ClipRect(child: media);
  }
}

/// Whether the card has a photo or map behind it, rather than its own plain
/// background.
bool hasBackdrop(FeedItem item, ShareCardDesign design) =>
    showsPhoto(item, design) || showsMap(item, design);

/// The route on its own, drawn to fill the space it's given (nothing without
/// a track).
class RouteArt extends StatelessWidget {
  const RouteArt({
    super.key,
    required this.item,
    this.color = Colors.white,
    this.width = 3,
    this.padding = const EdgeInsets.all(12),
    this.casing,
    this.glow,
    this.shadow = false,
    this.startDot,
    this.endDot,
    this.heat,
    this.dash,
  });

  final FeedItem item;
  final Color color;
  final double width;
  final EdgeInsets padding;
  final Color? casing;
  final Color? glow;
  final bool shadow;
  final Color? startDot;
  final Color? endDot;
  final List<Color>? heat;
  final double? dash;

  @override
  Widget build(BuildContext context) => !item.hasTrack
      ? const SizedBox.shrink()
      : CustomPaint(
          painter: RoutePainter(
            item.points,
            color: color,
            width: width,
            padding: padding,
            casing: casing,
            glow: glow,
            shadow: shadow,
            startDot: startDot,
            endDot: endDot,
            heat: heat,
            dash: dash,
          ),
        );
}

/// A label over a value, the way most cards list their stats.
class StatBlock extends StatelessWidget {
  const StatBlock({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    required this.valueStyle,
    required this.labelStyle,
    this.unitStyle,
    this.labelFirst = false,
    this.gap = 3,
  });

  final String label;
  final String value;
  final String? unit;
  final TextStyle valueStyle;
  final TextStyle labelStyle;
  final TextStyle? unitStyle;
  final bool labelFirst;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final v = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: value),
          if (unit != null)
            TextSpan(text: ' $unit', style: unitStyle ?? valueStyle),
        ]),
        maxLines: 1,
        style: valueStyle,
      ),
    );
    final l = Text(label, maxLines: 1, style: labelStyle);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: labelFirst
          ? [l, SizedBox(height: gap), v]
          : [v, SizedBox(height: gap), l],
    );
  }
}

/// Bars that look like a barcode, the same every time for [seed].
class BarcodePainter extends CustomPainter {
  BarcodePainter(this.seed, this.color);

  final String seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final rnd = math.Random(h);
    final paint = Paint()..color = color;
    var x = 0.0;
    while (x < size.width) {
      final w = 0.8 + rnd.nextInt(3) * 0.9;
      canvas.drawRect(
          Rect.fromLTWH(x, 0, math.min(w, size.width - x), size.height), paint);
      x += w + 1 + rnd.nextInt(2) * 1.1;
    }
  }

  @override
  bool shouldRepaint(covariant BarcodePainter old) => old.seed != seed;
}

/// A paint for outlined text.
Paint outline(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..color = color;

/// Four-pointed sparkles, scattered the same way every time.
class SparklePainter extends CustomPainter {
  SparklePainter(
      {required this.color, this.count = 14, this.seed = 3, this.maxSize = 9});

  final Color color;
  final int count;
  final int seed;
  final double maxSize;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      final c =
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = maxSize * (0.3 + rnd.nextDouble() * 0.7);
      canvas.drawPath(sparkle(c, r), paint);
    }
  }

  @override
  bool shouldRepaint(covariant SparklePainter old) => old.color != color;
}

/// A four-pointed star of radius [r] at [c].
Path sparkle(Offset c, double r) {
  final k = r * 0.22;
  return Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
    ..close();
}

/// The ride's destination as one short word or two for a big headline:
/// "Lo Manthang, Upper Mustang" → "Lo Manthang".
String shortPlace(String place) => place.split(',').first.trim();

/// [points] with the fewest corners that keep within [epsilon] of the
/// original line (Ramer–Douglas–Peucker).
List<Offset> simplifyLine(List<Offset> points, double epsilon) {
  if (points.length < 3) return points;
  double dist(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.distanceSquared;
    if (len2 == 0) return (p - a).distance;
    final t =
        (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance;
  }

  var index = 0;
  var maxD = 0.0;
  for (var i = 1; i < points.length - 1; i++) {
    final d = dist(points[i], points.first, points.last);
    if (d > maxD) {
      maxD = d;
      index = i;
    }
  }
  if (maxD <= epsilon) return [points.first, points.last];
  final left = simplifyLine(points.sublist(0, index + 1), epsilon);
  final right = simplifyLine(points.sublist(index), epsilon);
  return [...left.sublist(0, left.length - 1), ...right];
}

/// [points] scaled and centred to fit inside [box].
List<Offset> fitPoints(List<Offset> points, Rect box) {
  var minX = points.first.dx, maxX = minX, minY = points.first.dy, maxY = minY;
  for (final p in points) {
    minX = math.min(minX, p.dx);
    maxX = math.max(maxX, p.dx);
    minY = math.min(minY, p.dy);
    maxY = math.max(maxY, p.dy);
  }
  final w = math.max(maxX - minX, 1e-6), h = math.max(maxY - minY, 1e-6);
  final scale = math.min(box.width / w, box.height / h);
  final ox = box.left + (box.width - w * scale) / 2;
  final oy = box.top + (box.height - h * scale) / 2;
  return [
    for (final p in points)
      Offset(ox + (p.dx - minX) * scale, oy + (p.dy - minY) * scale)
  ];
}

/// A round step for marking [total] in at most [maxMarks] pieces.
double niceStep(double total, int maxMarks) {
  for (final s in [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000]) {
    if (total / s <= maxMarks) return s.toDouble();
  }
  return (total / maxMarks).ceilToDouble();
}

/// What fills a picture's space when a ride has no photo, map or track: its
/// distance, as big as fits.
class DistanceFill extends StatelessWidget {
  const DistanceFill(this.item,
      {super.key, required this.style, this.unitStyle});

  final FeedItem item;
  final TextStyle style;
  final TextStyle? unitStyle;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
            TextSpan(children: [
              TextSpan(text: n.distance),
              TextSpan(
                  text: ' ${n.distanceUnit}',
                  style: unitStyle ??
                      style.copyWith(fontSize: style.fontSize! * 0.35)),
            ]),
            style: style),
      ),
    );
  }
}

/// A dark wash over a light route map, so white text on it stays readable;
/// nothing on any other background.
Widget lightMapWash(FeedItem item, ShareCardDesign design,
        {double alpha = 0.32}) =>
    showsLightMap(item, design)
        ? IgnorePointer(
            child: ColoredBox(color: Colors.black.withValues(alpha: alpha)))
        : const SizedBox.shrink();

/// What every card style draws on: the bike photo, the rider's photo, the
/// route map, or [plain] (also the fallback when a photo can't be shown).
class ShareCardBackground extends StatelessWidget {
  const ShareCardBackground({
    super.key,
    required this.item,
    required this.design,
    required this.plain,
    required this.mapPadding,
  });

  final FeedItem item;
  final ShareCardDesign design;
  final Widget plain;

  /// Where on the card the route goes on the map background: clear of the
  /// style's text.
  final EdgeInsets mapPadding;

  @override
  Widget build(BuildContext context) {
    switch (design.background) {
      case ShareBackground.bike:
        final url = item.bikePhotoUrl;
        return url == null ? plain : NetworkPhoto(url, fallback: plain);
      case ShareBackground.photo:
        final photo = design.photo;
        return photo == null
            ? plain
            : Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true);
      case ShareBackground.map:
        if (!item.hasTrack) return plain;
        return IgnorePointer(
          child: TrackedRouteMap.track(
            item.points,
            height: shareCardSize.height,
            interactive: false,
            fitPadding: mapPadding,
            // Each style places the credit itself ([OsmCredit]), clear of
            // its text.
            attribution: false,
            dark: design.map == MapStyle.dark,
          ),
        );
      case ShareBackground.plain:
        return plain;
    }
  }
}

/// Whether [design] shows the route map behind the card.
bool showsMap(FeedItem item, ShareCardDesign design) =>
    design.background == ShareBackground.map && item.hasTrack;

/// Whether [design] shows the route map in its usual light colours.
bool showsLightMap(FeedItem item, ShareCardDesign design) =>
    showsMap(item, design) && design.map == MapStyle.light;

/// The photo behind the card in [design]: the bike's or the rider's own;
/// null when it shows none.
ImageProvider? cardPhoto(FeedItem item, ShareCardDesign design) =>
    switch (design.background) {
      ShareBackground.bike when item.bikePhotoUrl != null =>
        NetworkImage(item.bikePhotoUrl!),
      ShareBackground.photo when design.photo != null =>
        MemoryImage(design.photo!),
      _ => null,
    };

/// Whether [design] shows a photo behind the card.
bool showsPhoto(FeedItem item, ShareCardDesign design) =>
    cardPhoto(item, design) != null;

/// The map colours of the card being drawn, for [OsmCredit].
class CardMapScope extends InheritedWidget {
  const CardMapScope({super.key, required this.map, required super.child});

  final MapStyle map;

  static MapStyle? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardMapScope>()?.map;

  @override
  bool updateShouldNotify(CardMapScope old) => old.map != map;
}

/// The OpenStreetMap credit the map tiles' licence requires.
class OsmCredit extends StatelessWidget {
  const OsmCredit(
      {super.key, this.color = const Color(0xB3FFFFFF), this.onMap = true});

  /// The text's colour; dark text on a dark map turns light.
  final Color color;

  /// Set over the map itself (not over paper or a panel beside it).
  final bool onMap;

  @override
  Widget build(BuildContext context) {
    final color = onMap &&
            CardMapScope.of(context) == MapStyle.dark &&
            this.color.computeLuminance() < 0.4
        ? const Color(0xB3FFFFFF)
        : this.color;
    // A halo in the opposite tone keeps it legible on a light or dark map.
    final halo = color.computeLuminance() > 0.4
        ? Colors.black.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: 0.7);
    return Text(
      '© OpenStreetMap contributors',
      style: labelMono(size: 7, color: color).copyWith(
        letterSpacing: 0.2,
        shadows: [
          Shadow(color: halo, blurRadius: 2),
          Shadow(color: halo, blurRadius: 4),
        ],
      ),
    );
  }
}

/// Slow to fast, for anything coloured by speed.
const heatColors = [Color(0xFFFFD36E), Color(0xFFFF8A3D), Color(0xFFFF3B5C)];

/// Topographic contour lines: a quiet texture for plain backgrounds.
class TopoPainter extends CustomPainter {
  TopoPainter({required this.color, this.seed = 7});

  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final peaks = [
      Offset(size.width * 0.82, size.height * 0.18),
      Offset(size.width * 0.12, size.height * 0.62),
      Offset(size.width * 0.7, size.height * 0.95),
    ];
    for (final peak in peaks) {
      final phase = rnd.nextDouble() * math.pi * 2;
      final lobes = 2 + rnd.nextInt(3);
      for (var ring = 1; ring <= 16; ring++) {
        final r = ring * 17.0;
        final path = Path();
        for (var i = 0; i <= 90; i++) {
          final a = i / 90 * math.pi * 2;
          final wobble = 1 +
              0.18 * math.sin(a * lobes + phase + ring * 0.25) +
              0.07 * math.sin(a * 5 - phase);
          final p = peak + Offset(math.cos(a), math.sin(a)) * r * wobble;
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant TopoPainter old) =>
      old.color != color || old.seed != seed;
}

/// Ride details as the cards print them.
extension ShareText on FeedItem {
  DateTime? get startedLocal => ride.rodeAt?.toLocal();

  /// When the ride ended: as recorded, else its start plus its moving time.
  DateTime? get endedLocal =>
      ride.endedAt?.toLocal() ??
      ride.startedAt?.toLocal().add(Duration(seconds: ride.movingTimeSecs));

  /// "9 Oct 2026".
  String? get dateText {
    final t = startedLocal;
    return t == null ? null : '${t.day} ${monthShort(t.month)} ${t.year}';
  }

  /// "Sat 9 Oct".
  String? get dayText {
    final t = startedLocal;
    return t == null
        ? null
        : '${dayShort(t.weekday)} ${t.day} ${monthShort(t.month)}';
  }

  /// The rider's own title for the ride, or else when it was: "Saturday
  /// morning ride". The app's default title ("Ride · 42.4 km") only repeats
  /// the distance, so it's never the headline.
  String get headline {
    final title = ride.title.trim();
    if (title.isNotEmpty && title != 'Ride' && !title.startsWith('Ride · ')) {
      return title;
    }
    final t = startedLocal;
    if (t == null) return 'Ride';
    final part = switch (t.hour) {
      >= 5 && < 12 => 'morning',
      >= 12 && < 17 => 'afternoon',
      >= 17 && < 21 => 'evening',
      _ => 'night',
    };
    return '${dayNames[t.weekday - 1]} $part ride';
  }

  /// "Bhaktapur → Nagarkot", when both ends are known.
  String? get placesText => ride.startPlace != null && ride.endPlace != null
      ? '${ride.startPlace} → ${ride.endPlace}'
      : null;

  /// "@dhruv"; empty if the rider has no username yet. Cards never show
  /// the rider's real name.
  String get riderText {
    final username = rider.username?.trim();
    return username == null || username.isEmpty ? '' : '@$username';
  }

  /// Where the ride reached, short ("Lo Manthang"); else its [headline].
  String get destination =>
      ride.endPlace != null ? shortPlace(ride.endPlace!) : headline;

  String? get bikeText =>
      bikeName == null || bikeName!.trim().isEmpty ? null : bikeName!.trim();

  /// A motorcycle or a car, by what the ride was on.
  IconData get vehicleIcon => bikeKind.icon;
}
