import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers/my_rides.dart';
import '../providers/rides.dart';
import '../services/activity_period.dart';
import '../theme.dart';
import '../units.dart';
import 'ride_card.dart';
import 'skeleton.dart';
import 'ui.dart';

/// Everything the rider has ridden, in one row: km, rides, metres climbed
/// and hours. Sits along the bottom of Home's map card.
class ActivityTotalsRow extends ConsumerWidget {
  const ActivityTotalsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(myActivityProvider);
    final totals = activity.totals;
    final units = context.units;
    final cells = [
      (
        totals == null ? null : units.total(totals.km),
        '${units.distanceUnit} ridden'
      ),
      (totals == null ? null : '${totals.rides}', 'rides'),
      (
        totals == null ? null : formatNumber(totals.climbM.round()),
        'm climbed'
      ),
      (totals == null ? null : formatHours(activity.movingSecs), 'hours'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0)
                const VerticalDivider(
                    width: 1, thickness: 1, color: AppColors.border),
              Expanded(child: _cell(cells[i].$1, cells[i].$2, activity)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cell(String? value, String label, MyActivity activity) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 26,
          child: value != null
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: displayStyle(size: 22)),
                )
              : activity.loading
                  ? const Center(
                      child: Shimmer(child: SkeletonBox(width: 40, height: 20)))
                  : Center(
                      child: Text('–',
                          style: displayStyle(
                              size: 22, color: AppColors.mutedForeground))),
        ),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, child: LabelMono(label)),
      ],
    );
  }
}

/// "See all activity >", in the app's orange.
class SeeAllLink extends StatelessWidget {
  const SeeAllLink(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary)),
              const Icon(Icons.chevron_right,
                  size: 18, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// This week, a bar a day: today in orange.
class WeeklyActivityCard extends ConsumerWidget {
  const WeeklyActivityCard({super.key, required this.onSeeAll});

  final VoidCallback onSeeAll;

  static const _chartHeight = 120.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(myActivityProvider);
    final week = activity.period(ActivityPeriod.week);
    final units = context.units;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Weekly activity', style: displayStyle(size: 18)),
              ),
              SeeAllLink('See all activity', onTap: onSeeAll),
            ],
          ),
          if (week != null)
            Text(
              'This week · ${units.totalText(week.km)} · '
              '${plural(week.rides, 'ride')}',
              style: monoStyle(size: 11, tracking: 0),
            )
          else if (activity.loading)
            const Shimmer(child: SkeletonBox(width: 140, height: 11)),
          const SizedBox(height: 14),
          if (week != null)
            _bars(week, units)
          else if (activity.loading)
            const Shimmer(child: SkeletonBox(height: _chartHeight + 22))
          else
            SizedBox(
              height: _chartHeight + 22,
              child: Center(
                child: Text(activity.error ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.mutedForeground)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bars(PeriodStats week, Units units) {
    final most = week.buckets.fold<double>(0, (m, b) => b.km > m ? b.km : m);
    const room = _chartHeight - 16; // for the number over the tallest bar
    // A week with no rides says so where the bars would stand, rather than
    // leaving an empty band above a row of slivers.
    return Stack(
      children: [
        _barRow(week, units, most, room),
        if (most == 0)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _chartHeight - 16,
            child: Center(
              child: Text('No rides yet this week',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.mutedForeground)),
            ),
          ),
      ],
    );
  }

  Widget _barRow(PeriodStats week, Units units, double most, double room) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < week.buckets.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: '${week.buckets[i].label}, '
                  '${units.totalText(week.buckets[i].km)}',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: _chartHeight,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (week.buckets[i].km > 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(units.short(week.buckets[i].km),
                                style: monoStyle(
                                    size: 10,
                                    tracking: 0,
                                    weight: FontWeight.w500,
                                    color: i == week.current
                                        ? AppColors.primary
                                        : null)),
                          ),
                        const SizedBox(height: 3),
                        Container(
                          // A sliver for days without a ride.
                          height: most > 0
                              ? 8 + week.buckets[i].km / most * (room - 11)
                              : 8,
                          decoration: BoxDecoration(
                            color: i == week.current
                                ? AppColors.primary
                                : week.buckets[i].km > 0
                                    ? AppColors.grid
                                    : AppColors.secondary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(week.buckets[i].axisLabel,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: i == week.current
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: i == week.current
                              ? AppColors.foreground
                              : AppColors.mutedForeground)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The rider's latest rides, for Home.
class RecentRides extends ConsumerWidget {
  const RecentRides({super.key, required this.onSeeAll});

  final VoidCallback onSeeAll;

  static const _count = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pagesState = ref.watch(myRidesProvider);
    final items = ref.watch(myRideFeedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
                child: Text('Recent rides', style: displayStyle(size: 18))),
            if (items != null && items.length > _count)
              SeeAllLink('See all', onTap: onSeeAll),
          ],
        ),
        const SizedBox(height: 10),
        if (items == null)
          pagesState.isLoading
              ? const RideCardSkeleton()
              : const Text('Couldn\'t load your rides. Pull down to retry.',
                  style:
                      TextStyle(fontSize: 13, color: AppColors.mutedForeground))
        else if (items.isEmpty)
          const AppCard(
            padding: EdgeInsets.all(16),
            child: Text('No rides yet. Hit Start Ride and go ride!',
                style:
                    TextStyle(fontSize: 14, color: AppColors.mutedForeground)),
          )
        else
          for (final item in items.take(_count))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: RideCard(key: ValueKey(item.ride.id), item: item),
            ),
      ],
    );
  }
}
