import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Confetti fired up and inward from both sides of the screen, then
/// fluttering down, as [progress] runs 0 → 1. Paints nothing before or
/// after.
class ConfettiPainter extends CustomPainter {
  ConfettiPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  /// How long [progress] should take to run.
  static const duration = Duration(milliseconds: 3000);

  static const _colors = [
    AppColors.primary,
    Color(0xFFFF8A3D),
    Color(0xFFFFC078),
    AppColors.foreground,
    Color(0xFF74C0FC),
  ];

  static final List<_Bit> _bits = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 260; i++)
        _Bit(
          fromLeft: i.isEven,
          // 30–80° above the horizontal.
          angle: (30 + random.nextDouble() * 50) * math.pi / 180,
          speed: 600 + random.nextDouble() * 800,
          spin: (random.nextDouble() - 0.5) * 14,
          flip: 4 + random.nextDouble() * 8,
          phase: random.nextDouble() * math.pi * 2,
          // A volley, not a single pop: most go at once, the rest follow.
          delay: random.nextDouble() < 0.6
              ? random.nextDouble() * 0.1
              : 0.15 + random.nextDouble() * 0.35,
          color: _colors[i % _colors.length],
          size: 6 + random.nextDouble() * 6,
        ),
    ];
  }();

  /// Air resistance and gravity: pieces slow quickly, then drift down at
  /// about gravity / drag px/s.
  static const _drag = 3.0;
  static const _gravity = 600.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final secs = t * duration.inMilliseconds / 1000;
    final fade = t < 0.75 ? 1.0 : (1 - t) / 0.25;
    for (final b in _bits) {
      final s = secs - b.delay;
      if (s <= 0) continue;
      final slowed = (1 - math.exp(-_drag * s)) / _drag;
      final dir = b.fromLeft ? 1.0 : -1.0;
      final x = (b.fromLeft ? 0.0 : size.width) +
          dir * math.cos(b.angle) * b.speed * slowed +
          // Flutter side to side as it falls.
          math.sin(s * 5 + b.phase) * 10 * math.min(s, 1);
      final y = size.height * 0.45 -
          math.sin(b.angle) * b.speed * slowed +
          _gravity / _drag * (s - slowed);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.spin * s + b.phase);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: b.size,
          // Turning over: seen edge-on, then flat.
          height: b.size * 0.55 * math.cos(b.flip * s + b.phase).abs() + 1,
        ),
        Paint()..color = b.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter old) => old.progress != progress;
}

class _Bit {
  const _Bit({
    required this.fromLeft,
    required this.angle,
    required this.speed,
    required this.spin,
    required this.flip,
    required this.phase,
    required this.delay,
    required this.color,
    required this.size,
  });

  final bool fromLeft;
  final double angle;
  final double speed;
  final double spin;
  final double flip;
  final double phase;
  final double delay;
  final Color color;
  final double size;
}
