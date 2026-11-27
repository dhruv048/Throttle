import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/geo.dart';
import '../models/models.dart';
import '../theme.dart';
import 'map_tiles.dart';

class TrackedRouteMap extends StatelessWidget {
  const TrackedRouteMap._({
    super.key,
    required this.points,
    this.height = 220,
    this.interactive = true,
    this.fitPadding,
    this.pins = const [],
    this.attribution = true,
    this.dark = false,
  });

  /// Map for a saved ride's track (downsampled for long rides).
  factory TrackedRouteMap.track(
    List<TrackPoint> track, {
    Key? key,
    double height = 220,
    bool interactive = true,
    EdgeInsets? fitPadding,
    List<Marker> pins = const [],
    bool attribution = true,
    bool dark = false,
  }) {
    final pts = [
      for (final p in downsampleTrack(track, 400)) LatLng(p.lat, p.lng),
    ];
    return TrackedRouteMap._(
      key: key,
      points: pts,
      height: height,
      interactive: interactive,
      fitPadding: fitPadding,
      pins: pins,
      attribution: attribution,
      dark: dark,
    );
  }

  final List<LatLng> points;
  final double height;

  /// False for previews inside scrolling lists, so the list keeps the drag.
  final bool interactive;

  /// Space to keep clear around the route when fitting the camera, e.g. to
  /// keep it out from under overlaid text.
  final EdgeInsets? fitPadding;

  /// Drawn over the route, e.g. where photos were taken.
  final List<Marker> pins;

  /// False when the caller shows the OpenStreetMap credit itself, e.g. a
  /// share card placing it clear of its text.
  final bool attribution;

  /// Night-coloured tiles.
  final bool dark;

  static const _interaction = InteractionOptions(
    flags: InteractiveFlag.pinchZoom |
        InteractiveFlag.doubleTapZoom |
        InteractiveFlag.scrollWheelZoom,
  );

  static const _static = InteractionOptions(flags: InteractiveFlag.none);

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return SizedBox(
        height: height,
        width: double.infinity,
        child: ColoredBox(
          color: AppColors.panel,
          child: Center(
            child: Text(
              'No GPS track recorded',
              style: monoStyle(size: 11, tracking: 0),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: FlutterMap(
        options: points.length == 1
            ? MapOptions(
                initialCenter: points.first,
                initialZoom: 16,
                interactionOptions: interactive ? _interaction : _static,
              )
            : MapOptions(
                initialCameraFit: CameraFit.coordinates(
                  coordinates: points,
                  padding: fitPadding ?? EdgeInsets.all(height < 160 ? 18 : 32),
                  maxZoom: 17,
                ),
                interactionOptions: interactive ? _interaction : _static,
              ),
        children: [
          MapTileLayer(dark: dark),
          if (points.length > 1)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: points,
                  color: AppColors.primary,
                  strokeWidth: 4,
                  borderColor: AppColors.card,
                  borderStrokeWidth: 3,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: points.first,
                width: 14,
                height: 14,
                child: const _Dot(color: AppColors.success),
              ),
              if (points.length > 1)
                Marker(
                  point: points.last,
                  width: 14,
                  height: 14,
                  child: const _Dot(color: AppColors.danger),
                ),
            ],
          ),
          if (pins.isNotEmpty) MarkerLayer(markers: pins),
          if (attribution) const OsmAttribution(),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
    );
  }
}
