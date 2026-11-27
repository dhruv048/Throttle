import 'dart:math' as math;

import '../models/geo.dart';
import '../models/models.dart';

/// A ride's speed and elevation along its distance, for its charts: the
/// track cut into even stretches of road, each with how fast it was ridden
/// and how high it was.
///
/// Plotted against distance, not time, so stops (and auto-paused stretches)
/// take no room.
class RideProfile {
  const RideProfile({
    required this.km,
    required this.speedKmh,
    required this.elevM,
  });

  /// Where each stretch ends, from the start.
  final List<double> km;
  final List<double> speedKmh;

  /// Null when the track has no altitudes.
  final List<double>? elevM;

  double get totalKm => km.last;

  /// Gaps longer than this between fixes are stops, not riding.
  static const _gapSecs = 20;

  /// [track] as [stretches] stretches; null when there's too little of it,
  /// or it has no times.
  static RideProfile? of(List<TrackPoint> track, {int stretches = 120}) {
    if (track.length < 3 || track.any((p) => p.t == null)) return null;
    final cum = <double>[0];
    for (var i = 1; i < track.length; i++) {
      cum.add(cum.last + metresBetween(track[i - 1], track[i]));
    }
    final total = cum.last;
    if (total < 100) return null;
    final n = math.max(8, math.min(stretches, track.length ~/ 2));
    final width = total / n;

    final metres = List<double>.filled(n, 0);
    final secs = List<double>.filled(n, 0);
    final elevSum = List<double>.filled(n, 0);
    final elevCount = List<int>.filled(n, 0);
    for (var i = 1; i < track.length; i++) {
      final mid = (cum[i - 1] + cum[i]) / 2;
      final b = math.min(n - 1, mid ~/ width);
      final dt = track[i].t!.difference(track[i - 1].t!).inMilliseconds / 1000;
      if (dt > 0 && dt <= _gapSecs) {
        metres[b] += cum[i] - cum[i - 1];
        secs[b] += dt;
      }
      final e = track[i].elev;
      if (e != null && e.isFinite) {
        elevSum[b] += e;
        elevCount[b]++;
      }
    }

    // Each stretch's speed, a stretch with no riding time taking its
    // neighbour's; then smoothed a little so GPS jitter doesn't show.
    final raw = <double>[];
    for (var b = 0; b < n; b++) {
      raw.add(secs[b] > 0
          ? metres[b] / secs[b] * 3.6
          : (raw.isEmpty ? 0 : raw.last));
    }
    final speed = [
      for (var b = 0; b < n; b++)
        mean(raw.sublist(math.max(0, b - 1), math.min(n, b + 2))),
    ];

    List<double>? elev;
    if (elevCount.any((c) => c > 0)) {
      final known = <double?>[
        for (var b = 0; b < n; b++)
          elevCount[b] > 0 ? elevSum[b] / elevCount[b] : null,
      ];
      // Stretches without an altitude take the nearest one before (or, at
      // the start, after) them.
      final first = known.firstWhere((e) => e != null)!;
      var last = first;
      elev = [
        for (final e in known) last = e ?? last,
      ];
    }

    return RideProfile(
      km: [for (var b = 1; b <= n; b++) b * width / 1000],
      speedKmh: speed,
      elevM: elev,
    );
  }
}
