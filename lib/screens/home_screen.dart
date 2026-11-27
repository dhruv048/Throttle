import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../models/models.dart';
import '../pro/upgrade.dart';
import '../providers/core.dart';
import '../providers/my_rides.dart';
import '../providers/navigation.dart';
import '../providers/notifications.dart';
import '../providers/rider.dart';
import '../providers/rides.dart';
import '../routes.dart';
import '../theme.dart';
import '../units.dart';
import '../widgets/activity_stats.dart';
import '../widgets/flags/flags_globe.dart';
import '../widgets/flags/ride_flag.dart';
import '../widgets/location_ask.dart';
import '../widgets/skeleton.dart';
import '../widgets/throttle_mark.dart';
import '../widgets/ui.dart';

/// The rider's own home: their flags (every place their rides reached, on a
/// globe that drops into the map), riding next, and the places they've
/// been. Other riders' rides are a tap away in Discover.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  /// Reloads what Home shows; each part keeps its current (real) data until
  /// the new data arrives.
  static Future<void> refresh(WidgetRef ref) {
    final uid = ref.read(currentUserIdProvider);
    return refreshAll(ref, [
      myProfileProvider.future,
      myBikesProvider.future,
      ...myRideSources,
      unreadNotificationCountProvider.future,
      if (uid != null) riderFlagsProvider(uid).future,
    ]);
  }

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Bumped by pull-to-refresh, so the globe flies in again.
  int _globeRun = 0;

  @override
  void initState() {
    super.initState();
    // A new rider lands here after signing up: ask for location now, not
    // halfway into their first ride.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      () async {
        await offerProOnce(context, ref);
        if (!mounted) return;
        await askForLocationOnce(context, ref);
        if (mounted) await askForNotificationsOnce(context, ref);
      }();
    });
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(myFlagsProvider);
    return Column(
      children: [
        // Stays put while the page scrolls under it.
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ThrottleMark(size: 25, color: ThrottleMark.ink),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () {
              setState(() => _globeRun++);
              return HomeScreen.refresh(ref);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(
                  top: 12, bottom: MediaQuery.paddingOf(context).bottom + 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _startRide(),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child:
                      WeeklyActivityCard(onSeeAll: () => openActivity(context)),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: FlagsGlobe(
                    height: 380,
                    key: ValueKey(_globeRun),
                    flags: flags,
                    overlay: const ActivityTotalsRow(),
                  ),
                ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: RecentRides(onSeeAll: () => openActivity(context)),
                ),
                if (flags != null && flags.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _places(flags),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The orange "Ready to ride" card: the primary bike's name big, its
  /// distance underneath, a white play button. The glint sweeps over it.
  Widget _startRide() {
    final bikesState = ref.watch(myBikesProvider);
    final bikes = bikesState.value;
    // The bike Record will credit the next ride to.
    final bike = ref.watch(selectedBikeProvider);
    final loading = bikes == null && bikesState.isLoading;
    final title = bike?.name ?? (loading ? '' : 'Start Ride');
    final sub = bike != null
        ? '${context.units.totalText(bike.riddenKm)} ridden'
        : bikes != null
            ? 'Add a bike in Profile'
            : '';
    const onPrimary = AppColors.primaryForeground;
    return SheenButton(
      radius: 26,
      onTap: () => ref.read(currentTabProvider.notifier).show(AppTab.record),
      foreground: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Container(
            width: 56,
            height: 56,
            decoration:
                const BoxDecoration(shape: BoxShape.circle, color: onPrimary),
            padding: const EdgeInsets.only(left: 3),
            child: const Icon(Icons.play_arrow_rounded,
                color: AppColors.primary, size: 30),
          ),
        ),
      ),
      child: Container(
        height: 112,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 0),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.28),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ready to ride',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: onPrimary.withValues(alpha: 0.75))),
                  const SizedBox(height: 2),
                  if (loading)
                    const Shimmer(child: SkeletonBox(width: 140, height: 28))
                  else
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: displayStyle(size: 30, color: onPrimary)),
                  const SizedBox(height: 2),
                  Text(sub,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: onPrimary.withValues(alpha: 0.8))),
                ],
              ),
            ),
            // Room for the play button, drawn above the glint.
            const SizedBox(width: 56, height: 56),
          ],
        ),
      ),
    );
  }

  /// The latest places the rider's rides reached.
  Widget _places(List<RideFlag> flags) {
    final latest = [...flags]..sort(
        (a, b) => (b.rodeAt ?? DateTime(0)).compareTo(a.rodeAt ?? DateTime(0)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LabelMono('Places you\'ve reached'),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            children: [
              for (var i = 0; i < latest.length && i < 6; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 58, color: AppColors.border),
                _PlaceRow(
                  key: ValueKey(latest[i].rideId),
                  flag: latest[i],
                  onTap: () => openFlagRide(context, ref, latest[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({super.key, required this.flag, required this.onTap});

  final RideFlag flag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final when = flag.rodeAt;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            const PlantedFlag(size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(flag.place ?? flag.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: displayStyle(size: 17)),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (flag.place != null) flag.title,
                      if (when != null) timeAgo(when),
                      context.units.shortText(flag.distanceKm),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: monoStyle(size: 11, tracking: 0),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.mutedForeground),
          ],
        ),
      ),
    );
  }
}
