import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../format.dart';
import '../../models/models.dart';
import '../../providers/rides.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../units.dart';
import '../map_tiles.dart';
import '../skeleton.dart';
import '../ui.dart';
import 'ride_flag.dart';

/// A rider's flags on a map: one where each ride reached furthest.
class FlagsSliver extends ConsumerWidget {
  const FlagsSliver({
    super.key,
    required this.riderId,
    this.mine = false,
  });

  final String riderId;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(riderFlagsProvider(riderId));
    final loaded = state.value;
    final Widget child;
    if (loaded == null && state.isLoading) {
      child = const Shimmer(child: SkeletonBox(height: 380, radius: 16));
    } else if (loaded == null) {
      child = const TabMessage('Couldn\'t load flags. Pull down to retry.');
    } else {
      child = loaded.isEmpty
          ? TabMessage(
              mine
                  ? 'Every ride plants a flag at the furthest point you '
                      'reach. Finish a ride to plant your first.'
                  : 'Every ride plants a flag at the furthest point it '
                      'reached. Theirs will show here.',
              icon: Icons.flag_outlined,
              title: 'No flags yet',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppCard(
                  child: FlagsMap(
                    flags: loaded,
                    height: 380,
                    expandable: true,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Each flag marks the furthest point a ride reached. Tap '
                  'one to see the ride.',
                  style: monoStyle(size: 11, tracking: 0),
                ),
              ],
            );
    }
    return SliverToBoxAdapter(child: child);
  }
}

/// A map of flags to pick from: the picked one stands on top of the rest,
/// with its ride's card along the bottom, to open the ride.
mixin FlagPicking<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  RideFlag? picked;
  bool _opening = false;

  void pick(RideFlag? flag) => setState(() => picked = flag);

  /// [flags]' markers, the picked one drawn last (on top). [unpicked] draws
  /// the others; plain flags by default.
  List<Marker> flagMarkers(List<RideFlag> flags,
      {Marker Function(RideFlag flag, int i, Marker plain)? unpicked}) {
    final picked = this.picked;
    return [
      for (var i = 0; i < flags.length; i++)
        if (flags[i] != picked)
          () {
            final f = flags[i];
            final plain = flagMarker((lat: f.lat, lng: f.lng),
                key: ValueKey(f.rideId), onTap: () => pick(f));
            return unpicked?.call(f, i, plain) ?? plain;
          }(),
      if (picked != null)
        flagMarker((lat: picked.lat, lng: picked.lng),
            key: ValueKey(picked.rideId), selected: true),
    ];
  }

  /// The picked flag's ride, to open; nothing while none is picked.
  Widget pickedCard() {
    final picked = this.picked;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: picked == null
          ? const SizedBox.shrink()
          : FlagCard(
              key: ValueKey(picked.rideId),
              flag: picked,
              opening: _opening,
              onOpen: () => _open(picked),
            ),
    );
  }

  Future<void> _open(RideFlag flag) async {
    setState(() => _opening = true);
    await openFlagRide(context, ref, flag);
    if (mounted) setState(() => _opening = false);
  }

  /// Opens [flags] on a map of their own.
  Widget fullScreenButton(List<RideFlag> flags) => Material(
        color: Colors.white,
        elevation: 2,
        shadowColor: Colors.black26,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: 'Full screen',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.open_in_full,
              size: 18, color: AppColors.foreground),
          onPressed: () => openFlagsMap(context, flags),
        ),
      );
}

/// Flags on a map; tap one for its ride.
class FlagsMap extends ConsumerStatefulWidget {
  const FlagsMap({
    super.key,
    required this.flags,
    this.height,
    this.expandable = false,
    this.fullScreen = false,
  });

  final List<RideFlag> flags;

  /// Null fills the space it's given.
  final double? height;

  /// Shows a button to open it full screen.
  final bool expandable;

  /// Dragging pans the map; otherwise (inside a scrolling page) it takes
  /// two fingers, so one still scrolls the page.
  final bool fullScreen;

  @override
  ConsumerState<FlagsMap> createState() => _FlagsMapState();
}

class _FlagsMapState extends ConsumerState<FlagsMap> with FlagPicking {
  @override
  Widget build(BuildContext context) {
    final flags = widget.flags;
    final points = [for (final f in flags) LatLng(f.lat, f.lng)];
    final map = FlutterMap(
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: 12,
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(
                coordinates: points,
                padding: const EdgeInsets.fromLTRB(40, 70, 40, 40),
                maxZoom: 13,
              )
            : null,
        interactionOptions: InteractionOptions(
          flags: widget.fullScreen ? MapGestures.free : MapGestures.inPage,
        ),
        onTap: (_, __) => pick(null),
      ),
      children: [
        const MapTileLayer(),
        MarkerLayer(markers: flagMarkers(flags)),
        const OsmAttribution(),
      ],
    );
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          Positioned.fill(child: map),
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              decoration: BoxDecoration(
                color: AppColors.foreground.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.flag_rounded,
                      size: 15, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    '${formatNumber(flags.length)} '
                    '${flags.length == 1 ? 'FLAG' : 'FLAGS'}',
                    style: labelMono(size: 11, color: Colors.white)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          if (widget.expandable)
            Positioned(top: 8, right: 8, child: fullScreenButton(flags)),
          Positioned(left: 12, right: 12, bottom: 22, child: pickedCard()),
        ],
      ),
    );
  }
}

/// The ride behind a flag: where it reached, what it's called, when, how
/// far.
class FlagCard extends StatelessWidget {
  const FlagCard({
    super.key,
    required this.flag,
    required this.opening,
    required this.onOpen,
  });

  final RideFlag flag;
  final bool opening;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final when = flag.rodeAt?.toLocal();
    return Material(
      color: AppColors.card,
      elevation: 4,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: opening ? null : onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              const PlantedFlag(size: 30),
              const SizedBox(width: 10),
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
                        if (when != null) formatRideDate(when),
                        context.units.shortText(flag.distanceKm),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(size: 11, tracking: 0),
                    ),
                  ],
                ),
              ),
              opening
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('View ride',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary)),
                          Icon(Icons.chevron_right,
                              size: 18, color: AppColors.primary),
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
