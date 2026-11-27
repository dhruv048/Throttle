import 'package:flutter/material.dart';

import '../format.dart';
import '../theme.dart';
import '../units.dart';
import 'ui.dart';

/// A ride's numbers, laid out the same everywhere (after a ride, on its
/// page and on its card): distance and top speed large, then time,
/// elevation and average speed.
class RideStatsGrid extends StatelessWidget {
  const RideStatsGrid({
    super.key,
    required this.distanceKm,
    required this.maxSpeedKmh,
    required this.movingTimeSecs,
    required this.elevationM,
    required this.avgSpeedKmh,
    this.compact = false,
  });

  final double distanceKm;
  final double maxSpeedKmh;
  final int movingTimeSecs;
  final double elevationM;
  final double avgSpeedKmh;

  /// Smaller, for a ride's card in a list.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final units = context.units;
    final big = compact ? 26.0 : 34.0;
    final small = compact ? 18.0 : 24.0;
    return Column(
      children: [
        _StatRow([
          _Stat(
              value: units.fixed(distanceKm, 2),
              unit: units.distanceUnit,
              label: 'distance',
              valueSize: big),
          _Stat(
              value: '${units.speed(maxSpeedKmh).round()}',
              unit: units.speedUnit,
              label: 'top speed',
              valueSize: big),
        ]),
        SizedBox(height: compact ? 14 : 20),
        _StatRow([
          _Stat(
              value: '${durationMinutes(movingTimeSecs)}',
              unit: 'min',
              label: 'time',
              valueSize: small),
          _Stat(
              value: formatNumber(elevationM.round()),
              unit: 'm',
              label: 'elevation gain',
              valueSize: small),
          _Stat(
              value: '${units.speed(avgSpeedKmh).round()}',
              unit: units.speedUnit,
              label: 'avg speed',
              valueSize: small),
        ]),
      ],
    );
  }
}

/// A number over its label, its unit after it, smaller; shrinks rather than
/// cuts off when its cell is narrow.
class _Stat extends StatelessWidget {
  const _Stat(
      {required this.value,
      required this.label,
      required this.unit,
      required this.valueSize});

  final String value;
  final String label;
  final String unit;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: value, style: displayStyle(size: valueSize)),
              TextSpan(
                text: ' $unit',
                style: displayStyle(
                    size: valueSize * 0.55, color: AppColors.mutedForeground),
              ),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          LabelMono(label),
        ],
      ),
    );
  }
}

/// [stats] side by side, each centred in an equal share of the width, with
/// hairlines between them.
class _StatRow extends StatelessWidget {
  const _StatRow(this.stats);

  final List<Widget> stats;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0)
              const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  indent: 4,
                  endIndent: 4,
                  color: AppColors.border),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(child: stats[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
