import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../repositories/ride_repository.dart';
import 'core.dart';
import 'my_rides.dart';
import 'rides.dart';

/// What can be done to a ride the rider sees, uploaded or still on this
/// phone. A ride on the phone is listed with its local id as its id
/// ([FeedItem.fromPending]); only this knows that.
final rideActionsProvider = Provider<RideActions>(RideActions.new);

class RideActions {
  RideActions(this._ref);

  final Ref _ref;

  RideRepository get _rides => _ref.read(rideRepositoryProvider);

  /// The ride saved on this phone as [localId], if it still is.
  Future<PendingRide?> _onPhone(String localId) async =>
      (await _rides.myPendingRides())
          .where((p) => p.localId == localId)
          .firstOrNull;

  /// An uploaded ride the rider may see; null if it's gone or hidden.
  Future<FeedItem?> byId(String rideId) => _rides.feedItem(rideId);

  /// The ride behind [flag]: one still on this phone, or loaded. Null if it
  /// can't be found.
  Future<FeedItem?> forFlag(RideFlag flag) async {
    if (!flag.pending) return byId(flag.rideId);
    final ride = await _onPhone(flag.rideId);
    return ride == null
        ? null
        : FeedItem.fromPending(ride, _ref.read(meProvider));
  }

  /// [item] with its full track (lists only load a preview of it); the
  /// preview if that can't be loaded.
  Future<FeedItem> withFullTrack(FeedItem item) async {
    if (!item.previewTrack || item.pending) return item;
    try {
      final track = await _ref.read(rideTrackProvider(item.ride.id).future);
      return track.isEmpty ? item : item.withTrack(track);
    } catch (_) {
      return item;
    }
  }

  /// Changes who can see one of the rider's rides. Throws if an uploaded
  /// ride can't be changed (offline).
  Future<void> setVisibility(FeedItem item, RideVisibility visibility) {
    final ride = item.ride;
    return _rides.setVisibility(visibility,
        rideId: item.pending ? null : ride.id,
        localId: item.pending ? ride.id : ride.localId);
  }

  /// Deletes one of the rider's rides, with its photos and journal. Throws
  /// if an uploaded ride can't be deleted (offline).
  ///
  /// One saved from this phone goes from the phone too (with its card and
  /// photos still waiting there), not just from the server.
  Future<void> delete(FeedItem item) async {
    final localId = item.pending ? item.ride.id : item.ride.localId;
    final saved = localId == null ? null : await _rides.savedHere(localId);
    if (saved != null) return _rides.deleteSavedRide(saved);
    if (!item.pending) await _rides.deleteRide(item.ride.id);
  }
}
