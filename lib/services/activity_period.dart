import '../format.dart';
import '../models/models.dart';

/// The time filters on the activity page.
enum ActivityPeriod {
  year('This Year'),
  month('This Month'),
  week('This Week'),
  all('All Time');

  const ActivityPeriod(this.label);
  final String label;
}

/// One point on the activity graph: a day, a month or a year.
class PeriodBucket {
  PeriodBucket(this.start, this.label, this.axisLabel);

  final DateTime start;

  /// "Mon 26 Oct", "October 2026", "2025".
  final String label;

  /// Under the graph: "Mon", "8", "Jan", "2025"; empty to leave it out.
  final String axisLabel;

  double km = 0;
  double climbM = 0;
  int secs = 0;
  int rides = 0;
}

/// The rider's rides in one [ActivityPeriod]: totals, and a point per day,
/// month or year for the graph.
class PeriodStats {
  PeriodStats._(this.period, this.buckets, this.current);

  final ActivityPeriod period;

  /// The whole period, oldest first (later days of this week included).
  final List<PeriodBucket> buckets;

  /// The bucket holding today; later ones haven't happened yet.
  final int current;

  int get rides => buckets.fold(0, (n, b) => n + b.rides);
  double get km => buckets.fold(0.0, (n, b) => n + b.km);
  double get climbM => buckets.fold(0.0, (n, b) => n + b.climbM);
  int get movingSecs => buckets.fold(0, (n, b) => n + b.secs);

  factory PeriodStats.compute(
    Iterable<RideRecord> rides,
    ActivityPeriod period, {
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final rideList = rides.where((r) => r.rodeAt != null).toList();
    final buckets = <PeriodBucket>[];
    var current = 0;

    switch (period) {
      case ActivityPeriod.week:
        final monday =
            DateTime(today.year, today.month, today.day - (today.weekday - 1));
        for (var i = 0; i < 7; i++) {
          final d = DateTime(monday.year, monday.month, monday.day + i);
          buckets.add(PeriodBucket(
              d,
              '${dayShort(i + 1)} ${d.day} ${monthShort(d.month)}',
              dayShort(i + 1)));
        }
        current = today.weekday - 1;
      case ActivityPeriod.month:
        final days = DateTime(today.year, today.month + 1, 0).day;
        for (var i = 1; i <= days; i++) {
          final d = DateTime(today.year, today.month, i);
          buckets.add(PeriodBucket(d, '$i ${monthNames[today.month - 1]}',
              i == 1 || i % 7 == 1 ? '$i' : ''));
        }
        current = today.day - 1;
      case ActivityPeriod.year:
        for (var m = 1; m <= 12; m++) {
          buckets.add(PeriodBucket(
              DateTime(today.year, m),
              '${monthNames[m - 1]} ${today.year}',
              m % 3 == 1 ? monthShort(m).toUpperCase() : ''));
        }
        current = today.month - 1;
      case ActivityPeriod.all:
        // From the first ride's month (or last month, so there's a line).
        var first = DateTime(today.year, today.month - 1);
        for (final r in rideList) {
          final at = r.rodeAt!.toLocal();
          if (at.isBefore(first)) first = DateTime(at.year, at.month);
        }
        final months =
            (today.year - first.year) * 12 + today.month - first.month + 1;
        if (months > 24) {
          for (var y = first.year; y <= today.year; y++) {
            buckets.add(PeriodBucket(DateTime(y), '$y', '$y'));
          }
        } else {
          // About five labels along the bottom.
          final every = (months / 5).ceil();
          for (var i = 0; i < months; i++) {
            final d = DateTime(first.year, first.month + i);
            buckets.add(PeriodBucket(
                d,
                '${monthNames[d.month - 1]} ${d.year}',
                (months - 1 - i) % every == 0
                    ? monthShort(d.month).toUpperCase()
                    : ''));
          }
        }
        current = buckets.length - 1;
    }

    // Each ride into the last bucket that starts at or before it.
    final end = switch (period) {
      ActivityPeriod.week => DateTime(buckets.last.start.year,
          buckets.last.start.month, buckets.last.start.day + 1),
      ActivityPeriod.month => DateTime(today.year, today.month + 1),
      ActivityPeriod.year => DateTime(today.year + 1),
      ActivityPeriod.all => DateTime(9999),
    };
    for (final r in rideList) {
      final at = r.rodeAt!.toLocal();
      if (at.isBefore(buckets.first.start) || !at.isBefore(end)) continue;
      final b = buckets.lastWhere((b) => !at.isBefore(b.start));
      b
        ..km += r.distanceKm
        ..climbM += r.elevationM
        ..secs += r.movingTimeSecs
        ..rides += 1;
    }
    return PeriodStats._(period, buckets, current);
  }
}
