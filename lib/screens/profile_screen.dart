import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/core.dart';
import '../providers/navigation.dart';
import '../providers/rider.dart';
import '../providers/rides.dart';
import '../theme.dart';
import '../providers/my_rides.dart';
import '../pro/upgrade.dart';
import '../routes.dart';
import '../widgets/bike_chooser.dart';
import '../widgets/bike_form_sheet.dart';
import '../widgets/feedback_dialog.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_tabs.dart';
import '../widgets/rider_stats_card.dart';
import '../widgets/ui.dart';
import '../units.dart';

/// The signed-in rider's own profile: who they are, their counts and
/// garage, then their activities, memories and flags, as other riders see
/// them (plus rides still on this phone).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  /// Reloads what Profile shows; it keeps showing the current (real) data
  /// until the new data arrives.
  static Future<void> refresh(WidgetRef ref) {
    final uid = ref.read(currentUserIdProvider);
    return refreshAll(ref, [
      myProfileProvider.future,
      myBikesProvider.future,
      ...myRideSources,
      if (uid != null) ...[
        riderMemoriesProvider(uid).future,
        riderFlagsProvider(uid).future,
        riderFollowCountsProvider(uid).future,
      ],
    ]);
  }

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  ProfileTab _tab = ProfileTab.activities;

  void _loadMore(String? uid) {
    switch (_tab) {
      case ProfileTab.activities:
        ref.read(myRidesProvider.notifier).loadMore();
      case ProfileTab.memories:
        if (uid != null) {
          ref.read(riderMemoriesProvider(uid).notifier).loadMore();
        }
      case ProfileTab.flags || ProfileTab.garage:
        break;
    }
  }

  /// The rider's own profile: their flags are on Home.
  static const _tabs = [
    ProfileTab.activities,
    ProfileTab.memories,
    ProfileTab.garage,
  ];

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(myProfileProvider);
    final bikesState = ref.watch(myBikesProvider);
    final pendingState = ref.watch(myPendingRidesProvider);
    final ridesState = ref.watch(myRidesProvider);
    final uid = ref.watch(currentUserIdProvider);
    final activity = ref.watch(myActivityProvider);
    final rides = ref.watch(myRideFeedProvider);
    final units = context.units;
    final followers = uid == null
        ? null
        : ref.watch(riderFollowCountsProvider(uid)).value?.followers;

    final profile = profileState.value;
    final bikes = bikesState.value;
    final pages = ridesState.value;

    final loadingProfile = profileState.isLoading && profile == null;
    final failed = [profileState, bikesState, pendingState, ridesState]
        .any((state) => state.hasError);
    final error = !failed
        ? null
        : profile == null
            ? 'Couldn\'t load your profile. Pull down to retry.'
            : 'Couldn\'t refresh — showing what loaded earlier.';

    // Saving a bike reloads the bikes (and everything showing them).
    Future<void> editBike([BikeRecord? bike]) => showBikeFormSheet(
          context,
          bike: bike,
          defaultPrimary: bikes?.isEmpty ?? true,
        );

    return RefreshIndicator(
      onRefresh: () => ProfileScreen.refresh(ref),
      child: LoadMoreOnScroll(
        onLoadMore: () => _loadMore(uid),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 16),
              sliver: SliverList.list(
                children: [
                  RiseIn(
                    child: ProfileHeader(
                      profile: profile,
                      avatarSize: 64,
                      loading: loadingProfile,
                      followers: followers,
                      trailing: IconButton(
                        onPressed: () => openSettings(context),
                        icon: const Icon(Icons.settings_outlined, size: 22),
                        tooltip: 'Settings',
                      ),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.mutedForeground)),
                    ),
                  const SizedBox(height: 16),
                  // Throttle Pro: Upgrade, big; or the rider's Pro, quietly.
                  const UpgradeButton(),
                  const SizedBox(height: 12),
                  const FeedbackButton(),
                  const SizedBox(height: 20),
                  _stats(activity, units),
                ],
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: ProfileTabsHeader(
                tabs: _tabs,
                tab: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              sliver: switch (_tab) {
                ProfileTab.activities => RideListSliver(
                    rides: rides,
                    loading: ridesState.isLoading || pendingState.isLoading,
                    loadingMore: pages?.loadingMore ?? false,
                    empty: 'No rides yet. Hit Record and go ride!',
                    error: 'Couldn\'t load your rides. Pull down to retry.',
                  ),
                ProfileTab.memories when uid != null =>
                  MemoriesSliver(riderId: uid, mine: true),
                ProfileTab.garage => SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _AddBikeButton(onTap: editBike),
                        const SizedBox(height: 12),
                        bikes == null && !bikesState.isLoading
                            ? const TabMessage(
                                'Couldn\'t load your bikes. Pull down to retry.')
                            : bikes == null
                                ? const BikeGrid.loading()
                                : BikeGrid(
                                    bikes: bikes,
                                    tile: (b) => BikeTile.inGarage(
                                      bike: b,
                                      editable: true,
                                      onTap: () => editBike(b),
                                    ),
                                  ),
                      ],
                    ),
                  ),
                _ => const SliverToBoxAdapter(child: SizedBox.shrink()),
              },
            ),
            // Clear of the floating tab bar.
            SliverToBoxAdapter(
                child: SizedBox(
                    height: MediaQuery.paddingOf(context).bottom + 16)),
          ],
        ),
      ),
    );
  }

  /// Rides, distance and top speed: all-time, in one card.
  Widget _stats(MyActivity activity, Units units) {
    final totals = activity.totals;
    return RiderStatsCard(
      rides: totals?.rides,
      km: totals?.km,
      topKmh: totals == null ? null : activity.topSpeedKmh,
      units: units,
    );
  }
}

/// Opens the form for a new bike, above the garage.
class _AddBikeButton extends StatelessWidget {
  const _AddBikeButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.foreground,
          side: const BorderSide(color: AppColors.border),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        icon: const Icon(Icons.add, size: 20),
        label: Text('ADD MOTORCYCLE', style: displayStyle(size: 16)),
      ),
    );
  }
}
