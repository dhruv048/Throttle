import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../units.dart';
import '../../widgets/throttle_mark.dart';

/// First launch, before signing in: three pages on what Throttle is for.
/// [onDone] once the rider gets started, or skips.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _count = 3;
  bool get _last => _page == _count - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_last) return widget.onDone();
    _pages.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        const ThrottleMark(size: 18, color: ThrottleMark.ink),
                        const Spacer(),
                        AnimatedOpacity(
                          opacity: _last ? 0 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: TextButton(
                            onPressed: _last ? null : widget.onDone,
                            child: Text(
                              'Skip',
                              style: monoStyle(
                                size: 14,
                                tracking: 0.3,
                                weight: FontWeight.w600,
                                color: AppColors.foreground,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: [
                      _IntroPage(
                        active: _page == 0,
                        title: 'Flex your\nnumbers.',
                        body: 'Top speed, distance and average, counted up '
                            'Even with the screen off.',
                        image: 'assets/intro/numbers.webp',
                        overlay: (play) => _RideNumbers(play),
                      ),
                      _IntroPage(
                        active: _page == 1,
                        title: 'Discover rides\nand riders.',
                        body: 'Find new roads\n'
                            'And people who ride them.',
                        image: 'assets/intro/discover.webp',
                      ),
                      _IntroPage(
                        active: _page == 2,
                        title: 'Remember\nevery ride.',
                        body: 'Every ride becomes a page in your journal\n'
                            'along the road and photos of the day.',
                        image: 'assets/intro/journal.webp',
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    children: [
                      _Dots(count: _count, index: _page),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          onPressed: _next,
                          style: FilledButton.styleFrom(
                            backgroundColor: _last
                                ? AppColors.primary
                                : AppColors.foreground,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            _last ? 'GET STARTED' : 'NEXT',
                            style: displayStyle(
                                size: 20, color: AppColors.primaryForeground),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One intro page: its picture across the top, fading into the white, then
/// what it's about. The picture settles in when the page is first shown.
class _IntroPage extends StatefulWidget {
  const _IntroPage({
    required this.active,
    required this.title,
    required this.body,
    required this.image,
    this.overlay,
  });

  final bool active;
  final String title;
  final String body;

  /// The picture, an asset path.
  final String image;

  /// Drawn over the picture, laid out in its pixels ([size]); it plays
  /// as the page is first shown.
  final Widget Function(Animation<double> play)? overlay;

  /// The pictures' size, in their own pixels.
  static const size = Size(691, 713);

  /// The pictures' height over their width.
  static const aspect = 713 / 691; // size.height / size.width

  @override
  State<_IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<_IntroPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _play = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));

  /// The picture easing in, over the start of [_play].
  late final _settle = CurvedAnimation(
      parent: _play, curve: const Interval(0, 0.4, curve: Curves.easeOutCubic));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decoded ahead, so swiping to it doesn't show it popping in.
    precacheImage(AssetImage(widget.image), context);
    if (widget.active) _start();
  }

  @override
  void didUpdateWidget(covariant _IntroPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _start();
  }

  void _start() {
    if (!_play.isDismissed) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _play.value = 1;
    } else {
      _play.forward();
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The picture fills the room above the words, sitting right on
        // them. With room to spare it grows a little (trimming its sides);
        // on a short screen its top is trimmed, never its bottom.
        Expanded(
          child: LayoutBuilder(builder: (context, room) {
            final width = room.maxWidth;
            final height =
                math.min(room.maxHeight, width * _IntroPage.aspect * _maxZoom);
            return Align(
              alignment: Alignment.bottomCenter,
              child: FadeTransition(
                opacity: _settle,
                child: ScaleTransition(
                  scale: Tween(begin: 1.04, end: 1.0).animate(_settle),
                  alignment: Alignment.bottomCenter,
                  // Soft at the top, melting into the white below.
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0, 0.07, 0.94, 1],
                    ).createShader(rect),
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              widget.image,
                              fit: BoxFit.cover,
                              alignment: Alignment.bottomCenter,
                              gaplessPlayback: true,
                              errorBuilder: (_, __, ___) => const SizedBox(),
                            ),
                          ),
                          if (widget.overlay case final overlay?)
                            // In the picture's own pixels, fitted exactly as
                            // the picture is, so it lines up and stays sharp.
                            Positioned.fill(
                              child: FittedBox(
                                fit: BoxFit.cover,
                                alignment: Alignment.bottomCenter,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox.fromSize(
                                  size: _IntroPage.size,
                                  child: overlay(_play),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: displayStyle(size: 40).copyWith(height: 1.05)),
              const SizedBox(height: 12),
              Text(
                widget.body,
                style: const TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: AppColors.mutedForeground),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// How much bigger than full width the picture may grow to fill a tall
  /// screen (its sides trimmed to match).
  static const _maxZoom = 1.08;
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${index + 1} of $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == index ? AppColors.primary : AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}

/// The ride's numbers on the first page's card, as sharp text over the
/// blank card in the picture: distance and top speed count up from zero
/// as a finished ride's do; the rest stay put.
class _RideNumbers extends StatelessWidget {
  const _RideNumbers(this.play);

  final Animation<double> play;

  static const _ink = Color(0xFF121833);
  static const _label = Color(0xFF424961);
  static const _line = Color(0xFFE3E6EF);

  /// The card in the picture, in its pixels.
  static const _left = 60.0, _right = 657.0;

  @override
  Widget build(BuildContext context) {
    final units = context.units;
    final count = CurvedAnimation(
        parent: play,
        curve: const Interval(0.15, 1, curve: Curves.easeOutCubic));
    final half = (_left + _right) / 2;
    final third = (_right - _left) / 3;
    return AnimatedBuilder(
      animation: count,
      builder: (context, _) {
        final t = count.value;
        return Stack(
          children: [
            // Hairlines between the numbers.
            _divider(x: half, top: 388, bottom: 502),
            _divider(x: _left + third, top: 528, bottom: 634),
            _divider(x: _left + third * 2, top: 528, bottom: 634),
            _stat(
              x: (_left + half) / 2,
              top: 376,
              icon: Icons.route_outlined,
              value: units.fixed(48.2 * t, 2),
              unit: units.distanceUnit,
              label: 'DISTANCE',
              big: true,
            ),
            _stat(
              x: (half + _right) / 2,
              top: 376,
              icon: Icons.speed_rounded,
              value: '${units.speed(118 * t).round()}',
              unit: units.speedUnit,
              label: 'TOP SPEED',
              big: true,
            ),
            _stat(
              x: _left + third / 2,
              top: 524,
              icon: Icons.schedule_rounded,
              value: '74',
              unit: 'min',
              label: 'TIME',
            ),
            _stat(
              x: _left + third * 1.5,
              top: 524,
              icon: Icons.filter_hdr_outlined,
              value: '640',
              unit: 'm',
              label: 'ELEVATION GAIN',
            ),
            _stat(
              x: _left + third * 2.5,
              top: 524,
              icon: Icons.speed_rounded,
              value: '${units.speed(52).round()}',
              unit: units.speedUnit,
              label: 'AVG SPEED',
            ),
          ],
        );
      },
    );
  }

  static Widget _divider(
          {required double x, required double top, required double bottom}) =>
      Positioned(
        left: x - 1,
        top: top,
        width: 2,
        height: bottom - top,
        child: const ColoredBox(color: _line),
      );

  /// An icon, the number and its unit, and what it is, centred on [x].
  static Widget _stat({
    required double x,
    required double top,
    required IconData icon,
    required String value,
    required String unit,
    required String label,
    bool big = false,
  }) {
    const width = 280.0;
    final number = TextStyle(
      fontFamily: 'Inter',
      fontSize: big ? 40 : 35,
      fontWeight: FontWeight.w700,
      height: 1,
      letterSpacing: -0.6,
      color: _ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Positioned(
      left: x - width / 2,
      top: top,
      width: width,
      child: Column(
        children: [
          Icon(icon, size: big ? 38 : 34, color: _ink),
          SizedBox(height: big ? 8 : 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: value),
                TextSpan(
                    text: ' $unit', style: TextStyle(fontSize: big ? 36 : 32)),
              ]),
              maxLines: 1,
              style: number,
            ),
          ),
          SizedBox(height: big ? 12 : 10),
          Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 19,
              fontWeight: FontWeight.w600,
              height: 1,
              letterSpacing: 0.2,
              color: _label,
            ),
          ),
        ],
      ),
    );
  }
}
