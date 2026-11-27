import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../models/models.dart';
import '../providers/my_rides.dart';
import '../providers/navigation.dart';
import '../providers/pages.dart';
import '../providers/rider.dart';
import '../providers/rides.dart';
import '../services/activity_period.dart';
import '../theme.dart';
import '../units.dart';
import '../widgets/activity_graph.dart';
import '../widgets/badges.dart';
import '../widgets/ride_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui.dart';

/// All of the rider's activity: totals and a graph for this year, month,
/// week or all time; their achievements; then every ride.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  /// Reloads what Activity shows; it keeps showing the current (real) data
  /// until the new data arrives.
  static Future<void> refresh(WidgetRef ref) => refreshAll(ref, [
        ...myRideSources,
        myProfileProvider.future,
      ]);

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  ActivityPeriod _period = ActivityPeriod.year;
  GraphMetric _metric = GraphMetric.distance;

  @override
  Widget build(BuildContext context) {
    final pagesState = ref.watch(myRidesProvider);
    final activity = ref.watch(myActivityProvider);
    final records = activity.records;
    final stats = activity.period(_period);
    final String? error;
    if (activity.error == null && !pagesState.hasError) {
      error = null;
    } else if (records == null && pagesState.value == null) {
      error = 'Couldn\'t load your activity. Pull down to retry.';
    } else {
      error = 'Couldn\'t refresh — showing what loaded earlier.';
    }

    final page = RefreshIndicator(
      onRefresh: () => ActivityScreen.refresh(ref),
      child: LoadMoreOnScroll(
        onLoadMore: ref.read(myRidesProvider.notifier).loadMore,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16),
          children: [
            const PageHeader(title: 'Activity'),
            if (error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(error,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.mutedForeground)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PeriodTabs(
                    period: _period,
                    onChanged: (p) => setState(() => _period = p),
                  ),
                  const SizedBox(height: 14),
                  _tiles(stats, activity.loading),
                  const SizedBox(height: 14),
                  if (stats != null)
                    AppCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                      child: ActivityGraph(stats: stats, metric: _metric),
                    )
                  else if (activity.loading)
                    const Shimmer(child: SkeletonBox(height: 260)),
                  if (activity.totals != null) ...[
                    const SizedBox(height: 28),
                    AchievementList(totals: activity.totals!),
                  ],
                  const SizedBox(height: 28),
                  Text('Your rides', style: displayStyle(size: 18)),
                  const SizedBox(height: 10),
                  ..._ridesSection(pagesState),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(toolbarHeight: 44),
      body: SafeArea(top: false, child: page),
    );
  }

  /// Km, rides, metres climbed and hours in the period; tap one to graph it.
  Widget _tiles(PeriodStats? stats, bool loading) {
    final units = context.units;
    final tiles = [
      (
        GraphMetric.distance,
        Icons.two_wheeler_rounded,
        stats == null ? null : units.total(stats.km),
        '${units.distanceUnit} ridden'
      ),
      (
        GraphMetric.rides,
        Icons.flag_rounded,
        stats == null ? null : '${stats.rides}',
        'rides'
      ),
      (
        GraphMetric.climb,
        Icons.terrain_rounded,
        stats == null ? null : formatNumber(stats.climbM.round()),
        'm climbed'
      ),
      (
        GraphMetric.time,
        Icons.schedule_rounded,
        stats == null ? null : formatHours(stats.movingSecs),
        'hours'
      ),
    ];
    Widget tile(int i) {
      final (metric, icon, value, label) = tiles[i];
      return Expanded(
        child: _StatTile(
          icon: icon,
          value: value,
          label: label,
          loading: loading,
          selected: _metric == metric,
          onTap: () => setState(() => _metric = metric),
        ),
      );
    }

    return Column(
      children: [
        Row(children: [tile(0), const SizedBox(width: 12), tile(1)]),
        const SizedBox(height: 12),
        Row(children: [tile(2), const SizedBox(width: 12), tile(3)]),
      ],
    );
  }

  /// Rides still on this phone first (they're the newest), then the
  /// uploaded ones, a page at a time.
  List<Widget> _ridesSection(AsyncValue<Pages<FeedItem>> pagesState) {
    final pages = pagesState.value;
    final all = ref.watch(myRideFeedProvider) ?? const <FeedItem>[];
    return [
      for (final item in all)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: RideCard(key: ValueKey(item.ride.id), item: item),
        ),
      if (pages == null && pagesState.isLoading)
        const RideListSkeleton()
      else if (pages != null && all.isEmpty)
        const AppCard(
          padding: EdgeInsets.all(16),
          child: Text('No rides yet. Hit Record and go ride!',
              style: TextStyle(fontSize: 14, color: AppColors.mutedForeground)),
        )
      else if (pages?.hasMore ?? false)
        Center(
          child: pages!.loadingMore
              ? const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: RideCardSkeleton(),
                )
              : TextButton(
                  onPressed: () =>
                      ref.read(myRidesProvider.notifier).loadMore(),
                  child: const Text('Load more')),
        ),
    ];
  }
}

/// This Year · This Month · This Week · All Time.
class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({required this.period, required this.onChanged});

  final ActivityPeriod period;
  final ValueChanged<ActivityPeriod> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedPills(
        options: ActivityPeriod.values,
        value: period,
        onChanged: onChanged,
        label: (p) => p.label,
      );
}

/// A total with its icon; the one the graph shows is lit orange.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.loading,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String? value;
  final String label;
  final bool loading;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AppCard(
          highlight: selected,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? AppColors.accent : AppColors.secondary,
                ),
                child: Icon(icon,
                    size: 22,
                    color: selected ? AppColors.primary : AppColors.foreground),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 28,
                      child: value != null
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child:
                                  Text(value!, style: displayStyle(size: 24)))
                          : loading
                              ? const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Shimmer(
                                      child:
                                          SkeletonBox(width: 50, height: 20)))
                              : Text('–',
                                  style: displayStyle(
                                      size: 24,
                                      color: AppColors.mutedForeground)),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: LabelMono(label)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
