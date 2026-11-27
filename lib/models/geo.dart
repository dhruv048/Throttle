import 'dart:math' as math;

import 'models.dart';

// Distances and shapes on the Earth, for GPS tracks.

/// The great-circle distance between two positions, in metres.
double haversineM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double toR(double d) => d * math.pi / 180;
  final dLat = toR(lat2 - lat1);
  final dLon = toR(lon2 - lon1);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(toR(lat1)) *
          math.cos(toR(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h)));
}

/// At most [max] of [track]'s points, evenly spaced, always keeping the last.
List<T> downsampleTrack<T>(List<T> track, int max) {
  if (track.isEmpty) return track;
  final step = (track.length / max).ceil().clamp(1, track.length);
  return [
    for (var i = 0; i < track.length; i += step) track[i],
    if ((track.length - 1) % step != 0) track.last,
  ];
}

/// Speed along each of [track]'s segments in km/h, smoothed over a few
/// segments so GPS jitter doesn't show. Null when the track has no times.
List<double>? trackSpeedsKmh(List<TrackPoint> track) {
  if (track.length < 2 || track.any((p) => p.t == null)) return null;
  final raw = <double>[];
  for (var i = 1; i < track.length; i++) {
    final secs = track[i].t!.difference(track[i - 1].t!).inMilliseconds / 1000;
    raw.add(secs <= 0 ? 0 : metresBetween(track[i - 1], track[i]) / secs * 3.6);
  }
  const half = 2;
  return [
    for (var i = 0; i < raw.length; i++)
      mean(raw.sublist(
          math.max(0, i - half), math.min(raw.length, i + half + 1))),
  ];
}

double mean(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;

/// How far apart two track points are, in metres.
double metresBetween(TrackPoint a, TrackPoint b) =>
    haversineM(a.lat, a.lng, b.lat, b.lng);
