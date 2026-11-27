import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/navigation.dart';
import '../providers/rider.dart';
import '../providers/rides.dart';
import '../services/achievements.dart';
import '../providers/core.dart';
import '../theme.dart';
import '../units.dart';
import '../routes.dart';
import '../widgets/country_flag.dart';
import '../widgets/follow_button.dart';
import '../widgets/ride_card.dart';
import '../widgets/rider_avatar.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui.dart';

/// What a search looks for.
enum _Find { rides, riders }

/// Other riders' popular rides, a page at a time; search for rides or
/// riders; the leaderboard a tap away.
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  /// Reloads what Discover shows (a search on screen too); each list keeps
  /// its current (real) data until the new data arrives.
  static Future<void> refresh(WidgetRef ref) {
    ref.invalidate(riderSearchProvider);
    ref.invalidate(rideSearchProvider);
    return refreshAll(ref, [
      popularRidesProvider.future,
      followingProvider.future,
    ]);
  }

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  _Find _find = _Find.rides;
  final _search = TextEditingController();

  /// What's typed in the search box, and what was searched for: the same
  /// once typing pauses.
  String _query = '';
  String _searched = '';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool get _searching => _query.trim().isNotEmpty;

  void _onSearch(String value) {
    setState(() => _query = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300),
        () => setState(() => _searched = value));
  }

  void _clear() {
    _search.clear();
    _searchDebounce?.cancel();
    setState(() => _query = _searched = '');
  }

  @override
  Widget build(BuildContext context) {
    // Who the rider follows, for the Follow buttons, before they're shown.
    ref.watch(followingProvider);
    return RefreshIndicator(
      onRefresh: () => DiscoverScreen.refresh(ref),
      child: LoadMoreOnScroll(
        onLoadMore: () {
          if (!_searching) ref.read(popularRidesProvider.notifier).loadMore();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Clear of the floating tab bar.
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16),
          children: [
            PageHeader(
              title: 'Discover',
              right: _LeaderboardButton(
                onTap: () => openLeaderboard(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  _searchBox(),
                  if (_searching) ...[
                    const SizedBox(height: 12),
                    _FindToggle(
                      find: _find,
                      onChanged: (f) => setState(() => _find = f),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: !_searching
                    ? _popular()
                    : _find == _Find.rides
                        ? _rideResults()
                        : _riderResults(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchBox() {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 18, color: AppColors.mutedForeground),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search rides and riders',
                hintStyle:
                    TextStyle(fontSize: 14, color: AppColors.mutedForeground),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 14),
            ),
          ),
          if (_query.isNotEmpty)
            IconButton(
              onPressed: _clear,
              tooltip: 'Clear search',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close,
                  size: 18, color: AppColors.mutedForeground),
            ),
        ],
      ),
    );
  }

  /// Popular rides, more as the rider scrolls.
  List<Widget> _popular() {
    final state = ref.watch(popularRidesProvider);
    final pages = state.value;
    final shown = pages?.items;
    return [
      Text('Popular rides', style: displayStyle(size: 18)),
      const SizedBox(height: 10),
      if (shown == null && state.isLoading)
        const RideListSkeleton()
      else if (shown == null)
        _message('Couldn\'t load rides. Pull down to retry.')
      else if (shown.isEmpty)
        _message('No public rides yet. Be the first to post one!')
      else ...[
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: RideCard(key: ValueKey(item.ride.id), item: item),
          ),
        if (pages!.loadingMore)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: RideCardSkeleton(),
          )
        else if (pages.hasMore)
          Center(
            child: TextButton(
                onPressed: () =>
                    ref.read(popularRidesProvider.notifier).loadMore(),
                child: const Text('Load more')),
          ),
      ],
    ];
  }

  List<Widget> _rideResults() {
    final search = ref.watch(rideSearchProvider(_searched));
    // Old results don't match a new search: placeholders until it's done.
    final rides = _query == _searched ? search.value : null;
    return [
      const LabelMono('Rides'),
      const SizedBox(height: 8),
      if (rides == null && (search.isLoading || _query != _searched))
        const RideListSkeleton()
      else if (rides == null)
        _message('Couldn\'t search rides. Pull down to retry.')
      else if (rides.isEmpty)
        _message('No rides match "${_query.trim()}".')
      else
        for (final item in rides)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: RideCard(key: ValueKey(item.ride.id), item: item),
          ),
    ];
  }

  List<Widget> _riderResults() {
    final search = ref.watch(riderSearchProvider(_searched));
    final riders = _query == _searched ? search.value : null;
    return [
      const LabelMono('Riders'),
      const SizedBox(height: 8),
      if (riders == null && (search.isLoading || _query != _searched))
        for (var i = 0; i < 4; i++) const PersonRowSkeleton()
      else if (riders == null)
        _message('Couldn\'t search riders. Pull down to retry.')
      else if (riders.isEmpty)
        _message('No riders match "${_query.trim()}".')
      else
        for (final rider in riders)
          _RiderRow(key: ValueKey(rider.id), rider: rider),
    ];
  }
}

Widget _message(String text) => AppCard(
      padding: const EdgeInsets.all(16),
      child: Text(text,
          style:
              const TextStyle(fontSize: 14, color: AppColors.mutedForeground)),
    );

/// Rides · Riders, under the search box.
class _FindToggle extends StatelessWidget {
  const _FindToggle({required this.find, required this.onChanged});

  final _Find find;
  final ValueChanged<_Find> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedPills(
        options: _Find.values,
        value: find,
        onChanged: onChanged,
        label: (f) =>
            switch (f) { _Find.rides => 'Rides', _Find.riders => 'Riders' },
        icon: (f) => switch (f) {
          _Find.rides => Icons.route_rounded,
          _Find.riders => Icons.person_rounded,
        },
      );
}

/// Top right of Discover: who's earned the most.
class _LeaderboardButton extends StatelessWidget {
  const _LeaderboardButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accent,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.fromLTRB(10, 7, 12, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emoji_events_rounded,
                  size: 16, color: AppColors.accentForeground),
              SizedBox(width: 5),
              Text('Leaderboard',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accentForeground)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Riders by distance ridden. Your own place sits on top on a soft orange
/// card; below it everyone from first down, the top three with gold,
/// silver and bronze medals.
class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  /// How many places the board lists.
  static const _shown = 50;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(leaderboardProvider);
    final all = state.value;
    final uid = ref.watch(currentUserIdProvider);
    // Most km first.
    final ranked = all ?? const <RiderStanding>[];
    final myIndex = ranked.indexWhere((s) => s.rider.id == uid);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(toolbarHeight: 44),
      body: RefreshIndicator(
        onRefresh: () => refreshAll(ref, [leaderboardProvider.future]),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
              20, 4, 20, MediaQuery.paddingOf(context).bottom + 16),
          children: [
            Text('Leaderboard', style: displayStyle(size: 34)),
            const SizedBox(height: 18),
            if (all != null && uid != null) ...[
              _MyStanding(
                rank: myIndex < 0 ? null : myIndex + 1,
                of: ranked.length,
                standing: myIndex < 0 ? null : ranked[myIndex],
              ),
              const SizedBox(height: 26),
            ],
            Text('Top riders · ${context.units.distanceUnit}',
                style: displayStyle(size: 17)),
            const SizedBox(height: 10),
            if (all == null)
              if (state.isLoading)
                for (var i = 0; i < 6; i++) const PersonRowSkeleton()
              else
                _message('Couldn\'t load the leaderboard. Pull down to retry.')
            else if (ranked.isEmpty)
              _message('No rides yet. Riders show up here as they ride.')
            else
              for (var i = 0; i < ranked.length && i < _shown; i++)
                _StandingRow(
                  key: ValueKey(ranked[i].rider.id),
                  rank: i + 1,
                  standing: ranked[i],
                  me: ranked[i].rider.id == uid,
                ),
          ],
        ),
      ),
    );
  }
}

/// Gold, silver and bronze for the top three.
const _medals = [Color(0xFFE0A526), Color(0xFFA3ACB8), Color(0xFFC27A45)];

/// A medal for places 1 to 3, else the place number.
class _Rank extends StatelessWidget {
  const _Rank(this.rank);

  final int rank;

  @override
  Widget build(BuildContext context) {
    if (rank <= _medals.length) {
      return Icon(Icons.military_tech_rounded,
          size: 28, color: _medals[rank - 1], semanticLabel: 'Place $rank');
    }
    return Text('$rank',
        textAlign: TextAlign.center,
        style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.mutedForeground,
            fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

/// The signed-in rider's own place: "#4 of 120", or how to get on the
/// board.
class _MyStanding extends ConsumerWidget {
  const _MyStanding({required this.rank, required this.of, this.standing});

  final int? rank;
  final int of;
  final RiderStanding? standing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = standing?.rider ?? ref.watch(myProfileProvider).value;
    final rank = this.rank;
    final handle = me?.username != null ? '@${me!.username}' : 'You';
    return GestureDetector(
      onTap: me == null ? null : () => openRiderProfile(context, me),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 18, 14),
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
        ),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('YOU',
                    style: labelMono(size: 9, color: AppColors.accentForeground)
                        .copyWith(
                            letterSpacing: 1.6, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                SizedBox(
                  height: 30,
                  child: Center(
                    child: rank == null
                        ? Text('–',
                            style: displayStyle(
                                size: 26, color: AppColors.accentForeground))
                        : rank <= _medals.length
                            ? _Rank(rank)
                            : Text('#$rank',
                                style: displayStyle(
                                    size: 26,
                                    color: AppColors.accentForeground)),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            RiderAvatar(
                initials: me?.initials ?? '?',
                photoUrl: me?.avatarUrl,
                size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(handle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text(
                    rank == null
                        ? 'Not ranked yet · ride to climb the board'
                        : 'Place $rank of $of',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.accentForeground),
                  ),
                ],
              ),
            ),
            if (standing != null)
              Text(context.units.fixed(standing!.totals.km, 0),
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: AppColors.accentForeground,
                      fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }
}

class _RiderRow extends StatelessWidget {
  const _RiderRow({super.key, required this.rider});

  final Profile rider;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => openRiderProfile(context, rider),
        behavior: HitTestBehavior.opaque,
        child: AppCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              RiderAvatar(
                  initials: rider.initials,
                  photoUrl: rider.avatarUrl,
                  size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameWithFlag(rider.shownName,
                        country: rider.country,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    if (rider.city?.isNotEmpty == true)
                      Text(rider.city!,
                          style: monoStyle(size: 11, tracking: 0)),
                  ],
                ),
              ),
              FollowButton(riderId: rider.id),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rider's place on the leaderboard: a medal for the top three, else
/// the number.
class _StandingRow extends StatelessWidget {
  const _StandingRow({
    super.key,
    required this.rank,
    required this.standing,
    required this.me,
  });

  final int rank;
  final RiderStanding standing;
  final bool me;

  @override
  Widget build(BuildContext context) {
    final rider = standing.rider;
    final handle = rider.shownName;
    final badges = standing.badges.length;
    final vehicle = standing.vehicle;
    return GestureDetector(
      onTap: () => openRiderProfile(context, rider),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 2, 0),
          child: Row(
            children: [
              SizedBox(width: 30, child: Center(child: _Rank(rank))),
              const SizedBox(width: 12),
              RiderAvatar(
                  initials: rider.initials,
                  photoUrl: rider.avatarUrl,
                  size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameWithFlag('$handle${me ? ' (you)' : ''}',
                        country: rider.country,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: me ? AppColors.accentForeground : null)),
                    Row(
                      children: [
                        if (vehicle != null) ...[
                          Icon(vehicle.icon,
                              size: 13, color: AppColors.mutedForeground),
                          const SizedBox(width: 5),
                        ],
                        Text('$badges ${badges == 1 ? 'badge' : 'badges'}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.mutedForeground)),
                      ],
                    ),
                  ],
                ),
              ),
              Text(context.units.fixed(standing.totals.km, 0),
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
        ),
      ),
    );
  }
}
