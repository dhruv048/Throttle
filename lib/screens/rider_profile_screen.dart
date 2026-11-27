import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/core.dart';
import '../providers/navigation.dart';
import '../providers/rider.dart';
import '../providers/rides.dart';
import '../theme.dart';
import '../units.dart';
import '../widgets/bike_chooser.dart';
import '../widgets/follow_button.dart';
import '../widgets/flags/flags_map.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_tabs.dart';
import '../widgets/rider_stats_card.dart';
import '../widgets/ui.dart';

/// Any rider's page: who they are, Follow, their garage, then their
/// activities (the rides you may see: followers-only ones once you follow
/// them), memories (their rides' photos) and flags (where their rides
/// reached).
class RiderProfileScreen extends ConsumerStatefulWidget {
  const RiderProfileScreen({super.key, required this.riderId, this.initial});

  final String riderId;

  /// What's already known (e.g. from a ride card), shown while loading.
  final Profile? initial;

  @override
  ConsumerState<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends ConsumerState<RiderProfileScreen> {
  ProfileTab _tab = ProfileTab.activities;

  String get riderId => widget.riderId;

  Future<void> _refresh() => refreshAll(ref, [
        riderProfileProvider(riderId).future,
        riderStatsProvider(riderId).future,
        riderBikesProvider(riderId).future,
        riderRidesProvider(riderId).future,
        riderMemoriesProvider(riderId).future,
        riderFlagsProvider(riderId).future,
      ]);

  void _loadMore() {
    switch (_tab) {
      case ProfileTab.activities:
        ref.read(riderRidesProvider(riderId).notifier).loadMore();
      case ProfileTab.memories:
        ref.read(riderMemoriesProvider(riderId).notifier).loadMore();
      case ProfileTab.flags || ProfileTab.garage:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(riderProfileProvider(riderId));
    final stats = ref.watch(riderStatsProvider(riderId)).value;
    final units = context.units;
    final bikesState = ref.watch(riderBikesProvider(riderId));
    final isMe = ref.watch(currentUserIdProvider) == riderId;

    final profile = profileState.value ?? widget.initial;
    final notFound = profileState.hasValue && profileState.value == null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
      ),
      body: notFound
          ? Center(
              child: Text('This rider isn\'t on Throttle any more.',
                  style: monoStyle(size: 12, tracking: 0)),
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: LoadMoreOnScroll(
                onLoadMore: _loadMore,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      sliver: SliverList.list(
                        children: [
                          ProfileHeader(
                              profile: profile,
                              avatarSize: 72,
                              loading: profile == null),
                          if (profile?.bio?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 14),
                            Text(profile!.bio!.trim(),
                                style:
                                    const TextStyle(fontSize: 14, height: 1.4)),
                          ],
                          if (!isMe) ...[
                            const SizedBox(height: 16),
                            LayoutBuilder(
                              builder: (context, constraints) => FollowButton(
                                riderId: riderId,
                                width: constraints.maxWidth,
                                height: 42,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          RiderStatsCard(
                            rides: stats?.rides,
                            km: stats?.km,
                            topKmh: stats?.topKmh,
                            units: units,
                          ),
                        ],
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: ProfileTabsHeader(
                        tabs: ProfileTab.values,
                        tab: _tab,
                        onChanged: (t) => setState(() => _tab = t),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      sliver: switch (_tab) {
                        ProfileTab.activities => _activities(isMe),
                        ProfileTab.memories =>
                          MemoriesSliver(riderId: riderId, mine: isMe),
                        ProfileTab.flags =>
                          FlagsSliver(riderId: riderId, mine: isMe),
                        ProfileTab.garage => SliverToBoxAdapter(
                            child: _garage(bikesState, isMe: isMe),
                          ),
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _activities(bool isMe) {
    final ridesState = ref.watch(riderRidesProvider(riderId));
    final pages = ridesState.value;
    return RideListSliver(
      rides: pages?.items,
      loading: ridesState.isLoading,
      loadingMore: pages?.loadingMore ?? false,
      empty: isMe
          ? 'Your rides will show here.'
          : 'No rides to show yet. Riders can keep rides for their '
              'followers or just themselves.',
    );
  }

  Widget _garage(AsyncValue<List<BikeRecord>> bikesState,
      {required bool isMe}) {
    final bikes = bikesState.value;
    if (bikes == null) {
      return bikesState.isLoading
          ? const BikeGrid.loading()
          : const TabMessage('Couldn\'t load bikes. Pull down to retry.');
    }
    if (bikes.isEmpty) {
      return TabMessage(
        isMe
            ? 'Add your motorcycle in Profile.'
            : 'No motorcycles in their garage yet.',
        icon: Icons.two_wheeler_outlined,
        title: 'Empty garage',
      );
    }
    return BikeGrid(bikes: bikes, tile: (b) => BikeTile.inGarage(bike: b));
  }
}
