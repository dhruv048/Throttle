import 'package:flutter/material.dart';

import '../format.dart';
import '../theme.dart';
import '../units.dart';
import 'skeleton.dart';
import 'ui.dart';

/// A rider's rides, distance and top speed, all-time, in one card; each
/// shimmers until it's known. The same on every profile.
class RiderStatsCard extends StatelessWidget {
  const RiderStatsCard({
    super.key,
    required this.rides,
    required this.km,
    required this.topKmh,
    required this.units,
  });

  final int? rides;
  final double? km;
  final double? topKmh;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final km = this.km, top = topKmh;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      child: Row(
        children: [
          _col(rides == null ? null : formatNumber(rides!), 'rides'),
          _col(km == null ? null : units.total(km), units.distanceUnit),
          _col(top == null ? null : '${units.speed(top).round()}',
              'top ${units.speedUnit}',
              hot: true),
        ],
      ),
    );
  }

  Widget _col(String? value, String label, {bool hot = false}) {
    return Expanded(
      child: Column(
        children: [
          value == null
              ? const Shimmer(child: SkeletonBox(width: 40, height: 28))
              : Text(value,
                  style: displayStyle(
                      size: 28,
                      weight: FontWeight.w800,
                      color: hot
                          ? AppColors.accentForeground
                          : AppColors.foreground)),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.mutedForeground)),
        ],
      ),
    );
  }
}
