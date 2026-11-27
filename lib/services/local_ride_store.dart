import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'phone_files.dart';

/// What the app keeps on the phone about rides: the upload queue (rides
/// saved here, until a while after they upload), the finished ride not yet
/// saved (the draft), the ride being recorded, and ride cards, photos and
/// videos waiting to go up with their ride.
class LocalRideStore {
  LocalRideStore(this._files);

  final PhoneFiles _files;

  static const _queue = 'pending_rides.json';
  static const _draft = 'ride_draft.json';
  static const _live = 'ride_in_progress.json';
  static const _cards = 'ride_cards';
  static const _media = 'ride_media';

  // Every change is read-modify-write on one file; they're chained so a
  // save and a background sync can't overwrite each other's changes.
  Future<void> _tail = Future.value();
  int _inFlight = 0;

  Future<T> _serialized<T>(Future<T> Function() op) {
    // Only wait behind work that is still running.
    final result = _inFlight == 0 ? op() : _tail.then((_) => op());
    _inFlight++;
    _tail =
        result.then((_) {}, onError: (_) {}).whenComplete(() => _inFlight--);
    return result;
  }

  Future<Object?> _readJson(String path) async {
    final bytes = await _files.read(path);
    if (bytes == null) return null;
    final raw = utf8.decode(bytes);
    return raw.trim().isEmpty ? null : jsonDecode(raw);
  }

  Future<void> _writeJson(String path, Object json) =>
      _files.write(path, utf8.encode(jsonEncode(json)));

  // ---------------------------------------------------------------------------
  // The upload queue.
  // ---------------------------------------------------------------------------

  /// The queue as kept; empty if it can't be read.
  Future<List<PendingRide>> loadAll() async {
    try {
      return _decodeQueue(await _files.read(_queue));
    } catch (e) {
      debugPrint('Couldn\'t read the rides kept on this phone: $e');
      return [];
    }
  }

  /// The queue, to change and write back. A file that can't be read throws
  /// (nothing is written over it); one that can't be understood is kept
  /// aside, so its rides aren't lost, and the queue starts again empty.
  Future<List<PendingRide>> _loadToChange() async {
    final bytes = await _files.read(_queue);
    try {
      return _decodeQueue(bytes);
    } catch (e) {
      debugPrint('The rides kept on this phone were unreadable; kept '
          'aside as $_queueAside: $e');
      await _files.write(_queueAside, bytes!);
      return [];
    }
  }

  static const _queueAside = 'pending_rides.unreadable.json';

  static List<PendingRide> _decodeQueue(List<int>? bytes) {
    if (bytes == null) return [];
    final raw = utf8.decode(bytes);
    if (raw.trim().isEmpty) return [];
    return [
      for (final e in jsonDecode(raw) as List)
        PendingRide.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
  }

  /// Uploaded rides are kept only while something of theirs (photos, the
  /// ride card) is still to go up, or for a couple of weeks, and then
  /// without their track: the server has it. Every save and sync rewrites
  /// this file, so it must stay small.
  static const keepUploadedFor = Duration(days: 14);

  Future<void> _saveAll(List<PendingRide> rides) {
    final now = DateTime.now();
    final kept = [
      for (final r in rides)
        if (!r.synced)
          r
        else if (_uploadsLeft(r) ||
            now.difference(r.createdAt) < keepUploadedFor)
          r.points.isEmpty ? r : r.copyWith(points: const [])
    ];
    return _writeJson(_queue, [for (final r in kept) r.toJson()]);
  }

  /// Adds [ride] to the front of the queue, replacing an earlier copy.
  Future<PendingRide> enqueue(PendingRide ride) => _serialized(() async {
        final all = await _loadToChange();
        all.removeWhere((r) => r.localId == ride.localId);
        all.insert(0, ride);
        await _saveAll(all);
        return ride;
      });

  /// The ride (and track) is uploaded. Its ride card and photos follow
  /// (see [markCardUploaded], [markMediaUploaded]).
  Future<void> markSynced(String localId, String remoteId) =>
      _serialized(() async {
        final all = await _loadToChange();
        for (final r in all) {
          if (r.localId == localId) {
            r.synced = true;
            r.remoteId = remoteId;
          }
        }
        await _saveAll(all);
      });

  /// The ride card is uploaded to [url]: the phone's copy goes.
  Future<void> markCardUploaded(String localId, String? url) =>
      _serialized(() async {
        final all = await _loadToChange();
        for (final r in all) {
          if (r.localId == localId) r.cardImageUrl = url;
        }
        await _saveAll(all);
        await deleteCard(localId);
      });

  /// An uploaded ride with photos, videos or its ride card still to go up.
  static bool _uploadsLeft(PendingRide r) =>
      r.media.any((m) => !m.uploaded) || (r.hasCard && r.cardImageUrl == null);

  /// Uploaded rides with photos, videos or a ride card still to go up.
  Future<List<PendingRide>> withUploadsLeft() async => [
        for (final r in await loadAll())
          if (r.synced && r.remoteId != null && _uploadsLeft(r)) r,
      ];

  /// The ride saved here as [localId], if it still is.
  Future<PendingRide?> find(String localId) async =>
      (await loadAll()).where((r) => r.localId == localId).firstOrNull;

  /// Changes the ride saved here as [localId] (if it still is), and returns
  /// it as now stored.
  Future<PendingRide?> update(
          String localId, PendingRide Function(PendingRide ride) change) =>
      _serialized(() async {
        final all = await _loadToChange();
        final i = all.indexWhere((r) => r.localId == localId);
        if (i < 0) return null;
        all[i] = change(all[i]);
        await _saveAll(all);
        return all[i];
      });

  /// One of a ride's photos or videos made it into its journal: it isn't
  /// uploaded again, and the phone's copy goes.
  Future<void> markMediaUploaded(String localId, PendingMedia media) =>
      _serialized(() async {
        final all = await _loadToChange();
        final i = all.indexWhere((r) => r.localId == localId);
        if (i >= 0) {
          all[i] = all[i].copyWith(media: [
            for (final m in all[i].media)
              m.id == media.id ? m.markUploaded() : m,
          ]);
          await _saveAll(all);
        }
        await deleteMedia(localId, media);
      });

  Future<List<PendingRide>> pendingUnsynced() async => [
        for (final r in await loadAll())
          if (!r.synced) r
      ];

  Future<void> remove(String localId) => _serialized(() async {
        final all = await _loadToChange();
        all.removeWhere((r) => r.localId == localId);
        await _saveAll(all);
        await deleteCard(localId);
        await deleteAllMedia(localId);
      });

  /// Everything kept here for [userId] (a deleted account): their rides
  /// waiting to upload with their cards and photos, their draft and the
  /// ride they were recording.
  Future<void> forgetUser(String userId) async {
    for (final r in await loadAll()) {
      if (r.userId == userId) await remove(r.localId);
    }
    final draft = await loadDraft();
    if (draft == null || draft.ride.userId == userId) await clearDraft();
    await clearLive();
  }

  // ---------------------------------------------------------------------------
  // Draft: a finished ride the rider hasn't saved or discarded yet. Kept so
  // closing the app on the post-ride screen doesn't lose it. Never uploaded.
  // ---------------------------------------------------------------------------

  /// The draft, with the recording as it was at FINISH (see [saveDraft]).
  Future<({PendingRide ride, Map<String, dynamic>? resume})?>
      loadDraft() async {
    try {
      final json = await _readJson(_draft);
      if (json is! Map) return null;
      final draft = Map<String, dynamic>.from(json);
      final resume = draft['resume'];
      return (
        ride: PendingRide.fromJson(draft),
        resume: resume is Map ? Map<String, dynamic>.from(resume) : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// [resume] is the recording as it was at FINISH, so a ride finished by
  /// mistake can carry on even after the app restarts.
  Future<void> saveDraft(PendingRide ride, {Map<String, dynamic>? resume}) =>
      _serialized(() => _writeJson(_draft, {
            ...ride.toJson(),
            if (resume != null) 'resume': resume,
          }));

  Future<void> clearDraft() => _serialized(() => _files.delete(_draft));

  // ---------------------------------------------------------------------------
  // The ride being recorded, saved every few seconds so it survives the app
  // being closed (or killed by the system) mid-ride. Never uploaded.
  // ---------------------------------------------------------------------------

  Future<void> saveLive(Map<String, dynamic> ride) {
    final encoded = utf8.encode(jsonEncode(ride));
    return _serialized(() => _files.write(_live, encoded))
        .catchError((Object e) => debugPrint('Couldn\'t keep the ride: $e'));
  }

  Future<Map<String, dynamic>?> loadLive() async {
    try {
      final json = await _readJson(_live);
      return json is Map ? Map<String, dynamic>.from(json) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearLive() => _serialized(() => _files.delete(_live))
      .catchError((Object e) => debugPrint('Couldn\'t clear the ride: $e'));

  // ---------------------------------------------------------------------------
  // Ride card images (JPEG), and photos and videos, waiting to upload with
  // their ride (by its local id) until they're up. A leftover file is
  // harmless, so failing to read or delete one isn't an error.
  // ---------------------------------------------------------------------------

  static String _cardPath(String localId) => '$_cards/$localId.jpg';

  static String _mediaPath(String localId, PendingMedia media) =>
      '$_media/$localId/${media.fileName}';

  Future<void> saveCard(String localId, Uint8List jpeg) =>
      _files.write(_cardPath(localId), jpeg);

  Future<Uint8List?> loadCard(String localId) =>
      _files.read(_cardPath(localId)).catchError((Object _) => null);

  Future<void> deleteCard(String localId) =>
      _files.delete(_cardPath(localId)).catchError((Object _) {});

  Future<void> saveMedia(String localId, PendingMedia media, Uint8List bytes) =>
      _files.write(_mediaPath(localId, media), bytes);

  Future<Uint8List?> loadMedia(String localId, PendingMedia media) =>
      _files.read(_mediaPath(localId, media)).catchError((Object _) => null);

  Future<void> deleteMedia(String localId, PendingMedia media) =>
      _files.delete(_mediaPath(localId, media)).catchError((Object _) {});

  /// Everything kept for the ride [localId] (discarded, deleted or synced).
  Future<void> deleteAllMedia(String localId) =>
      _files.deleteFolder('$_media/$localId').catchError((Object _) {});
}
