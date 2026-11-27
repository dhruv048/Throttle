import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../models/models.dart';
import '../services/kept_rows.dart';
import '../usernames.dart';
import 'core.dart';
import 'live.dart';
import 'pages.dart';

/// The signed-in rider's profile: null when signed out, or if it couldn't be
/// found.
final myProfileProvider =
    AsyncNotifierProvider<MyProfile, Profile?>(MyProfile.new);

class MyProfile extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return null;
    final profiles = ref.watch(profileRepositoryProvider);
    return keptFirst<Profile?>(
      key: 'profile:$uid',
      kept: () => profiles.keptById(uid),
      fresh: () async {
        // A new account's profile row is made by a trigger just after
        // sign-up.
        for (var i = 0;; i++) {
          final profile = await profiles.getById(uid);
          if (profile != null || i == 7) return profile;
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (!ref.mounted) return null;
        }
      },
      stillShowing: (copy) => ref.mounted && identical(state.value, copy),
      onFresh: (value) {
        if (value != null) state = AsyncData(value);
      },
    );
  }

  /// The profile as onboarding saved it.
  void set(Profile profile) => state = AsyncData(profile);

  String get _uid {
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  /// Sets the rider's country (once).
  Future<Profile> edit({String? country}) async {
    final profile =
        await ref.read(profileRepositoryProvider).update(_uid, country: country);
    if (ref.mounted) set(profile);
    return profile;
  }

  /// Makes [photo] the rider's profile picture, or with null, goes back to
  /// their initials.
  Future<Profile> setAvatar(XFile? photo) async {
    final current = state.value ?? await future;
    if (current == null) throw StateError('Not signed in');
    final profiles = ref.read(profileRepositoryProvider);
    final profile = photo == null
        ? await profiles.removeAvatar(current)
        : await profiles.setAvatar(current, photo);
    if (ref.mounted) set(profile);
    return profile;
  }

  /// Makes [username] the rider's. Throws [UsernameUnavailableException]
  /// if someone got there first (and it's looked up again, so the field
  /// says so).
  Future<Profile> claimUsername(String username) async {
    try {
      final profile =
          await ref.read(profileRepositoryProvider).setUsername(_uid, username);
      if (ref.mounted) set(profile);
      return profile;
    } on UsernameUnavailableException {
      ref.invalidate(usernameStatusProvider(username));
      rethrow;
    }
  }
}

/// Whether a username can be had by the signed-in rider. Looked up as they
/// type, so each name is dropped once it's off screen.
final usernameStatusProvider =
    FutureProvider.autoDispose.family<UsernameStatus, String>((ref, username) {
  final uid = ref.watch(currentUserIdProvider);
  return ref
      .watch(profileRepositoryProvider)
      .usernameStatus(username, userId: uid);
});

/// The username the signed-in rider reserved when they pre-registered on
/// the landing site, while it's still theirs; null if none. Looked up again
/// when they change username (moving off it gives it up).
final myReservedUsernameProvider = FutureProvider.autoDispose<String?>((ref) {
  ref.watch(currentUserIdProvider);
  ref.watch(myProfileProvider.select((p) => p.value?.username));
  return ref.watch(profileRepositoryProvider).myReservedUsername();
});

/// The signed-in rider's bikes, primary first. Rides still on this phone
/// count toward their bike's km straight away; the server credits them once
/// they upload.
final myBikesProvider =
    AsyncNotifierProvider<MyBikes, List<BikeRecord>>(MyBikes.new);

/// The first load each app run shows the bikes kept on the phone at once
/// (and offline), then the server's.
class MyBikes extends AsyncNotifier<List<BikeRecord>> {
  @override
  Future<List<BikeRecord>> build() async {
    ref.watch(bikesRevisionProvider);
    ref.watch(ridesRevisionProvider);
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return const [];
    final bikes = ref.watch(bikeRepositoryProvider);
    final rides = ref.watch(rideRepositoryProvider);
    Future<List<BikeRecord>?> withPending(
        Future<List<BikeRecord>?> load) async {
      final (list, pending) = await (
        load,
        rides
            .myPendingRides()
            .catchError((Object _) => const <PendingRide>[]),
      ).wait;
      return list == null ? null : withRidesOnPhone(list, pending);
    }

    return keptFirst(
      key: 'bikes:$uid',
      kept: () => withPending(bikes.keptForUser(uid)),
      fresh: () async => (await withPending(bikes.listForUser(uid)))!,
      stillShowing: (copy) => ref.mounted && identical(state.value, copy),
      onFresh: (value) => state = AsyncData(value),
    );
  }
}

/// [bikes] with the km of [pending] rides (not uploaded yet) added to the
/// bike each was ridden on (the primary if none was picked).
List<BikeRecord> withRidesOnPhone(
    List<BikeRecord> bikes, List<PendingRide> pending) {
  if (bikes.isEmpty || pending.isEmpty) return bikes;
  final extra = <String, double>{};
  for (final r in pending) {
    final id = creditedBike(bikes, id: r.bikeId, name: r.bikeName)!.id;
    extra[id] = (extra[id] ?? 0) + r.distanceKm;
  }
  return [
    for (final b in bikes)
      extra[b.id] == null ? b : b.copyWith(riddenKm: b.riddenKm + extra[b.id]!),
  ];
}

/// Ids of the riders the signed-in rider follows.
final followingProvider =
    AsyncNotifierProvider<Following, Set<String>>(Following.new);

class Following extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    ref.watch(followsRevisionProvider);
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return const {};
    return ref.watch(profileRepositoryProvider).followingIds(uid);
  }

  /// Follows [riderId], or unfollows if already following. Shown right
  /// away; put back (and rethrown) if it doesn't go through.
  Future<void> toggle(String riderId) async {
    final uid = ref.read(currentUserIdProvider);
    final before = state.value;
    if (uid == null || before == null) return;
    final wasFollowing = before.contains(riderId);
    state = AsyncData(
        wasFollowing ? ({...before}..remove(riderId)) : {...before, riderId});
    try {
      final profiles = ref.read(profileRepositoryProvider);
      wasFollowing
          ? await profiles.unfollow(uid, riderId)
          : await profiles.follow(uid, riderId);
    } catch (_) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }
}

/// Riders matching a search by username or name (all riders when it's
/// empty), newest first, without the signed-in rider.
final riderSearchProvider =
    FutureProvider.autoDispose.family<List<Profile>, String>((ref, query) {
  final uid = ref.watch(currentUserIdProvider);
  return ref.watch(profileRepositoryProvider).search(query, excludeId: uid);
});

// Any rider's profile page. Each loads when the page opens and is dropped
// when it closes.

/// A rider's profile; null if there's no such rider.
final riderProfileProvider =
    FutureProvider.autoDispose.family<Profile?, String>((ref, riderId) {
  ref.watch(currentUserIdProvider);
  return ref.watch(profileRepositoryProvider).getById(riderId);
});

/// How many riders follow a rider, and how many they follow.
final riderFollowCountsProvider = FutureProvider.autoDispose
    .family<({int followers, int following}), String>((ref, riderId) {
  ref.watch(followsRevisionProvider);
  return ref.watch(profileRepositoryProvider).followCounts(riderId);
});

/// A rider's bikes, primary first.
final riderBikesProvider =
    FutureProvider.autoDispose.family<List<BikeRecord>, String>((ref, riderId) {
  ref.watch(bikesRevisionProvider);
  return ref.watch(bikeRepositoryProvider).listForUser(riderId);
});

/// A rider's memories: the photos and videos from their rides that the
/// signed-in rider may see, newest first, a page at a time.
final riderMemoriesProvider = AsyncNotifierProvider.autoDispose
    .family<RiderMemories, Pages<RideMedia>, String>(RiderMemories.new);

class RiderMemories extends PagedNotifier<RideMedia> {
  RiderMemories(this.riderId);

  final String riderId;

  @override
  int get pageSize => 60;

  @override
  Object keyOf(RideMedia item) => item.id;

  @override
  void watchSources() {
    ref.watch(currentUserIdProvider);
    ref.watch(ridesRevisionProvider);
    ref.watch(followsRevisionProvider);
    ref.watch(mediaRevisionProvider);
  }

  @override
  Future<List<RideMedia>> fetch({required int offset, required int limit}) =>
      ref
          .read(journalRepositoryProvider)
          .riderMedia(riderId, offset: offset, limit: limit);
}

/// The bike the rider picked for their next ride, if they picked one.
final pickedBikeIdProvider =
    NotifierProvider<PickedBike, String?>(PickedBike.new);

class PickedBike extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(currentUserIdProvider);
    return null;
  }

  void pick(String bikeId) => state = bikeId;
}

/// The bike the next ride is credited to: the one picked, else the primary.
/// Null until the bikes load (offline, the ride is credited to the primary
/// bike when it syncs).
final selectedBikeProvider = Provider<BikeRecord?>((ref) {
  final bikes = ref.watch(myBikesProvider).value ?? const <BikeRecord>[];
  final picked = ref.watch(pickedBikeIdProvider);
  return creditedBike(bikes, id: picked);
});
