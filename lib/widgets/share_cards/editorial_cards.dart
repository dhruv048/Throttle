import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _ink = Color(0xFF1A1A1A);
const _orange = AppColors.primary;
const _shadow = [Shadow(color: Color(0x80000000), blurRadius: 12)];

/// A magazine cover: masthead across the top, cover lines down the side,
/// the ride's name as the cover story.
class MagazineCard extends StatelessWidget {
  const MagazineCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    final t = item.startedLocal;
    final issue = t == null
        ? 'THE RIDING ISSUE'
        : '${monthName(t).toUpperCase()} ${t.year}  ·  THE RIDING ISSUE';
    Widget line(String big, String small, {Color color = Colors.white}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(big,
                  style: gf('Bodoni Moda', 30,
                      weight: FontWeight.w700, color: color, shadows: _shadow)),
              const SizedBox(height: 2),
              SizedBox(
                width: 130,
                child: Text(small.toUpperCase(),
                    maxLines: 2,
                    style: gf('Inter', 8,
                        weight: FontWeight.w700,
                        spacing: 1,
                        height: 1.3,
                        shadows: _shadow)),
              ),
            ],
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _plain(),
          mapPadding: const EdgeInsets.fromLTRB(150, 120, 24, 130),
        ),
        lightMapWash(item, design, alpha: 0.4),
        scrim([0.55, 0.1, 0, 0.1, 0.8], stops: const [0, 0.25, 0.45, 0.65, 1]),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  child: const ThrottleMark(size: 52),
                ),
              ),
              Text(issue,
                  style:
                      gf('Inter', 7.5, weight: FontWeight.w700, spacing: 2.4)),
            ],
          ),
        ),
        Positioned(
          left: 18,
          top: 128,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                color: _orange,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text('EXCLUSIVE',
                    style: gf('Inter', 7.5,
                        weight: FontWeight.w800, spacing: 1.6)),
              ),
              const SizedBox(height: 8),
              line(
                  '${n.distance} ${n.distanceUnit}',
                  r.endPlace != null
                      ? 'All the way to ${shortPlace(r.endPlace!)}'
                      : 'In one ride'),
              line('${n.top} ${n.speedUnit}', 'The top speed, revealed',
                  color: const Color(0xFFFFB27A)),
              if (n.hasClimb) line('${n.climb} m', 'Of climbing. Worth it?'),
            ],
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: map ? 26 : 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.headline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: gf('Bodoni Moda', 30,
                            style: FontStyle.italic,
                            weight: FontWeight.w600,
                            height: 1.0,
                            shadows: _shadow)),
                    const SizedBox(height: 6),
                    Text(
                        [
                          if (item.riderText.isNotEmpty) item.riderText,
                          if (item.bikeText != null) 'on the ${item.bikeText}',
                        ].join(' ').toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gf('Inter', 8.5,
                            weight: FontWeight.w700, spacing: 1.4)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                child: Column(
                  children: [
                    CustomPaint(
                        size: const Size(46, 24),
                        painter: BarcodePainter(r.id, _ink)),
                    Text(n.distance.replaceAll('.', ''),
                        style: gf('Inter', 5.5, color: _ink, spacing: 1)),
                  ],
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
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFE85D1F),
                  Color(0xFFB8321C),
                  Color(0xFF5A1414)
                ],
              ),
            ),
          ),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.fromLTRB(150, 130, 24, 150),
              child: RouteArt(item: item, width: 4, shadow: true),
            ),
          CustomPaint(painter: GrainPainter(opacity: 0.08)),
        ],
      );
}

/// One huge serif numeral, the distance, and a line of everything else.
class SerifCard extends StatelessWidget {
  const SerifCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    final backdrop = hasBackdrop(item, design);
    final word = n.distanceWord;
    final route = r.startPlace != null && r.endPlace != null
        ? 'from ${r.startPlace} to ${r.endPlace}'
        : r.endPlace != null
            ? 'to ${r.endPlace}'
            : item.dayText != null
                ? 'on ${item.dayText}'
                : '';
    const cream = Color(0xFFF6EBDC);
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: _plain(),
          mapPadding: const EdgeInsets.fromLTRB(40, 40, 40, 300),
        ),
        if (backdrop) ColoredBox(color: Colors.black.withValues(alpha: 0.5)),
        Positioned(
          top: 24,
          left: 0,
          right: 0,
          child: Center(
            child: ThrottleMark(size: 9, color: cream.withValues(alpha: 0.85)),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 70,
          bottom: 30,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(n.distance,
                    style: gf('Instrument Serif', 150,
                        color: cream, height: 0.9, spacing: -4)),
              ),
              Text(word,
                  style: gf('Instrument Serif', 30,
                      style: FontStyle.italic, color: cream)),
              if (route.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(route,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: gf('Instrument Serif', 17,
                        color: cream.withValues(alpha: 0.8), height: 1.15)),
              ],
              const SizedBox(height: 22),
              Container(
                  width: 40, height: 1, color: cream.withValues(alpha: 0.5)),
              const SizedBox(height: 14),
              Text(
                [
                  '${n.top} ${n.speedUnit} top',
                  n.time,
                  if (n.hasClimb) '${n.climb} m climbed',
                ].join('   ·   ').toUpperCase(),
                style: gf('Inter', 8.5,
                    weight: FontWeight.w600,
                    spacing: 1.8,
                    color: cream.withValues(alpha: 0.85)),
              ),
              if (item.bikeText != null || item.riderText.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  [
                    if (item.riderText.isNotEmpty) item.riderText,
                    if (item.bikeText != null) item.bikeText!,
                  ].join('   ·   '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Instrument Serif', 13,
                      style: FontStyle.italic,
                      color: cream.withValues(alpha: 0.7)),
                ),
              ],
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
                center: Alignment(0, -0.2),
                radius: 1.2,
                colors: [Color(0xFF5C1F1A), Color(0xFF2A0D0C)],
              ),
            ),
          ),
          CustomPaint(painter: GrainPainter(opacity: 0.08)),
        ],
      );
}
