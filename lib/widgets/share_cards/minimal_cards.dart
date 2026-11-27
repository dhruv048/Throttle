import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _shadow = [Shadow(color: Color(0x8C000000), blurRadius: 10)];
const _ink = Color(0xFF1C1D21);

/// Strava's stats sticker, our way: the route and three numbers stacked in
/// the middle of the photo, nothing else.
class StickerCard extends StatelessWidget {
  const StickerCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final photo = showsPhoto(item, design);
    final stats = [
      ('Distance', '${n.distance} ${n.distanceUnit}'),
      ('Top speed', '${n.top} ${n.speedUnit}'),
      ('Time', n.time),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _plain(),
          mapPadding: const EdgeInsets.fromLTRB(40, 40, 40, 230),
        ),
        lightMapWash(item, design, alpha: 0.25),
        if (photo) ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
        if (map || photo)
          scrim([0.0, 0.0, 0.45, 0.7], stops: const [0, 0.42, 0.75, 1]),
        Positioned(
          left: 0,
          right: 0,
          bottom: map ? 30 : 24,
          child: Column(
            children: [
              if (!map && item.hasTrack) ...[
                SizedBox(
                  width: 150,
                  height: 92,
                  child: RouteArt(
                      item: item,
                      width: 3,
                      shadow: true,
                      padding: const EdgeInsets.all(6)),
                ),
                const SizedBox(height: 14),
              ],
              for (final (label, value) in stats) ...[
                Text(label,
                    style: gf('Inter', 11,
                        weight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.88),
                        shadows: _shadow)),
                const SizedBox(height: 3),
                Text(value,
                    style: gf('Inter', 30,
                        weight: FontWeight.w700,
                        spacing: -0.6,
                        shadows: _shadow)),
                const SizedBox(height: 11),
              ],
              const SizedBox(height: 2),
              const ThrottleMark(size: 12),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.3),
                radius: 1.1,
                colors: [Color(0xFF3A3D45), Color(0xFF121317)],
              ),
            ),
          ),
          CustomPaint(painter: GrainPainter(opacity: 0.06)),
        ],
      );
}

/// A frosted-glass panel of stats floating over the photo.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final photo = showsPhoto(item, design);
    final map = showsMap(item, design);
    final sub = [
      if (item.placesText != null)
        '${item.ride.startPlace} – ${item.ride.endPlace}'
      else if (item.dayText != null)
        item.dayText!,
      if (item.bikeText != null) item.bikeText!,
    ].join('  ·  ');

    final tint = map
        ? 0.62
        : photo
            ? 0.26
            : 0.18;
    Widget glass(
            {required Widget child, double radius = 22, EdgeInsets? pad}) =>
        ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: pad,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: tint),
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              ),
              child: child,
            ),
          ),
        );

    Widget stat(String value, String? unit, String label, {Color? color}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: StatBlock(
              label: label.toUpperCase(),
              value: value,
              unit: unit,
              valueStyle: gf('Inter', 18,
                  weight: FontWeight.w700, color: color ?? Colors.white),
              unitStyle: gf('Inter', 10,
                  weight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.7)),
              labelStyle: gf('Inter', 7.5,
                  weight: FontWeight.w600,
                  spacing: 1.2,
                  color: Colors.white.withValues(alpha: 0.6)),
              gap: 4,
            ),
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _mesh(),
          mapPadding: const EdgeInsets.fromLTRB(30, 70, 30, 190),
        ),
        if (photo) scrim([0.35, 0, 0, 0.15], stops: const [0, 0.22, 0.6, 1]),
        Positioned(
          top: 16,
          left: 16,
          child: glass(
            radius: 30,
            pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: const ThrottleMark(size: 11),
          ),
        ),
        if (item.dateText != null)
          Positioned(
            top: 16,
            right: 16,
            child: glass(
              radius: 30,
              pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(item.dateText!,
                  style: gf('Inter', 10.5,
                      weight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          bottom: map ? 22 : 12,
          child: glass(
            pad: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: gf('Inter', 18,
                                  weight: FontWeight.w700, spacing: -0.3)),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: gf('Inter', 10.5,
                                    color:
                                        Colors.white.withValues(alpha: 0.75))),
                          ],
                        ],
                      ),
                    ),
                    if (item.hasTrack && !map) ...[
                      const SizedBox(width: 12),
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: RouteArt(
                            item: item,
                            width: 1.8,
                            padding: const EdgeInsets.all(8),
                            endDot: AppColors.primary),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                    height: 1, color: Colors.white.withValues(alpha: 0.16)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    stat(n.distance, n.distanceUnit, 'Distance'),
                    stat(n.time, null, 'Time'),
                    stat(n.avg, n.speedUnit, 'Avg'),
                    stat(n.top, n.speedUnit, 'Top',
                        color: const Color(0xFFFFA25C)),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (map)
          const Positioned(
              right: 12, bottom: 4, child: OsmCredit(color: Color(0x99000000))),
      ],
    );
  }

  /// A soft mesh of warm colours for the glass to blur.
  Widget _mesh() {
    Widget blob(Alignment at, Color color, double radius) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: at,
              radius: radius,
              colors: [color, color.withValues(alpha: 0)],
            ),
          ),
        );
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF1A1235)),
        blob(const Alignment(-0.9, -0.8), const Color(0xFFFF7A2F), 1.1),
        blob(const Alignment(1, -0.1), const Color(0xFFE6337A), 0.9),
        blob(const Alignment(-0.4, 0.9), const Color(0xFF5B3BE8), 1.0),
        if (item.hasTrack)
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 80, 40, 200),
            child: RouteArt(
                item: item,
                width: 3.4,
                glow: Colors.white.withValues(alpha: 0.6)),
          ),
        CustomPaint(painter: GrainPainter(opacity: 0.07)),
      ],
    );
  }
}

/// Photo on top, a block of brand colour below with the stats, and the top
/// speed in a badge where they meet.
class SplitCard extends StatelessWidget {
  const SplitCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _split = 290.0;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final photo = showsPhoto(item, design);
    Widget stat(String value, String? unit, String label) => Expanded(
          child: StatBlock(
            label: label.toUpperCase(),
            value: value,
            unit: unit,
            valueStyle: displayStyle(size: 28, color: _ink),
            unitStyle:
                displayStyle(size: 13, color: _ink.withValues(alpha: 0.7)),
            labelStyle: gf('Inter', 8,
                weight: FontWeight.w600,
                spacing: 1.4,
                color: _ink.withValues(alpha: 0.65)),
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AppColors.primary),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _split,
          child: CardMedia(
            item: item,
            design: design,
            plain: _plain(),
            mapPadding: const EdgeInsets.fromLTRB(30, 56, 120, 40),
          ),
        ),
        if (photo)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 90,
            child: scrim([0.5, 0]),
          ),
        Positioned(
          top: 16,
          left: 18,
          child: ThrottleMark(
              size: 13,
              color: showsLightMap(item, design) ? _ink : Colors.white),
        ),
        Positioned(
          top: _split,
          left: 20,
          right: 20,
          bottom: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(right: 96),
                child: Text(item.headline.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(size: 24, color: Colors.white)
                        .copyWith(height: 1.08)),
              ),
              const SizedBox(height: 6),
              Text(
                  [
                    if (item.dateText != null) item.dateText!,
                    if (item.bikeText != null) item.bikeText!,
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Inter', 10.5,
                      weight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.85))),
              const Spacer(),
              Row(
                children: [
                  stat(n.distance, n.distanceUnit, 'Distance'),
                  stat(n.time, null, 'Time'),
                  stat(n.avg, n.speedUnit, 'Avg speed'),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          top: _split - 50,
          right: 20,
          child: Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: _ink,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primary, width: 4),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('TOP SPEED',
                    style: gf('Inter', 7,
                        weight: FontWeight.w700,
                        spacing: 1.4,
                        color: const Color(0xFFFFA25C))),
                const SizedBox(height: 3),
                Text(n.top,
                    style: displayStyle(
                        size: 36,
                        color: Colors.white,
                        weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(n.speedUnit,
                    style: gf('Inter', 9,
                        weight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.7))),
              ],
            ),
          ),
        ),
        if (map)
          const Positioned(
              left: 8,
              top: _split - 14,
              child: OsmCredit(color: Color(0x99000000))),
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF1C1D21)),
          CustomPaint(
              painter: TopoPainter(
                  color: Colors.white.withValues(alpha: 0.06), seed: 4)),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.fromLTRB(36, 56, 130, 30),
              child: RouteArt(
                  item: item,
                  width: 3,
                  color: Colors.white,
                  endDot: AppColors.primary,
                  startDot: Colors.white),
            ),
        ],
      );
}

/// A sports broadcast: a scorebug top left, the rider's name in a lower
/// third, and a top-speed graphic.
class BroadcastCard extends StatelessWidget {
  const BroadcastCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final facts = RideFacts.of(item);
    TextStyle bc(double size,
            {Color color = Colors.white, FontWeight w = FontWeight.w700}) =>
        gf('Barlow Condensed', size,
            weight: w, color: color, style: FontStyle.italic);
    Widget cell(Widget child, Color color) => Container(
          color: color,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: child,
        );
    final name = item.riderText.toUpperCase();
    final second = [
      if (item.bikeText != null) item.bikeText!,
      item.headline,
    ].join('  ·  ').toUpperCase();

    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _plain(),
          mapPadding: const EdgeInsets.fromLTRB(30, 70, 30, 170),
        ),
        scrim([0.35, 0, 0, 0.55], stops: const [0, 0.2, 0.6, 1]),
        Positioned(
          top: 16,
          left: 16,
          child: Row(
            children: [
              cell(
                  const ThrottleMark(
                      size: 11, color: Colors.white, accent: Colors.white),
                  AppColors.primary),
              cell(
                  Text('${n.distance} ${n.distanceUnit.toUpperCase()}',
                      style: bc(14, color: _ink)),
                  Colors.white),
              cell(Text(hms(item.ride.movingTimeSecs), style: bc(14)),
                  const Color(0xF0141518)),
              cell(Text('FINISH', style: bc(13, color: _ink)),
                  const Color(0xFFFFD400)),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 104,
          child: Container(
            width: 132,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: const BoxDecoration(
              color: Color(0xE6141518),
              border:
                  Border(left: BorderSide(color: AppColors.primary, width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TOP SPEED',
                    style: bc(10,
                        color: Colors.white.withValues(alpha: 0.7),
                        w: FontWeight.w600)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: n.top, style: bc(30, w: FontWeight.w800)),
                  TextSpan(
                      text: ' ${n.speedUnit.toUpperCase()}',
                      style: bc(12, color: const Color(0xFFFFA25C))),
                ])),
                if (facts.hasSpeeds) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 22,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: ProfilePainter(facts.speeds!,
                          xs: facts.cumKm.sublist(1),
                          line: const Color(0xFFFFA25C),
                          width: 1.2,
                          fill: const Color(0x33FFA25C),
                          floor: 0),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 40,
          bottom: map ? 30 : 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name.isNotEmpty)
                ClipPath(
                  clipper: _Slant(),
                  child: Container(
                    color: AppColors.primary,
                    padding: const EdgeInsets.fromLTRB(18, 6, 26, 4),
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bc(28, w: FontWeight.w800)),
                  ),
                ),
              ClipPath(
                clipper: _Slant(),
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(18, 4, 26, 4),
                  child: Text(second,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bc(13, color: _ink, w: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.4),
                radius: 1.2,
                colors: [Color(0xFF26323F), Color(0xFF0B0F14)],
              ),
            ),
          ),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.fromLTRB(36, 70, 36, 180),
              child: RouteArt(
                  item: item, width: 3, heat: heatColors, glow: heatColors[1]),
            ),
        ],
      );
}

/// A box with its right edge slanted, like a broadcast name bar.
class _Slant extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width - math.min(14, size.height * 0.5), size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
