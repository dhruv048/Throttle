import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';

/// Starts what's typed with a capital letter ("yamaha" → "Yamaha"), even if
/// the keyboard didn't, e.g. when pasting. Pair with
/// [TextCapitalization.words] so the keyboard capitalises each word too.
class CapitalizeFirstFormatter extends TextInputFormatter {
  const CapitalizeFirstFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final i = text.indexOf(RegExp(r'\S'));
    if (i < 0) return newValue;
    final upper = text[i].toUpperCase();
    if (upper == text[i]) return newValue;
    return newValue.copyWith(
        text: text.replaceRange(i, i + 1, upper),
        selection: newValue.selection);
  }
}

/// Keeps what's typed in lowercase (usernames).
class LowerCaseTextFormatter extends TextInputFormatter {
  const LowerCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(
        text: newValue.text.toLowerCase(), selection: newValue.selection);
  }
}

/// A dashed rounded-rectangle outline, for "add something" slots.
class DashedRRectPainter extends CustomPainter {
  const DashedRRectPainter({this.radius = 16});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect =
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const dash = 6.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRectPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

/// Closes the keyboard, wherever it's open.
void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.right,
  });

  final String title;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: RiseIn(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(title, style: displayStyle(size: 34)),
            ),
            if (right != null) right!,
          ],
        ),
      ),
    );
  }
}

class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.child});

  final Widget child;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _opacity =
        CurvedAnimation(parent: _c, curve: const Cubic(0.32, 0.72, 0, 1));
    _offset = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(_opacity);
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}

/// A field's label in the sign-up look: small, sentence case, muted.
const softFieldLabel = TextStyle(
    fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.mutedForeground);

/// How round [AppCard]s are below it, for a page that wants its own
/// (16 without one).
class CardRadius extends InheritedWidget {
  const CardRadius({super.key, required this.radius, required super.child});

  final double radius;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardRadius>()?.radius ?? 16;

  @override
  bool updateShouldNotify(CardRadius old) => old.radius != radius;
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.highlight = false,
    this.clip = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool highlight;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(CardRadius.of(context)),
        border: Border.all(
          color: highlight
              ? AppColors.primary.withValues(alpha: 0.4)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }
}

class LabelMono extends StatelessWidget {
  const LabelMono(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(), style: labelMono(color: color));
  }
}

class BlinkDot extends StatefulWidget {
  const BlinkDot({super.key, this.size = 6});

  final double size;

  @override
  State<BlinkDot> createState() => _BlinkDotState();
}

class _BlinkDotState extends State<BlinkDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.25).animate(_c),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: const BoxDecoration(
            color: AppColors.primary, shape: BoxShape.circle),
      ),
    );
  }
}

/// A glossy, tappable surface: every 2 s light glints across it, and it
/// presses in slightly under a finger.
class SheenButton extends StatefulWidget {
  const SheenButton({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = 16,
    this.foreground,
  });

  final Widget child;
  final VoidCallback onTap;

  /// Drawn over [child] and above the light (e.g. a button the glint passes
  /// behind), filling the same box.
  final Widget? foreground;

  /// Corner radius of [child], so the light stays on its surface.
  final double radius;

  @override
  State<SheenButton> createState() => _SheenButtonState();
}

class _SheenButtonState extends State<SheenButton>
    with SingleTickerProviderStateMixin {
  /// A glint every 2 s: 1 s of light, then 1 s of calm.
  static const _sweep = Duration(seconds: 1);
  static const _calm = Duration(seconds: 1);

  late final AnimationController _glint =
      AnimationController(vsync: this, duration: _sweep)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _queueGlint();
        });
  Timer? _next;
  bool _running = false;
  bool _pressed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only while on screen (tabs stay alive in an IndexedStack) and when the
    // rider hasn't asked for reduced motion.
    final run = TickerMode.valuesOf(context).enabled &&
        Visibility.of(context) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (run == _running) return;
    _running = run;
    if (run) {
      _queueGlint();
    } else {
      _next?.cancel();
      _glint.value = 0;
    }
  }

  /// The next glint, after the calm. Nothing animates (or repaints) in
  /// between.
  void _queueGlint() {
    _next?.cancel();
    if (!_running) return;
    _next = Timer(_calm, () {
      if (mounted && _running) _glint.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _glint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.radius);
    return AnimatedScale(
      scale: _pressed ? 0.98 : 1,
      duration: Duration(milliseconds: _pressed ? 90 : 180),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (down) => setState(() => _pressed = down),
          borderRadius: radius,
          child: Stack(
            children: [
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _GlintPainter(_glint, radius)),
                ),
              ),
              if (widget.foreground != null)
                Positioned.fill(child: IgnorePointer(child: widget.foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Light glinting off a glossy surface: a slanted streak with a bright core,
/// a soft halo and a faint second reflection trailing behind, wrapped in a
/// hint of the brand orange glow. The core is added to what's underneath
/// (like real light) rather than laid over it, so lettering and colours
/// brighten instead of turning grey.
class _GlintPainter extends CustomPainter {
  _GlintPainter(this.progress, this.radius) : super(repaint: progress);

  final Animation<double> progress;
  final BorderRadius radius;

  /// Lean of the streak from vertical (~22°).
  static const _tilt = 0.38;

  /// Warm daylight.
  static const _light = Color(0xFFFFF5EA);

  /// Brightness across the streak, trailing edge (0) to leading edge (1).
  static const _stops = <double>[
    0, .14, .22, .27, .33, .41, .46, .5, .54, .6, .7, 1, //
  ];
  static const _levels = <double>[
    0, .025, .085, .025, .035, .12, .28, .4, .28, .1, .025, 0, //
  ];

  /// Strength of the orange glow across the streak: either side of a whiter
  /// centre, like light with a coloured aura.
  static const _glowStops = <double>[0, .18, .33, .43, .5, .57, .67, .82, 1];
  static const _glowLevels = <double>[0, .03, .11, .15, .06, .15, .11, .03, 0];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1 || size.isEmpty) return;

    final width = (size.width * 0.45).clamp(110.0, 220.0);
    // The core crosses edge to edge (slant included), so the light is on the
    // surface for the whole sweep.
    final slant = size.height / 2 * math.tan(_tilt);
    final x = ui.lerpDouble(
        -slant, size.width + slant, Curves.easeInOutSine.transform(t))!;
    final center = Offset(x, size.height / 2);
    final across = Offset(math.cos(_tilt), math.sin(_tilt)) * (width / 2);
    // Full strength, with a quick fade in and out at the edges.
    final strength = _fade(t / 0.15) * _fade((1 - t) / 0.15);

    Shader streak(Color color, List<double> levels, List<double> stops) =>
        ui.Gradient.linear(
          center - across,
          center + across,
          [for (final l in levels) color.withValues(alpha: l * strength)],
          stops,
        );

    final surface = Offset.zero & size;
    canvas.save();
    // Just inside the edge, so a border stays crisp under the light.
    canvas.clipRRect(radius.toRRect(surface).deflate(1));
    canvas.drawRect(
      surface,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = streak(_light, _levels, _stops),
    );
    // After the light, which would otherwise wash it back to white. Multiply
    // tints white like coloured light but leaves the lettering crisp.
    canvas.drawRect(
      surface,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = streak(AppColors.primary, _glowLevels, _glowStops),
    );
    canvas.restore();
  }

  static double _fade(double v) => Curves.easeOut.transform(v.clamp(0, 1));

  @override
  bool shouldRepaint(covariant _GlintPainter old) =>
      old.progress != progress || old.radius != radius;
}

/// A plain note in place of a list's content (loading failed, nothing yet).
class TabMessage extends StatelessWidget {
  const TabMessage(this.text, {super.key, this.icon, this.title});

  final String text;
  final IconData? icon;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                  color: AppColors.accent, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: displayStyle(size: 18)),
                  const SizedBox(height: 4),
                ],
                Text(text,
                    style: const TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: AppColors.mutedForeground)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks the rider to confirm [action] (Cancel, or [action]); true if they
/// do.
Future<bool> confirm(BuildContext context,
    {required String title, String? message, required String action}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

/// A choice of a few [options] side by side, the picked one raised on a
/// white pill.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    this.icon,
  });

  final List<T> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String Function(T option) label;
  final IconData Function(T option)? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(child: _segment(option, on: option == value)),
        ],
      ),
    );
  }

  Widget _segment(T option, {required bool on}) {
    final icon = this.icon;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: () => onChanged(option),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: on ? AppColors.card : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon(option),
                    size: 16,
                    color: on ? AppColors.primary : AppColors.mutedForeground),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label(option),
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: on
                            ? AppColors.foreground
                            : AppColors.mutedForeground),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for the next page ([onLoadMore]) as [child]'s list nears its end.
class LoadMoreOnScroll extends StatelessWidget {
  const LoadMoreOnScroll(
      {super.key, required this.onLoadMore, required this.child});

  final VoidCallback onLoadMore;
  final Widget child;

  /// How close to the end, in pixels, before the next page is asked for.
  static const _ahead = 600.0;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < _ahead) {
          onLoadMore();
        }
        return false;
      },
      child: child,
    );
  }
}
