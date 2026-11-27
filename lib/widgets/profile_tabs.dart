import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/rider.dart';
import '../theme.dart';
import 'media_viewer.dart';
import 'ride_card.dart';
import 'skeleton.dart';
import 'ui.dart';

/// What a profile shows under the rider's header.
enum ProfileTab {
  activities('Activities', Icons.route_outlined),
  memories('Memories', Icons.photo_library_outlined),
  flags('Flags', Icons.flag_outlined),
  garage('Garage', Icons.two_wheeler_outlined);

  const ProfileTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The profile's tabs, pinned to the top as the profile scrolls.
class ProfileTabsHeader extends SliverPersistentHeaderDelegate {
  ProfileTabsHeader(
      {required this.tabs, required this.tab, required this.onChanged});

  final List<ProfileTab> tabs;
  final ProfileTab tab;
  final ValueChanged<ProfileTab> onChanged;

  double get _height => tabs.length > 3 ? 70 : 60;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(
              color: shrinkOffset > 0 || overlapsContent
                  ? AppColors.border
                  : Colors.transparent),
        ),
      ),
      child: ProfileTabBar(tabs: tabs, tab: tab, onChanged: onChanged),
    );
  }

  @override
  bool shouldRebuild(covariant ProfileTabsHeader old) =>
      old.tab != tab || old.onChanged != onChanged || old.tabs != tabs;
}

class ProfileTabBar extends StatelessWidget {
  const ProfileTabBar(
      {super.key,
      required this.tabs,
      required this.tab,
      required this.onChanged});

  final List<ProfileTab> tabs;
  final ProfileTab tab;
  final ValueChanged<ProfileTab> onChanged;

  @override
  Widget build(BuildContext context) {
    // Four don't fit side by side with their icons: icons go on top.
    final stacked = tabs.length > 3;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final t in tabs)
            Expanded(child: _segment(t, on: t == tab, stacked: stacked)),
        ],
      ),
    );
  }

  Widget _segment(ProfileTab t, {required bool on, required bool stacked}) {
    final icon = Icon(t.icon,
        size: stacked ? 18 : 16,
        color: on ? AppColors.primary : AppColors.mutedForeground);
    final label = Text(
      t.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: stacked ? 11.5 : 13,
          fontWeight: FontWeight.w600,
          color: on ? AppColors.foreground : AppColors.mutedForeground),
    );
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: () => onChanged(t),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: stacked ? 48 : 38,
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
          child: stacked
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [icon, const SizedBox(height: 2), label],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon,
                    const SizedBox(width: 6),
                    Flexible(child: label),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Rides as cards, a page at a time.
class RideListSliver extends StatelessWidget {
  const RideListSliver({
    super.key,
    required this.rides,
    required this.loading,
    required this.empty,
    this.error,
    this.loadingMore = false,
  });

  /// Null until loaded.
  final List<FeedItem>? rides;
  final bool loading;

  /// Shown when there are none.
  final String empty;

  /// Shown when they couldn't be loaded.
  final String? error;
  final bool loadingMore;

  @override
  Widget build(BuildContext context) {
    final rides = this.rides;
    if (rides == null) {
      return SliverToBoxAdapter(
        child: loading
            ? const RideListSkeleton()
            : TabMessage(error ?? 'Couldn\'t load rides. Pull down to retry.'),
      );
    }
    if (rides.isEmpty) {
      return SliverToBoxAdapter(
        child: TabMessage(empty, icon: Icons.route_outlined),
      );
    }
    return SliverList.builder(
      itemCount: rides.length + (loadingMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == rides.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final item = rides[i];
        return Padding(
          key: ValueKey(item.ride.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: RideCard(item: item, riderTappable: false),
        );
      },
    );
  }
}

/// A rider's memories: every photo and video from their rides (that this
/// rider may see), newest first, three to a row. Tap one to see them all.
class MemoriesSliver extends ConsumerWidget {
  const MemoriesSliver({super.key, required this.riderId, this.mine = false});

  final String riderId;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(riderMemoriesProvider(riderId));
    final pages = state.value;
    if (pages == null) {
      return SliverToBoxAdapter(
        child: state.isLoading
            ? const _GridSkeleton()
            : const TabMessage('Couldn\'t load memories. Pull down to retry.'),
      );
    }
    final media = pages.items;
    if (media.isEmpty) {
      return SliverToBoxAdapter(
        child: TabMessage(
          mine
              ? 'Add photos and videos when you finish a ride, or to any '
                  'ride\'s journal. They\'ll all be here.'
              : 'Photos and videos from their rides will show here.',
          icon: Icons.photo_library_outlined,
          title: 'No memories yet',
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: media.length,
          itemBuilder: (context, i) => _MemoryTile(
            key: ValueKey(media[i].id),
            media: media[i],
            onTap: () => openMediaViewer(context, media, i),
          ),
        ),
        if (pages.loadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MemoryTile extends StatelessWidget {
  const _MemoryTile({super.key, required this.media, required this.onTap});

  final RideMedia media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      image: true,
      label: [
        media.isVideo ? 'Video' : 'Photo',
        if (media.rideTitle != null) 'from ${media.rideTitle}',
      ].join(' '),
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: MediaThumb(media, iconSize: 22),
        ),
      ),
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [for (var i = 0; i < 6; i++) const SkeletonBox(radius: 8)],
      ),
    );
  }
}
