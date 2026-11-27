import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// DONE after a ride: a quick "Ride complete" over everything, a tick
/// drawing itself in an orange ring that pops in, then it fades away.
///
/// The returned future completes once the screen is covered, so the caller
/// can change what's underneath (close the ride, go Home) unseen; the
/// overlay then plays out and removes itself. With animations turned off it
/// completes at once and shows nothing.
Future<void> showRideComplete(BuildContext context, {String? detail}) {
  if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
    return Future.value();
  }
  final covered = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => RideComplete(
      detail: detail,
      onCovered: () {
        if (!covered.isCompleted) covered.complete();
      },
      onDone: () {
        if (!covered.isCompleted) covered.complete();
        entry.remove();
      },
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  return covered.future;
}

class RideComplete extends StatefulWidget {
  const RideComplete(
      {super.key, this.detail, required this.onCovered, required this.onDone});

  /// Under "Ride complete", e.g. the distance.
  final String? detail;

  /// The veil is fully over the screen.
  final VoidCallback onCovered;

  /// It's faded away.
  final VoidCallback onDone;

  /// How long the whole thing takes.
  static const duration = Duration(milliseconds: 1900);

  @override
  State<RideComplete> createState() => _RideCompleteState();
}

class _RideCompleteState extends State<RideComplete>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: RideComplete.duration);

  // Parts of the timeline, 0 → 1.
  late final _veilIn = _part(0, 0.14, Curves.easeOut);
  late final _ring = _part(0.08, 0.42, Curves.elasticOut);
  late final _tick = _part(0.26, 0.5, Curves.easeOutCubic);
  late final _text = _part(0.34, 0.56, Curves.easeOutCubic);
  late final _out = _part(0.84, 1, Curves.easeIn);

  Animation<double> _part(double from, double to, Curve curve) =>
      CurvedAnimation(parent: _c, curve: Interval(from, to, curve: curve));

  bool _covered = false;
  bool _ticked = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_covered && _c.value >= 0.16) {
        _covered = true;
        widget.onCovered();
      }
      if (!_ticked && _c.value >= 0.3) {
        _ticked = true;
        HapticFeedback.mediumImpact();
      }
    });
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Swallows taps while it's up (it's gone in under two seconds).
    return AbsorbPointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final opacity = (_veilIn.value * (1 - _out.value)).clamp(0.0, 1.0);
          final rise = 1 - _text.value;
          return Opacity(
            opacity: opacity,
            child: Material(
              color: AppColors.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.scale(
                      scale: 0.4 + 0.6 * _ring.value,
                      child: SizedBox(
                        width: 112,
                        height: 112,
                        child: CustomPaint(
                          painter: _TickPainter(
                              ring: _ring.value.clamp(0.0, 1.0),
                              tick: _tick.value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Opacity(
                      opacity: _text.value,
                      child: Transform.translate(
                        offset: Offset(0, 14 * rise),
                        child: Column(
                          children: [
                            Text('Ride complete',
                                style: displayStyle(
                                    size: 30, weight: FontWeight.w700)),
                            if (widget.detail != null) ...[
                              const SizedBox(height: 6),
                              Text(widget.detail!,
                                  style: monoStyle(size: 13, tracking: 0.4)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// An orange disc with a soft halo, and a white tick drawn [tick] of the
/// way along.
class _TickPainter extends CustomPainter {
  _TickPainter({required this.ring, required this.tick});

  final double ring;
  final double tick;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    // The halo spreads out and fades as the ring settles.
    canvas.drawCircle(
        c,
        r * (1 + 0.35 * ring),
        Paint()
          ..color = AppColors.primary
              .withValues(alpha: 0.18 * (1 - tick).clamp(0.0, 1.0)));
    canvas.drawCircle(c, r, Paint()..color = AppColors.primary);
    if (tick <= 0) return;

    final path = Path()
      ..moveTo(c.dx - r * 0.38, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.1, c.dy + r * 0.3)
      ..lineTo(c.dx + r * 0.42, c.dy - r * 0.28);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * math.min(1, tick)),
      Paint()
        ..color = AppColors.primaryForeground
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.ring != ring || old.tick != tick;
}
