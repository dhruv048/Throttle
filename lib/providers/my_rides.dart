import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/achievements.dart';
import '../services/activity_period.dart';
import '../services/flags_cache.dart';
import '../services/place_names.dart';
import 'core.dart';
import 'live.dart';
import 'rider.dart';
import 'rides.dart';

// The signed-in rider's own rides as a whole: the ones uploaded and the ones
// still on this phone, counted once each. Home, Activity, Profile and the
// recorder all see them through here.

/// What the rider's own rides load from: reloaded together (pull to
/// refresh) by every page that shows them.
final myRideSources = [
  myPendingRidesProvider.future,
  myRideHistoryProvider.future,
  myRidesProvider.future,
];

/// Rides on this phone that aren't among the uploaded [history] yet. A ride
/// can upload a moment before the phone's queue marks it synced; it counts
/// once, as uploaded.
List<PendingRide> notUploaded(
    Iterable<PendingRide> pending, Iterable<RideRecord> history) {
  final uploaded = history.map((r) => r.localId).whereType<String>().toSet();
  return [
    for (final p in pending)
      if (!uploaded.contains(p.localId)) p,
  ];
}

/// The signed-in rider's own rides, uploaded and still on this phone, summed
/// up.
class MyActivity {
  const MyActivity._(this.records, this.unsynced, this.error);

  /// Every ride, uploaded or not; null until the full history has loaded
  /// (never shown from partial data).
  final List<RideRecord>? records;

  /// Rides on this phone that aren't uploaded yet.
  final List<PendingRide> unsynced;

  /// What went wrong loading, if anything.
  final String? error;

  bool get loading => records == null && error == null;

  /// All-time totals (what badges are judged on); null until loaded.
  RiderTotals? get totals => records == null ? null : RiderTotals.of(records!);

  /// All-time time in the saddle.
  int get movingSecs =>
      records?.fold<int>(0, (sum, r) => sum + r.movingTimeSecs) ?? 0;

  /// The fastest the rider has ever gone; null until loaded.
  double? get topSpeedKmh => records?.fold<double>(
      0, (top, r) => r.maxSpeedKmh > top ? r.maxSpeedKmh : top);

  /// [period]'s totals and graph, as of now; null until loaded.
  PeriodStats? period(ActivityPeriod period) => records == null
      ? null
      : PeriodStats.compute(records!, period, now: DateTime.now());
}

final myActivityProvider = Provider<MyActivity>((ref) {
  final pendingState = ref.watch(myPendingRidesProvider);
  final historyState = ref.watch(myRideHistoryProvider);
  final history = historyState.value;
  final unsynced = notUploaded(
      pendingState.value ?? const [], history ?? const <RideRecord>[]);
  final records = history != null && pendingState.hasValue
      ? [...history, ...unsynced.map((p) => p.toRecord())]
      : null;
  final String? error;
  if (!historyState.hasError) {
    error = null;
  } else if (records == null) {
    error = 'Couldn\'t load your stats. Pull down to retry.';
  } else {
    error = 'Couldn\'t refresh — showing what loaded earlier.';
  }
  return MyActivity._(records, unsynced, error);
});

/// The signed-in rider as their rides show them: their profile, or just
/// their id until it loads (rides on this phone show even offline).
final meProvider = Provider<Profile>((ref) =>
    ref.watch(myProfileProvider).value ??
    Profile(id: ref.watch(currentUserIdProvider) ?? ''));

/// The rider's own rides as feed items: those still on this phone first
/// (they're the newest), then the uploaded ones loaded so far. Null while
/// the first page loads.
final myRideFeedProvider = Provider<List<FeedItem>?>((ref) {
  final pages = ref.watch(myRidesProvider).value;
  if (pages == null) return null;
  final me = ref.watch(meProvider);
  final bikes = ref.watch(myBikesProvider).value ?? const <BikeRecord>[];
  return [
    for (final p in ref.watch(myActivityProvider).unsynced)
      FeedItem.fromPending(p, me,
          bikeKind: creditedBike(bikes, id: p.bikeId, name: p.bikeName)?.kind ??
              VehicleKind.bike),
    ...pages.items,
  ];
});

/// The flags the rider's rides planted: uploaded rides', and those of rides
/// still on this phone. Null while they load.
///
/// The uploaded ones are kept on the phone ([FlagsCache]), so Home's globe
/// needn't wait for the server; new ones fly in when they arrive. Rides from
/// before places were named get theirs once a session.
final myFlagsProvider = Provider<List<RideFlag>?>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  ref.listen(riderFlagsProvider(uid), (_, next) {
    final fresh = next.value;
    if (fresh == null) return;
    unawaited(FlagsCache.write(uid, fresh));
    ref.read(placeBackfillProvider.notifier).run(fresh);
  }, fireImmediately: true);

  final server = ref.watch(riderFlagsProvider(uid));
  var uploaded = server.value;
  if (uploaded == null && !server.hasError) {
    uploaded = ref.watch(_keptFlagsProvider(uid)).value;
  }
  if (uploaded == null && server.hasError) {
    // Flags not set up on the server yet: from the rides themselves.
    uploaded = (ref.watch(myRidesProvider).value?.items ?? const <FeedItem>[])
        .map(RideFlag.ofItem)
        .whereType<RideFlag>()
        .toList();
  }
  if (uploaded == null) return null;
  final known = uploaded.map((f) => f.localId).whereType<String>().toSet();
  final onPhone = [
    for (final p
        in ref.watch(myPendingRidesProvider).value ?? const <PendingRide>[])
      if (!known.contains(p.localId))
        RideFlag.fromRecord(p.toRecord(), pending: true),
  ].whereType<RideFlag>();
  return [...onPhone, ...uploaded];
});

final _keptFlagsProvider = FutureProvider.family<List<RideFlag>?, String>(
    (ref, uid) => FlagsCache.read(uid));

/// Names the places the rider's older rides reached (from before places were
/// named), once per session; a ride still called what the app called it is
/// renamed after the place.
final placeBackfillProvider =
    NotifierProvider<PlaceBackfill, void>(PlaceBackfill.new);

class PlaceBackfill extends Notifier<void> {
  bool _started = false;

  @override
  void build() {
    ref.watch(currentUserIdProvider);
    _started = false;
  }

  void run(List<RideFlag> flags) {
    if (_started || !flags.any((f) => f.place == null)) return;
    _started = true;
    unawaited(_name(flags));
  }

  Future<void> _name(List<RideFlag> flags) async {
    final rides = ref.read(rideRepositoryProvider);
    final named = await nameReachedPlaces(
      ref.read(placeNamesProvider),
      flags,
      (id, place) {
        final flag = flags.firstWhere((f) => f.rideId == id);
        return rides.setPlaces(id,
            endPlace: place,
            title: PendingRide.isAutoTitle(flag.title)
                ? PendingRide.placeTitle(place)
                : null);
      },
    );
    if (named > 0 && ref.mounted) ref.read(dataChangesProvider).rides();
  }
}
