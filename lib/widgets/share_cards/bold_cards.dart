import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme.dart';
import 'design.dart';
import '../throttle_mark.dart';
import 'kit.dart';

const _ink = Color(0xFF151515);
const _cream = Color(0xFFF1EBE1);
const _orange = AppColors.primary;

/// The distance, huge, cut out of a sheet of paper: the photo shows through
/// the numbers.
class KnockoutCard extends StatelessWidget {
  const KnockoutCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    TextStyle label() =>
        gf('Inter', 8, weight: FontWeight.w700, spacing: 1.6, color: _ink);
    Widget stat(String value, String label_) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, maxLines: 1, style: gf('Anton', 24, color: _ink)),
              const SizedBox(height: 3),
              Text(label_.toUpperCase(), style: label()),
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
          mapPadding: const EdgeInsets.fromLTRB(20, 90, 20, 140),
        ),
        lightMapWash(item, design, alpha: 0.35),
        Knockout(
          color: _cream,
          child: SizedBox.expand(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 56, 12, 128),
              child: FittedBox(
                fit: BoxFit.contain,
                child: Text(n.distance,
                    style: gf('Anton', 300, color: Colors.black, height: 1.05)),
              ),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 20,
          right: 20,
          child: Row(
            children: [
              const ThrottleMark(size: 14, color: _ink),
              const Spacer(),
              Text(
                  '${n.distanceUnit.toUpperCase()}'
                  '${item.dateText != null ? '  ·  ${item.dateText!.toUpperCase()}' : ''}',
                  style: label()),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: map ? 26 : 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.headline.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Anton', 26, color: _ink, spacing: 0.3)),
              const SizedBox(height: 10),
              Container(height: 2, color: _ink),
              const SizedBox(height: 10),
              Row(
                children: [
                  stat('${n.top} ${n.speedUnit}', 'Top speed'),
                  stat(n.time, 'Time'),
                  stat('${n.avg} ${n.speedUnit}', 'Average'),
                ],
              ),
            ],
          ),
        ),
        if (map)
          const Positioned(
              right: 8,
              bottom: 4,
              child: OsmCredit(color: Color(0x99000000), onMap: false)),
      ],
    );
  }

  Widget _plain() => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF9A3C), Color(0xFFE5422B), Color(0xFF8E1F5E)],
          ),
        ),
      );
}

/// The destination said over and over, outlined, with one line lit.
class EchoCard extends StatelessWidget {
  const EchoCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    final word = (r.endPlace != null
            ? shortPlace(r.endPlace!)
            : '${n.distance} ${n.distanceUnit}')
        .toUpperCase();
    const rows = 7, lit = 3;
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: const ColoredBox(color: Color(0xFF0E0E10)),
          mapPadding: const EdgeInsets.fromLTRB(40, 60, 40, 130),
        ),
        if (hasBackdrop(item, design))
          ColoredBox(color: Colors.black.withValues(alpha: 0.6)),
        Positioned(
          top: 40,
          left: 0,
          right: 0,
          child: Column(
            children: [
              for (var i = 0; i < rows; i++)
                SizedBox(
                  height: 42,
                  child: FittedBox(
                    fit: BoxFit.fitHeight,
                    child: Text(word,
                        maxLines: 1,
                        style: i == lit
                            ? gf('Anton', 48, color: _orange, height: 1)
                            : gf('Anton', 48,
                                height: 1,
                                foreground: outline(
                                    Colors.white.withValues(
                                        alpha: 0.85 - (i - lit).abs() * 0.18),
                                    1))),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 16,
          child: Row(
            children: [
              const ThrottleMark(size: 12),
              const Spacer(),
              if (item.dateText != null)
                Text(item.dateText!.toUpperCase(),
                    style: gf('Inter', 8,
                        weight: FontWeight.w600,
                        spacing: 1.6,
                        color: Colors.white.withValues(alpha: 0.7))),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: map ? 26 : 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        r.startPlace != null && r.endPlace != null
                            ? 'FROM ${r.startPlace!.toUpperCase()}'
                            : item.headline.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gf('Inter', 8.5,
                            weight: FontWeight.w700,
                            spacing: 1.6,
                            color: Colors.white.withValues(alpha: 0.7))),
                    const SizedBox(height: 4),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: n.distance, style: gf('Anton', 54)),
                      TextSpan(
                          text: ' ${n.distanceUnit.toUpperCase()}',
                          style: gf('Anton', 20, color: _orange)),
                    ])),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (v, l) in [
                    ('${n.top} ${n.speedUnit}', 'TOP'),
                    (n.time, 'TIME'),
                    if (n.hasClimb) ('${n.climb} m', 'CLIMB'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(
                            text: '$l  ',
                            style: gf('Inter', 7.5,
                                weight: FontWeight.w700,
                                spacing: 1.4,
                                color: Colors.white.withValues(alpha: 0.55))),
                        TextSpan(text: v, style: gf('Anton', 17)),
                      ])),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }
}

/// Brutalist: black boxes, a yellow block, mono labels, nothing pretty.
class BrutalistCard extends StatelessWidget {
  const BrutalistCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _yellow = Color(0xFFFFE600);
  static const _bg = Color(0xFFEFEFEC);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    const border = BorderSide(color: _ink, width: 2.5);
    TextStyle mono(double size,
            {FontWeight w = FontWeight.w400, Color c = _ink}) =>
        gf('Space Mono', size, weight: w, color: c, height: 1.1);
    TextStyle heavy(double size, {Color c = _ink}) =>
        gf('Archivo Black', size, color: c, height: 0.95, spacing: -0.5);
    Widget box(Widget child,
            {Color color = _bg, EdgeInsets pad = const EdgeInsets.all(8)}) =>
        Container(
          decoration: BoxDecoration(
              color: color, border: Border.all(color: _ink, width: 2.5)),
          padding: pad,
          child: child,
        );
    final t = item.startedLocal;
    final stamp = t == null
        ? 'RIDE_LOG'
        : 'RIDE_${t.year}${t.month.toString().padLeft(2, '0')}${t.day.toString().padLeft(2, '0')}';

    return Container(
      color: _bg,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          box(
            Row(
              children: [
                const ThrottleMark(size: 14, color: _ink),
                const Spacer(),
                Text('$stamp.TXT', style: mono(9, w: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration:
                  const BoxDecoration(border: Border.fromBorderSide(border)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CardMedia(
                    item: item,
                    design: design,
                    plain: _plain(),
                    mapPadding: const EdgeInsets.all(20),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      color: _ink,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      child: Text(
                          (r.endPlace != null
                                  ? '>> ${shortPlace(r.endPlace!)}'
                                  : '>> ${item.headline}')
                              .toUpperCase(),
                          style: mono(9, w: FontWeight.w700, c: _yellow)),
                    ),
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
          const SizedBox(height: 6),
          box(
            color: _yellow,
            pad: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${n.distance}${n.distanceUnit.toUpperCase()}',
                        style: heavy(62)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, left: 8),
                  child:
                      Text('DIST.\nTOTAL', style: mono(9, w: FontWeight.w700)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: box(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TOP_SPEED', style: mono(8.5)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('${n.top} ${n.speedUnit.toUpperCase()}',
                          style: heavy(22)),
                    ),
                  ],
                )),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: box(
                  color: _ink,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('MOVING_TIME', style: mono(8.5, c: _yellow)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(n.time.toUpperCase(),
                            style: heavy(22, c: _bg)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (item.riderText.isNotEmpty) 'RIDER=${item.riderText}',
              if (item.bikeText != null) 'BIKE=${item.bikeText}',
              'AVG=${n.avg}',
            ].join('  ').toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono(8.5, w: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.white),
          CustomPaint(
              painter: HalftonePainter(
                  color: _ink.withValues(alpha: 0.12),
                  spacing: 9,
                  maxRadius: 2.2)),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(22),
              child: RouteArt(item: item, color: _ink, width: 4.5),
            ),
          if (!item.hasTrack)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: Text(item.headline.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: gf('Archivo Black', 34, color: _ink, height: 1.05)),
              ),
            ),
        ],
      );
}

/// The photo in two inks, navy and orange, under big type.
class DuotoneCard extends StatelessWidget {
  const DuotoneCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _navy = Color(0xFF16194A);
  static const _hot = Color(0xFFFF7A2F);
  static const _pale = Color(0xFFFFE7D1);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, maxLines: 1, style: gf('Anton', 24, color: _pale)),
              const SizedBox(height: 2),
              Text(label.toUpperCase(),
                  style: gf('Inter', 7.5,
                      weight: FontWeight.w700, spacing: 1.4, color: _pale)),
            ],
          ),
        );
    return Stack(
      fit: StackFit.expand,
      children: [
        CardMedia(
          item: item,
          design: design,
          plain: _plain(),
          filter: duotone(_navy, _hot),
          mapPadding: const EdgeInsets.fromLTRB(30, 170, 30, 120),
        ),
        CustomPaint(painter: GrainPainter(opacity: 0.08)),
        Positioned(
          top: 18,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ThrottleMark(size: 12, color: _pale, accent: _pale),
                  const Spacer(),
                  if (item.dateText != null)
                    Text(item.dateText!.toUpperCase(),
                        style: gf('Inter', 8,
                            weight: FontWeight.w700,
                            spacing: 1.6,
                            color: _pale)),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(n.distance,
                    style: gf('Anton', 130, color: _pale, height: 1.05)),
              ),
              Text(
                  '${n.distanceWord.toUpperCase()}'
                  '${r.endPlace != null ? ' TO ${shortPlace(r.endPlace!).toUpperCase()}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Anton', 20, color: _pale, spacing: 0.6)),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: map ? 26 : 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      gf('Inter', 11, weight: FontWeight.w700, color: _pale)),
              const SizedBox(height: 8),
              Container(height: 1.5, color: _pale),
              const SizedBox(height: 8),
              Row(
                children: [
                  stat('${n.top} ${n.speedUnit}', 'Top speed'),
                  stat(n.time, 'Time'),
                  stat(n.hasClimb ? '${n.climb} m' : '${n.avg} ${n.speedUnit}',
                      n.hasClimb ? 'Climb' : 'Average'),
                ],
              ),
            ],
          ),
        ),
        if (map)
          const Positioned(right: 8, bottom: 4, child: OsmCredit(color: _pale)),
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
                  Color(0xFF222222),
                  Color(0xFF7A7A7A),
                  Color(0xFF333333)
                ],
              ),
            ),
          ),
          if (item.hasTrack)
            Padding(
              padding: const EdgeInsets.fromLTRB(30, 200, 30, 120),
              child: RouteArt(item: item, width: 4, color: Colors.white),
            ),
        ],
      );
}

/// A risograph print: two inks, slightly out of register, on grainy paper.
class RisoCard extends StatelessWidget {
  const RisoCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  static const _paper = Color(0xFFF5EFE3);
  static const _pink = Color(0xFFFF48B0);
  static const _blue = Color(0xFF0078BF);

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final r = item.ride;
    final map = showsMap(item, design);
    // Each ink printed slightly off the other.
    Widget twoInk(String text, double size,
            {String family = 'Archivo Black'}) =>
        Stack(
          children: [
            Transform.translate(
              offset: const Offset(2.5, 2),
              child: Text(text,
                  style: gf(family, size,
                      color: _blue.withValues(alpha: 0.85), height: 0.95)),
            ),
            Text(text,
                style: gf(family, size,
                    color: _pink.withValues(alpha: 0.9), height: 0.95)),
          ],
        );
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _paper),
        Positioned(
          left: 20,
          right: 20,
          top: 58,
          height: 210,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CardMedia(
                item: item,
                design: design,
                plain: _plain(),
                filter: duotone(_blue, _paper),
                mapPadding: const EdgeInsets.all(24),
              ),
              CustomPaint(
                painter: HalftonePainter(
                    color: _paper.withValues(alpha: 0.5),
                    spacing: 4,
                    maxRadius: 1.4,
                    from: Alignment.bottomCenter,
                    to: Alignment.topCenter),
              ),
              if (item.hasTrack)
                Transform.translate(
                  offset: const Offset(3, -2),
                  child: RouteArt(
                      item: item,
                      color: _pink.withValues(alpha: 0.9),
                      width: 3.2,
                      padding: const EdgeInsets.all(24)),
                ),
              if (map)
                const Positioned(
                    right: 4, bottom: 2, child: OsmCredit(color: _paper)),
            ],
          ),
        ),
        Positioned(
          top: 18,
          left: 20,
          right: 20,
          child: Row(
            children: [
              const ThrottleMark(size: 13, color: _blue, accent: _pink),
              const Spacer(),
              if (item.dateText != null)
                Text(item.dateText!.toUpperCase(),
                    style: gf('Space Mono', 9,
                        weight: FontWeight.w700, color: _blue)),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 280,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child:
                    twoInk('${n.distance} ${n.distanceUnit.toUpperCase()}', 64),
              ),
              const SizedBox(height: 4),
              Text(
                  (r.endPlace != null
                          ? 'to ${shortPlace(r.endPlace!)} · ${item.headline}'
                          : item.headline)
                      .toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gf('Space Mono', 10,
                      weight: FontWeight.w700, color: _blue)),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final (v, l) in [
                    (n.top, 'TOP ${n.speedUnit.toUpperCase()}'),
                    (n.avg, 'AVG ${n.speedUnit.toUpperCase()}'),
                    (n.time.toUpperCase(), 'TIME'),
                  ])
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: twoInk(v, 26)),
                          const SizedBox(height: 4),
                          Text(l,
                              style: gf('Space Mono', 8,
                                  weight: FontWeight.w700, color: _blue)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        IgnorePointer(
          child: CustomPaint(
              painter: GrainPainter(opacity: 0.1, density: 0.16, seed: 5)),
        ),
      ],
    );
  }

  Widget _plain() => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFFBBBBBB)),
          CustomPaint(
              painter: TopoPainter(
                  color: Colors.black.withValues(alpha: 0.35), seed: 6)),
        ],
      );
}

/// Every number on its own line, each line set to fill the width: the
/// shorter the number, the bigger it gets.
class StackedCard extends StatelessWidget {
  const StackedCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    final n = context.numbers(item);
    final map = showsMap(item, design);
    final lines = [
      ('${n.distance} ${n.distanceUnit}', Colors.white),
      ('${n.top} ${n.speedUnit} top', _orange),
      (n.time, Colors.white),
      if (n.hasClimb) ('${n.climb} m up', Colors.white),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        ShareCardBackground(
          item: item,
          design: design,
          plain: const ColoredBox(color: Color(0xFF111111)),
          mapPadding: const EdgeInsets.all(40),
        ),
        if (hasBackdrop(item, design))
          ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
        Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, map ? 26 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const ThrottleMark(size: 12),
                  const Spacer(),
                  if (item.dateText != null)
                    Text(item.dateText!.toUpperCase(),
                        style: gf('Inter', 8,
                            weight: FontWeight.w700,
                            spacing: 1.6,
                            color: Colors.white.withValues(alpha: 0.75))),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (text, color) in lines)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Text(text.toUpperCase(),
                              style:
                                  gf('Anton', 100, color: color, height: 1.08)),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                [
                  item.headline,
                  if (item.placesText != null)
                    '${item.ride.startPlace} – ${item.ride.endPlace}',
                  if (item.bikeText != null) item.bikeText!,
                ].join('  ·  ').toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gf('Inter', 8,
                    weight: FontWeight.w700,
                    spacing: 1.4,
                    color: Colors.white.withValues(alpha: 0.75)),
              ),
            ],
          ),
        ),
        if (map) const Positioned(right: 8, bottom: 4, child: OsmCredit()),
      ],
    );
  }
}
