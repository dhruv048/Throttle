import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../models/models.dart';
import '../providers/live.dart';
import '../routes.dart';
import '../theme.dart';
import 'country_flag.dart';
import 'fire.dart';
import 'ride_stats.dart';
import 'rider_avatar.dart';
import 'capture.dart';
import 'throttle_mark.dart';
import 'tracked_route_map.dart';
import 'ui.dart';
import 'visibility_picker.dart';

/// A ride in a list: the rider, the ride's name and places, its map, its
/// numbers, then fires and sharing. Its fire and comment counts stay live:
/// the same ride can be on several screens at once, and they all keep in
/// step.
class RideCard extends ConsumerStatefulWidget {
  const RideCard({super.key, required this.item, this.riderTappable = true});

  final FeedItem item;

  /// Tapping the rider opens their profile (not when it's already open).
  final bool riderTappable;

  @override
  ConsumerState<RideCard> createState() => _RideCardState();
}

class _RideCardState extends ConsumerState<RideCard> {
  /// Everything above the fire row: what's shared as a picture.
  final _content = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final png = await _cardPicture();
      if (!mounted) return;
      await shareRideImage(png, text: 'Check out this ride', origin: context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t share this ride')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// The card as it looks on screen (its map included), on a card of its
  /// own with the Throttle logo under it.
  Future<Uint8List> _cardPicture() async {
    const ratio = 3.0;
    final boundary =
        _content.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final size = boundary.size;
    final shot = await boundary.toImage(pixelRatio: ratio);
    try {
      if (!mounted) throw StateError('Card no longer on screen');
      final picture = await captureOffscreen(
        context,
        width: size.width + 40,
        pixelRatio: ratio,
        builder: (key) => RepaintBoundary(
          key: key,
          child: _BrandedCard(
            shot: shot,
            size: size,
            // Unless the card shows its own icon up there (the rider's
            // own private or unsynced ride).
            logoOnCard: !widget.item.pending &&
                widget.item.ride.visibility == RideVisibility.public,
          ),
        ),
        capture: (key) async {
          await ThrottleMark.precache(context);
          await WidgetsBinding.instance.endOfFrame;
          return (key.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: ratio);
        },
      );
      try {
        return await encodePng(picture);
      } finally {
        picture.dispose();
      }
    } finally {
      shot.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = watchLiveRide(ref, widget.item);
    final r = item.ride;
    final rider = item.rider;
    final when = r.rodeAt;
    final subtitle = [
      if (when != null) timeAgo(when),
      if (item.bikeName != null && item.bikeName!.isNotEmpty) item.bikeName!,
    ].join(' · ');
    final where = placesLine(r.startPlace, r.endPlace);
    return GestureDetector(
      onTap: () => openRide(context, item),
      behavior: HitTestBehavior.opaque,
      child: AppCard(
        clip: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RepaintBoundary(
              key: _content,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            // The card itself opens the ride.
                            onTap: widget.riderTappable && !item.pending
                                ? () => openRiderProfile(context, rider)
                                : null,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              children: [
                                RiderAvatar(
                                    initials: rider.initials,
                                    photoUrl: rider.avatarUrl),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      NameWithFlag(
                                          flagSize: 20,
                                          rider.shownName,
                                          country: rider.country,
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                      Text(subtitle,
                                          style:
                                              monoStyle(size: 11, tracking: 0)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (item.pending)
                          const LabelMono('Waiting to sync',
                              color: AppColors.primary)
                        else if (r.visibility != RideVisibility.public)
                          Icon(
                            visibilityIcon(r.visibility),
                            size: 14,
                            color: AppColors.mutedForeground,
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.title, style: displayStyle(size: 18)),
                        if (where != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.flag_rounded,
                                    size: 14, color: AppColors.primary),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(where,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          color: AppColors.mutedForeground)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  // The card handles taps; the map is a static preview.
                  IgnorePointer(
                    child: TrackedRouteMap.track(item.points,
                        height: 170, interactive: false),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                    child: RideStatsGrid(
                      distanceKm: r.distanceKm,
                      maxSpeedKmh: r.maxSpeedKmh,
                      movingTimeSecs: r.movingTimeSecs,
                      elevationM: r.elevationM,
                      avgSpeedKmh: r.avgSpeedKmh,
                      compact: true,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  FireButton(item: item),
                  // Comments are hidden until they can be read and written.
                  const Spacer(),
                  IconButton(
                    tooltip: 'Share',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      fixedSize: const Size(40, 40),
                    ),
                    onPressed: _sharing ? null : _share,
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.mutedForeground),
                          )
                        : const Icon(Icons.ios_share,
                            size: 18, color: AppColors.foreground),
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

/// A captured ride card on a card of its own, with the Throttle logo in
/// its top right corner, across from the rider (or under it, when
/// [logoOnCard] is false): what's shared from a list.
class _BrandedCard extends StatelessWidget {
  const _BrandedCard(
      {required this.shot, required this.size, this.logoOnCard = true});

  final ui.Image shot;
  final Size size;
  final bool logoOnCard;

  @override
  Widget build(BuildContext context) {
    const logo = ThrottleMark(size: 16, color: ThrottleMark.ink);
    return ColoredBox(
      color: AppColors.background,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, logoOnCard ? 20 : 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    RawImage(
                      image: shot,
                      width: size.width,
                      height: size.height,
                      fit: BoxFit.fill,
                    ),
                    if (logoOnCard)
                      // Level with the rider's row (16 down, 36 tall).
                      const Positioned(
                        top: 16,
                        right: 16,
                        height: 36,
                        child: Align(
                            alignment: Alignment.centerRight, child: logo),
                      ),
                  ],
                ),
              ),
            ),
            if (!logoOnCard) ...[
              const SizedBox(height: 16),
              const ThrottleMark(size: 18, color: ThrottleMark.ink),
            ],
          ],
        ),
      ),
    );
  }
}
