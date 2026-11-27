import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/rides.dart';
import '../theme.dart';

/// "1 fire", "124 fires".
String firesText(int n) => '$n ${n == 1 ? 'fire' : 'fires'}';

/// 🔥 124, under a ride's card and on its page: tap to drop a fire (or take
/// it back). Fires are how riders cheer a ride (stored as kudos).
class FireButton extends ConsumerStatefulWidget {
  const FireButton({super.key, required this.item});

  final FeedItem item;

  @override
  ConsumerState<FireButton> createState() => _FireButtonState();
}

class _FireButtonState extends ConsumerState<FireButton>
    with SingleTickerProviderStateMixin, _FireTap {
  @override
  FeedItem get item => widget.item;

  @override
  Widget build(BuildContext context) => _pill(context);
}

/// Dropping a fire: a haptic tap, the icon pops, and flames rise from it.
/// Taking one back is quiet.
mixin _FireTap<T extends ConsumerStatefulWidget>
    on ConsumerState<T>, SingleTickerProviderStateMixin<T> {
  FeedItem get item;

  final _icon = GlobalKey();

  /// 🔥 47: a soft pill that turns orange once fired, its count rolling up.
  /// Tap to drop a fire (or take it back).
  Widget _pill(BuildContext context) {
    final fired = item.likedByMe;
    final count = item.ride.kudosCount;
    final ink = fired ? AppColors.primaryForeground : AppColors.foreground;
    return Semantics(
      button: true,
      toggled: fired,
      label: fired ? 'Fired, ${firesText(count)}' : 'Fire, ${firesText(count)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: toggle,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          height: 38,
          padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
          decoration: BoxDecoration(
            color: fired ? AppColors.primary : AppColors.secondary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              popping(
                  const Text('🔥', style: TextStyle(fontSize: 16, height: 1))),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, animation) => ClipRect(
                  child: SlideTransition(
                    position:
                        Tween(begin: const Offset(0, 0.9), end: Offset.zero)
                            .animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                ),
                child: Text('$count',
                    key: ValueKey(count),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  late final AnimationController _pop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.45)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 40),
    TweenSequenceItem(
        tween: Tween(begin: 1.45, end: 1.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 60),
  ]);

  void toggle() {
    final firing = !item.likedByMe;
    ref.read(kudosProvider.notifier).toggle(item);
    if (!firing) return;
    // No haptics where there's no engine for them (e.g. tests).
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    _pop.forward(from: 0);
    _burst();
  }

  Widget popping(Widget icon) => ScaleTransition(
        key: _icon,
        scale: _pop.drive(_scale),
        child: icon,
      );

  /// Flames floating up out of the icon, over everything (cards clip).
  void _burst() {
    final box = _icon.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (box == null || !box.hasSize || overlay == null) return;
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;
    final centre =
        box.localToGlobal(box.size.center(Offset.zero), ancestor: overlayBox);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: centre.dx - _FireBurst.size / 2,
        top: centre.dy - _FireBurst.size,
        width: _FireBurst.size,
        height: _FireBurst.size,
        child: _FireBurst(onDone: () {
          if (entry.mounted) entry.remove();
        }),
      ),
    );
    overlay.insert(entry);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }
}

/// A few 🔥 rising from the bottom middle of its box, spreading and fading.
class _FireBurst extends StatefulWidget {
  const _FireBurst({required this.onDone});

  final VoidCallback onDone;

  static const size = 140.0;

  @override
  State<_FireBurst> createState() => _FireBurstState();
}

class _FireBurstState extends State<_FireBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..forward().whenComplete(widget.onDone);

  /// Direction (radians from straight up), how far, how big, how late.
  late final List<(double, double, double, double)> _flames = () {
    final random = math.Random();
    return [
      for (var i = 0; i < 5; i++)
        (
          (i - 2) * 0.26 + (random.nextDouble() - 0.5) * 0.16,
          64 + random.nextDouble() * 32,
          16 + random.nextDouble() * 10,
          i == 2 ? 0.0 : random.nextDouble() * 0.18,
        ),
    ];
  }();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (angle, distance, size, delay) in _flames)
              _flame(angle, distance, size,
                  ((_t.value - delay) / (1 - delay)).clamp(0.0, 1.0)),
          ],
        ),
      ),
    );
  }

  Widget _flame(double angle, double distance, double size, double t) {
    final rise = Curves.easeOutCubic.transform(t) * distance;
    final x = math.sin(angle) * rise;
    final y = -math.cos(angle) * rise;
    final scale =
        0.4 + Curves.easeOutBack.transform(math.min(t * 2.5, 1)) * 0.6;
    final opacity = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
    return Positioned(
      left: _FireBurst.size / 2 + x - size / 2,
      top: _FireBurst.size + y - size / 2,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: scale,
          child: Text('🔥',
              style: TextStyle(
                  inherit: false,
                  fontSize: size,
                  height: 1,
                  color: Colors.black,
                  decoration: TextDecoration.none)),
        ),
      ),
    );
  }
}
