import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../services/achievements.dart';
import '../theme.dart';
import 'ui.dart';

IconData badgeIcon(RideBadge badge) => switch (badge.kind) {
      BadgeKind.flags => Icons.flag_rounded,
      BadgeKind.distance => Icons.emoji_events_rounded,
      BadgeKind.longRide => Icons.route_rounded,
      BadgeKind.climb => Icons.terrain_rounded,
      BadgeKind.explorer => Icons.explore_rounded,
      BadgeKind.saddle => Icons.timer_rounded,
    };

/// A badge as a medal: lit orange once earned; grey, with a ring showing
/// the way there, until then.
class BadgeMedal extends StatelessWidget {
  const BadgeMedal(this.badge,
      {super.key, this.earned = true, this.progress = 1, this.size = 52});

  final RideBadge badge;
  final bool earned;

  /// 0 → 1, shown while it isn't [earned].
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Container(
              margin: EdgeInsets.all(size * 0.08),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: earned
                    ? RadialGradient(
                        center: const Alignment(-0.35, -0.45),
                        colors: [
                          Color.lerp(AppColors.primary, Colors.white, 0.35)!,
                          AppColors.primary,
                          Color.lerp(AppColors.primary, Colors.black, 0.2)!,
                        ],
                        stops: const [0, 0.55, 1],
                      )
                    : null,
                color: earned ? null : AppColors.panel,
                boxShadow: earned
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          blurRadius: size * 0.25,
                          offset: Offset(0, size * 0.06),
                        ),
                      ]
                    : null,
              ),
              child: Icon(badgeIcon(badge),
                  size: size * 0.42,
                  color: earned ? Colors.white : AppColors.mutedForeground),
            ),
          ),
          if (!earned)
            SizedBox.square(
              dimension: size,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: size * 0.06,
                color: AppColors.primary,
                backgroundColor: AppColors.border,
              ),
            ),
        ],
      ),
    );
  }
}

/// What's left to earn [badge]: "360 m to go", "1 ride to go".
String toGo(RideBadge badge, RiderTotals totals) {
  final left = badge.target - badge.value(totals);
  if (badge.unit == 'h') return '${left.toStringAsFixed(1)} h to go';
  final n = left.ceil();
  final unit = switch (badge.unit) {
    'rides' => n == 1 ? 'ride' : 'rides',
    'places' => n == 1 ? 'place' : 'places',
    final u => u,
  };
  return '${formatNumber(n)} $unit to go';
}

/// Every badge as a list of goals: the nearest to being earned first, those
/// already earned at the bottom. [visible] show; the rest drop down below.
class AchievementList extends StatefulWidget {
  const AchievementList({super.key, required this.totals});

  final RiderTotals totals;

  /// How many show until the rest are asked for.
  static const _visible = 5;

  /// Nearest to being earned first, earned last.
  static List<RideBadge> ordered(RiderTotals totals) =>
      [...RideBadge.all]..sort((a, b) {
          final ea = a.earnedBy(totals), eb = b.earnedBy(totals);
          if (ea != eb) return ea ? 1 : -1;
          if (ea) return 0;
          return b.progress(totals).compareTo(a.progress(totals));
        });

  @override
  State<AchievementList> createState() => _AchievementListState();
}

class _AchievementListState extends State<AchievementList> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final totals = widget.totals;
    final badges = AchievementList.ordered(totals);
    final earned = RideBadge.earned(totals).length;
    final shown =
        _open ? badges : badges.take(AchievementList._visible).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
                child: Text('Achievements', style: displayStyle(size: 18))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events_rounded,
                      size: 14, color: AppColors.accentForeground),
                  const SizedBox(width: 5),
                  Text('$earned / ${badges.length} achieved',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accentForeground)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 1, indent: 76, color: AppColors.border),
                  _GoalRow(badge: shown[i], totals: totals),
                ],
                if (badges.length > AchievementList._visible) ...[
                  const Divider(height: 1, color: AppColors.border),
                  InkWell(
                    onTap: () => setState(() => _open = !_open),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                              _open ? 'Show less' : 'Show all ${badges.length}',
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary)),
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: _open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
                            child: const Icon(Icons.keyboard_arrow_down,
                                size: 20, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A badge as a goal: a ring of how far along, what's left, and the count.
class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.badge, required this.totals});

  final RideBadge badge;
  final RiderTotals totals;

  @override
  Widget build(BuildContext context) {
    final earned = badge.earnedBy(totals);
    return InkWell(
      onTap: () => showBadgeSheet(context, badge, totals),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            _GoalRing(
              progress: badge.progress(totals),
              icon: badgeIcon(badge),
              earned: earned,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: badge.title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      TextSpan(
                          text: earned
                              ? ' • Achieved'
                              : ' • ${toGo(badge, totals)}',
                          style: TextStyle(
                              color: earned ? AppColors.primary : null)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15.5, color: AppColors.foreground),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    earned ? badge.description : badge.progressText(totals),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5, color: AppColors.mutedForeground),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A grey ring filling with orange round [icon]; full and lit once earned.
class _GoalRing extends StatelessWidget {
  const _GoalRing(
      {required this.progress, required this.icon, required this.earned});

  final double progress;
  final IconData icon;
  final bool earned;

  static const size = 46.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(earned ? 1 : progress),
        child: Center(
          child: Container(
            width: size - 14,
            height: size - 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: earned ? AppColors.primary : AppColors.panel,
            ),
            child: Icon(icon,
                size: 17,
                color: earned ? Colors.white : AppColors.mutedForeground),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = Offset.zero & size;
    final ring = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.border;
    canvas.drawArc(ring, 0, 2 * math.pi, false, track);
    if (progress <= 0) return;
    canvas.drawArc(
      ring,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = progress < 1 ? StrokeCap.round : StrokeCap.butt
        ..color = AppColors.primary,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// What [badge] takes, and how close the rider is.
void showBadgeSheet(BuildContext context, RideBadge badge, RiderTotals totals) {
  final earned = badge.earnedBy(totals);
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BadgeMedal(badge,
                earned: earned, progress: badge.progress(totals), size: 88),
            const SizedBox(height: 14),
            Text(badge.title, style: displayStyle(size: 26)),
            const SizedBox(height: 6),
            Text(badge.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 15, color: AppColors.mutedForeground)),
            const SizedBox(height: 14),
            earned
                ? const LabelMono('Earned', color: AppColors.primary)
                : Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: badge.progress(totals),
                          minHeight: 8,
                          backgroundColor: AppColors.secondary,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(badge.progressText(totals),
                          style: monoStyle(size: 12, tracking: 0)),
                    ],
                  ),
          ],
        ),
      ),
    ),
  );
}
