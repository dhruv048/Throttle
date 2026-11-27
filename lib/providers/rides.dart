import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/achievements.dart';
import '../services/data_changes.dart';
import '../services/kept_rows.dart';
import 'core.dart';
import 'live.dart';
import 'pages.dart';

/// A list of rides that drops any deleted (anywhere) while it's shown.
mixin _DropsDeleted on PagedNotifier<FeedItem> {
  void dropDeleted() => ref.listen(deletedRidesProvider, (_, deleted) {
        final pages = state.value;
        if (pages == null ||
            !pages.items.any((f) => deleted.contains(f.ride.id))) {
          return;
        }
        state = AsyncData(Pages(
          [
            for (final f in pages.items)
              if (!deleted.contains(f.ride.id)) f,
          ],
          hasMore: pages.hasMore,
          loadingMore: pages.loadingMore,
        ));
      });
}

/// Discover's popular rides (other riders' public rides, by kudos and
/// how recent), a page at a time.
final popularRidesProvider =
    AsyncNotifierProvider<PopularRides, Pages<FeedItem>>(PopularRides.new);

class PopularRides extends PagedNotifier<FeedItem> with _DropsDeleted {
  @override
  int get pageSize => 10;

  /// Discover is a taste, not an archive.
  @override
  int get maxItems => 200;

  @override
  Object keyOf(FeedItem item) => item.ride.id;

  @override
  void watchSources() {
    ref.watch(currentUserIdProvider);
    dropDeleted();
  }

  @override
  Future<List<FeedItem>> fetch({required int offset, required int limit}) => ref
      .read(rideRepositoryProvider)
      .popularPage(offset: offset, limit: limit);
}

/// Rides matching a search by title or place; searched again if one is
/// deleted meanwhile.
final rideSearchProvider = FutureProvider.autoDispose
    .family<List<FeedItem>, String>((ref, query) async {
  ref.watch(currentUserIdProvider);
  final found = await ref.watch(rideRepositoryProvider).search(query);
  final deleted = ref.read(deletedRidesProvider);
  ref.listen(deletedRidesProvider, (_, __) => ref.invalidateSelf());
  return [
    for (final f in found)
      if (!deleted.contains(f.ride.id)) f,
  ];
});

/// Rides saved on this phone for the signed-in rider that haven't uploaded.
/// Always available, even offline.
final myPendingRidesProvider = FutureProvider<List<PendingRide>>((ref) {
  ref.watch(currentUserIdProvider);
  ref.watch(ridesRevisionProvider);
  return ref.watch(rideRepositoryProvider).myPendingRides();
});

/// Every ride the signed-in rider has uploaded (lightweight rows), for
/// totals. When one of them is deleted elsewhere (another device), the
/// rider's own lists and totals reload.
///
/// The first load each app run shows the copy kept on the phone at once
/// (and offline), then the server's.
final myRideHistoryProvider =
    AsyncNotifierProvider<MyRideHistory, List<RideRecord>>(MyRideHistory.new);

class MyRideHistory extends AsyncNotifier<List<RideRecord>> {
  @override
  Future<List<RideRecord>> build() async {
    final uid = ref.watch(currentUserIdProvider);
    ref.watch(ridesRevisionProvider);
    final rides = ref.watch(rideRepositoryProvider);
    ref.listen(deletedRidesProvider, (_, deleted) {
      final ids = {for (final r in state.value ?? const <RideRecord>[]) r.id};
      if (deleted.any(ids.contains)) ref.read(dataChangesProvider).rides();
    });
    return keptFirst(
      key: 'history:$uid',
      kept: rides.keptRideHistory,
      fresh: rides.myRideHistory,
      stillShowing: (copy) => ref.mounted && identical(state.value, copy),
      onFresh: (value) => state = AsyncData(value),
    );
  }
}

/// The signed-in rider's own uploaded rides, newest first, a page at a time.
final myRidesProvider =
    AsyncNotifierProvider<MyRides, Pages<FeedItem>>(MyRides.new);

class MyRides extends PagedNotifier<FeedItem> with _DropsDeleted {
  @override
  int get pageSize => 20;

  @override
  Object keyOf(FeedItem item) => item.ride.id;

  @override
  void watchSources() {
    ref.watch(currentUserIdProvider);
    ref.watch(ridesRevisionProvider);
    dropDeleted();
  }

  @override
  Future<List<FeedItem>> fetch({required int offset, required int limit}) =>
      ref.read(rideRepositoryProvider).myRides(offset: offset, limit: limit);

  @override
  String? get keptKey => 'my_rides:${ref.read(currentUserIdProvider)}';

  @override
  Future<List<FeedItem>?> keptFirstPage() =>
      ref.read(rideRepositoryProvider).keptMyRides();
}

/// A rider's rides that the signed-in rider may see, newest first, a page at
/// a time: more show once they follow the rider (followers-only rides).
final riderRidesProvider = AsyncNotifierProvider.autoDispose
    .family<RiderRides, Pages<FeedItem>, String>(RiderRides.new);

class RiderRides extends PagedNotifier<FeedItem> with _DropsDeleted {
  RiderRides(this.riderId);

  final String riderId;

  @override
  int get pageSize => 20;

  @override
  Object keyOf(FeedItem item) => item.ride.id;

  @override
  void watchSources() {
    ref.watch(currentUserIdProvider);
    ref.watch(ridesRevisionProvider);
    ref.watch(followsRevisionProvider);
    dropDeleted();
  }

  @override
  Future<List<FeedItem>> fetch({required int offset, required int limit}) => ref
      .read(rideRepositoryProvider)
      .ridesForUser(riderId, offset: offset, limit: limit);
}

/// A rider's rides the signed-in rider may see: how many, total km and
/// top speed.
final riderStatsProvider = FutureProvider.autoDispose
    .family<({int rides, double km, double topKmh}), String>((ref, riderId) {
  ref.watch(currentUserIdProvider);
  ref.watch(ridesRevisionProvider);
  ref.watch(followsRevisionProvider);
  return ref.watch(rideRepositoryProvider).statsForUser(riderId);
});

/// An uploaded ride's full GPS track (lists only load a preview of it).
final rideTrackProvider =
    FutureProvider.autoDispose.family<List<TrackPoint>, String>((ref, rideId) {
  ref.watch(currentUserIdProvider);
  return ref.watch(rideRepositoryProvider).trackForRide(rideId);
});

/// Riders and what they've achieved (totals of the rides this rider may
/// see), for Discover.
final leaderboardProvider = FutureProvider<List<RiderStanding>>((ref) {
  ref.watch(currentUserIdProvider);
  ref.watch(ridesRevisionProvider);
  ref.watch(followsRevisionProvider);
  return ref.watch(rideRepositoryProvider).leaderboard();
});

/// The flags a rider's rides planted, of the rides the signed-in rider may
/// see, newest first.
final riderFlagsProvider =
    FutureProvider.autoDispose.family<List<RideFlag>, String>((ref, riderId) {
  ref.watch(currentUserIdProvider);
  ref.watch(ridesRevisionProvider);
  ref.watch(followsRevisionProvider);
  return ref.watch(rideRepositoryProvider).flagsForUser(riderId);
});

/// This rider's kudos on rides: shown on every card at once (through
/// [rideCountersProvider]), undone if the server refuses.
final kudosProvider = NotifierProvider<Kudos, void>(Kudos.new);

class Kudos extends Notifier<void> {
  final _busy = <String>{};

  @override
  void build() {
    ref.watch(currentUserIdProvider);
    _busy.clear();
  }

  /// Gives (or takes back) kudos on [item], as it's currently shown.
  Future<void> toggle(FeedItem item) async {
    final id = item.ride.id;
    if (item.pending || !_busy.add(id)) return;
    final counters = ref.read(rideCountersProvider.notifier);
    final before = ref.read(rideCountersProvider)[id];
    final liked = !item.likedByMe;
    counters.apply(RideUpdate(
      id: id,
      likedByMe: liked,
      kudosCount: item.ride.kudosCount + (liked ? 1 : -1),
    ));
    try {
      final rides = ref.read(rideRepositoryProvider);
      liked ? await rides.giveKudos(id) : await rides.removeKudos(id);
    } catch (_) {
      if (ref.mounted) counters.restore(id, before);
    } finally {
      _busy.remove(id);
    }
  }
}
