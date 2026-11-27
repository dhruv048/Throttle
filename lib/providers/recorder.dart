import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../repositories/journal_repository.dart';
import '../services/achievements.dart';
import '../services/ride_tracker.dart';
import 'core.dart';
import 'navigation.dart';
import 'rider.dart';
import 'my_rides.dart';
import 'rides.dart';
import 'settings.dart';

enum RideStatus { idle, riding, paused }

/// Set when the rider should be asked to let Throttle use location in the
/// background ("Always" / "Allow all the time"): right after they allow it
/// only while using the app, and (once per app run) when a ride starts
/// without it. The Record screen asks, then [dismiss]es it.
final backgroundLocationPromptProvider =
    NotifierProvider<BackgroundLocationPrompt, bool>(
        BackgroundLocationPrompt.new);

class BackgroundLocationPrompt extends Notifier<bool> {
  bool _asked = false;

  @override
  bool build() {
    ref.watch(currentUserIdProvider);
    _asked = false;
    return false;
  }

  /// Ask, unless the rider was already asked since the app started.
  void ask() {
    if (_asked) return;
    _asked = true;
    state = true;
  }

  void dismiss() => state = false;
}

/// Whether Throttle may use location in the background ("Always" / "Allow
/// all the time"), so a ride keeps recording with the screen off: true,
/// false (only while using the app), or null where it isn't known (not a
/// phone, permission not given yet, or it couldn't be read). Re-read when
/// the app comes back to the front, since it's changed in Settings.
///
/// iPhone only: on Android the ride's location foreground service keeps
/// recording with the screen off under "while using the app", and there's
/// no "Allow all the time" to pick (see RideRecorder._asksForBackground),
/// so it isn't shown there.
final backgroundLocationAllowedProvider = FutureProvider<bool?>((ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
  try {
    final permission =
        await Geolocator.checkPermission().timeout(const Duration(seconds: 5));
    return switch (permission) {
      LocationPermission.always => true,
      LocationPermission.whileInUse => false,
      _ => null,
    };
  } catch (_) {
    return null;
  }
});

/// Location "Always" (iPhone only): iOS asks once, so this opens the app's
/// page in Settings.
Future<void> allowBackgroundLocation() async {
  try {
    await Geolocator.openAppSettings();
  } catch (e) {
    debugPrint('Couldn\'t ask for background location: $e');
  }
}

/// The ride in progress as it's kept on the phone (every few seconds, so it
/// survives the app being closed), and as a finished ride keeps it to carry
/// on with it (RESUME).
@immutable
class RideInProgress {
  const RideInProgress({
    required this.userId,
    required this.localId,
    required this.secs,
    required this.startedAt,
    required this.bikeId,
    required this.tracker,
    this.details,
  });

  final String? userId;
  final String? localId;
  final int secs;
  final DateTime? startedAt;
  final String? bikeId;

  /// [RideTracker.toJson].
  final Map<String, dynamic> tracker;

  /// What the rider had added after an earlier FINISH.
  final RideDetails? details;

  /// The same ride, credited to [bikeId] (when given), carrying [details].
  RideInProgress copyWith({String? bikeId, required RideDetails? details}) =>
      RideInProgress(
        userId: userId,
        localId: localId,
        secs: secs,
        startedAt: startedAt,
        bikeId: bikeId ?? this.bikeId,
        tracker: tracker,
        details: details,
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'localId': localId,
        'secs': secs,
        'startedAt': startedAt?.toUtc().toIso8601String(),
        'bikeId': bikeId,
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'tracker': tracker,
        if (details != null) 'details': details!.toJson(),
      };

  /// Null if [json] isn't a ride in progress.
  static RideInProgress? fromJson(Map<String, dynamic> json) {
    final tracker = json['tracker'];
    if (tracker is! Map) return null;
    final details = json['details'];
    return RideInProgress(
      userId: json['userId'] as String?,
      localId: json['localId'] as String?,
      secs: (json['secs'] as num?)?.toInt() ?? 0,
      startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
      bikeId: json['bikeId'] as String?,
      tracker: Map<String, dynamic>.from(tracker),
      details: details is Map
          ? RideDetails.fromJson(Map<String, dynamic>.from(details))
          : null,
    );
  }
}

/// What the rider added to a finished ride (title, words, photos, whether
/// its ride card goes with it), kept while it's resumed.
@immutable
class RideDetails {
  const RideDetails(
      {this.title, this.journal, this.media = const [], this.attachCard});

  final String? title;
  final String? journal;
  final List<PendingMedia> media;
  final bool? attachCard;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (journal != null) 'journal': journal,
        if (media.isNotEmpty) 'media': [for (final m in media) m.toJson()],
        'attachCard': attachCard,
      };

  factory RideDetails.fromJson(Map<String, dynamic> json) => RideDetails(
        title: json['title'] as String?,
        journal: json['journal'] as String?,
        media: [
          for (final m in json['media'] as List? ?? const [])
            PendingMedia.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
        attachCard: json['attachCard'] as bool?,
      );
}

/// The ride being recorded, as the Record tab shows it.
@immutable
class Recording {
  const Recording({
    this.status = RideStatus.idle,
    this.secs = 0,
    this.gps = searchingGps,
    this.gpsLocked = false,
    this.here,
    this.hereAccuracy,
    this.trail = const [],
    this.km = 0,
    this.speedKmh = 0,
    this.avgKmh = 0,
    this.restored = false,
    this.autoPaused = false,
    this.waitingToMove = false,
    this.photos = const [],
  });

  static const searchingGps = 'Searching GPS…';

  final RideStatus status;

  /// Wall-clock time while recording (pauses excluded); moving time comes
  /// from the tracker and also excludes stops.
  final int secs;

  /// GPS status line.
  final String gps;

  /// Fixes are coming in.
  final bool gpsLocked;

  /// Latest position (any accuracy) for the live "you are here" dot.
  final LatLng? here;
  final double? hereAccuracy;

  /// The recorded track so far.
  final List<LatLng> trail;
  final double km;
  final double speedKmh;
  final double avgKmh;

  /// Brought back, paused, after the app was closed mid-ride.
  final bool restored;

  /// Riding, but stopped (or crawling in traffic): the clock waits until
  /// the rider gets going again.
  final bool autoPaused;

  /// START was pressed but the rider hasn't moved yet: the clock (and the
  /// ride's start time) wait for them to get going.
  final bool waitingToMove;

  /// Photos taken during the ride, oldest first, where they were taken.
  final List<RidePhoto> photos;
}

/// A photo added during the ride: its place on the route and its bytes (to
/// show on the live map and the Live Activity).
@immutable
class RidePhoto {
  const RidePhoto(this.media, this.bytes);

  final PendingMedia media;
  final Uint8List bytes;
}

/// Records a ride: GPS, the clock and the live stats. FINISH hands the ride
/// over to [finishedRideProvider].
///
/// GPS runs while a ride is in progress (also with the screen off), and
/// while the Record tab is on screen waiting for one; otherwise it's off, to
/// save battery.
///
/// The ride in progress is kept on the phone every few seconds (and when the
/// app goes to the background). If the app is closed or killed mid-ride, it
/// comes back paused the next time, to resume or finish.
final rideRecorderProvider =
    NotifierProvider<RideRecorder, Recording>(RideRecorder.new);

class RideRecorder extends Notifier<Recording> {
  final _tracker = RideTracker();

  /// The recorded track as map points, appended as the tracker accepts fixes.
  final _trail = <LatLng>[];
  List<LatLng> _trailShown = const [];
  RideStatus _status = RideStatus.idle;
  int _secs = 0;
  String _gps = Recording.searchingGps;
  bool _locked = false;
  LatLng? _here;
  double? _hereAccuracy;
  DateTime? _startedAt;
  StreamSubscription<Position>? _watch;
  bool _backgroundStream = false;

  /// Between rides GPS stays on a little after the rider leaves Home and
  /// Record, so coming back doesn't mean waiting for a lock again.
  Timer? _idleGpsOff;
  static const _idleGpsLinger = Duration(seconds: 90);

  /// Whether the app is on screen (idle GPS runs only then).
  bool _foreground = true;
  Timer? _ticker;
  int _ticks = 0;
  bool _restored = false;

  /// Below this the rider counts as stopped (or crawling in traffic)...
  static const _stopKmh = 4.0;

  /// ...for this long, and the clock pauses...
  static const _stopAfterSecs = 5;

  /// ...until they're back above this.
  static const _goKmh = 7.0;
  int _slowSecs = 0;
  bool _autoPaused = false;

  /// Not before the rider has got going: standing at START isn't a stop.
  bool _movedSinceStart = false;

  /// A fresh ride whose clock hasn't started: it starts when the rider
  /// first moves, not when they press START.
  bool _waitingToMove = false;

  /// How far (m) the tracker must have counted to call it moving, when the
  /// speed alone doesn't say so (no Doppler speed, a slow roll out).
  static const _movedM = 25.0;

  /// Photos taken during the ride, with their bytes.
  final _photos = <RidePhoto>[];

  /// The ride's id from START, kept when it's finished and resumed, so
  /// photos added after FINISH stay with it.
  String? _localId;

  /// What the rider had already added after FINISH (title, words, photos)
  /// when they resumed: back on the ride when it's finished again.
  RideDetails? _details;

  /// Bumped on every rebuild, so a restore for an earlier rider is dropped.
  int _gen = 0;

  /// How often the ride in progress is saved to the phone while riding.
  static const _persistEverySecs = 5;

  @override
  Recording build() {
    // A new rider starts over; the last one's ride (and GPS) stop.
    ref.watch(currentUserIdProvider);
    // Leaving the app is when the system may kill it: keep the ride first.
    final lifecycle = AppLifecycleListener(
      onHide: () {
        _persist();
        _foreground = false;
        if (_status == RideStatus.idle) _stopGps();
      },
      onShow: () {
        _foreground = true;
        _updateIdleGps();
      },
    );
    ref.onDispose(() {
      _idleGpsOff?.cancel();
      _ticker?.cancel();
      _watch?.cancel();
      _watch = null;
      lifecycle.dispose();
    });
    _reset();
    _restored = false;
    unawaited(_restoreLive(++_gen));
    _gps = Recording.searchingGps;
    _locked = false;
    _here = null;
    _hereAccuracy = null;

    ref.listen(currentTabProvider, (_, __) => _updateIdleGps());
    ref.listen(finishedRideProvider.select((ride) => ride != null),
        (_, __) => _updateIdleGps());
    if (_wantsIdleGps) unawaited(_startGps());
    return const Recording();
  }

  /// Between rides, GPS runs while the app is on screen on Home (which has
  /// START RIDE) or Record, and Record isn't showing a finished ride: by
  /// the time the rider presses START it has usually locked.
  bool get _wantsIdleGps {
    final tab = ref.read(currentTabProvider);
    return _foreground &&
        (tab == AppTab.record || tab == AppTab.home) &&
        ref.read(finishedRideProvider) == null;
  }

  void _updateIdleGps() {
    if (_status != RideStatus.idle) return;
    if (_wantsIdleGps) {
      _idleGpsOff?.cancel();
      _idleGpsOff = null;
      unawaited(_startGps());
    } else if (_foreground && ref.read(finishedRideProvider) == null) {
      // Off to another tab: keep the lock a while in case they come back.
      _idleGpsOff ??= Timer(_idleGpsLinger, () {
        _idleGpsOff = null;
        if (_status == RideStatus.idle && !_wantsIdleGps) _stopGps();
      });
    } else {
      _stopGps();
    }
  }

  /// Location was just allowed (Home's ask): start GPS if it's wanted.
  void locationAllowed() => _updateIdleGps();

  /// START, or RESUME after a pause.
  void ride() {
    if (_status == RideStatus.idle) {
      ref.read(finishedRideProvider.notifier).recordingStarted();
      unawaited(_checkBackgroundLocation());
    }
    _ticker?.cancel();
    // Nothing on the clock yet and nowhere gone: wait for the rider to move
    // before the ride (and its clock) starts.
    _waitingToMove = _secs == 0 && _tracker.distanceM == 0;
    if (!_waitingToMove) _startedAt ??= DateTime.now();
    _localId ??= const Uuid().v4();
    _tracker.start();
    _status = RideStatus.riding;
    _restored = false;
    _emit();
    _persist();
    _listen(background: true);
    _slowSecs = 0;
    _autoPaused = false;
    _movedSinceStart = false;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _tick();
      if (++_ticks % _persistEverySecs == 0) _persist();
      _emit();
    });
  }

  /// A second of riding: on the clock unless the rider is stopped.
  void _tick() {
    final kmh = _tracker.currentSpeedKmh;
    if (_waitingToMove) {
      if (kmh < _goKmh && _tracker.distanceM < _movedM) return;
      // Off: this is when the ride started.
      _waitingToMove = false;
      _startedAt ??= DateTime.now();
    }
    if (kmh >= _goKmh) {
      _movedSinceStart = true;
      _slowSecs = 0;
      _autoPaused = false;
    } else if (_movedSinceStart && kmh < _stopKmh) {
      if (++_slowSecs >= _stopAfterSecs) _autoPaused = true;
    }
    if (!_autoPaused) _secs += 1;
  }

  /// Adds a photo taken now to the ride, where the rider is on the route.
  /// Kept on the phone with the ride, and into its journal when it's saved.
  Future<bool> addPhoto(XFile file) async {
    final localId = _localId;
    if (_status == RideStatus.idle || localId == null) return false;
    try {
      final bytes = await file.readAsBytes();
      final last = _tracker.points.isEmpty ? null : _tracker.points.last;
      final media = PendingMedia(
        id: const Uuid().v4(),
        extension:
            JournalRepository.extensionFor(file.name, file.mimeType) ?? 'jpg',
        lat: _here?.latitude ?? last?.lat,
        lng: _here?.longitude ?? last?.lng,
        takenAt: DateTime.now().toUtc(),
      );
      await ref.read(localRideStoreProvider).saveMedia(localId, media, bytes);
      if (!ref.mounted || _localId != localId) return false;
      final details = _details;
      _details = RideDetails(
        title: details?.title,
        journal: details?.journal,
        media: [...?details?.media, media],
        attachCard: details?.attachCard,
      );
      _photos.add(RidePhoto(media, bytes));
      _emit();
      _persist();
      return true;
    } catch (e) {
      debugPrint('Couldn\'t add a photo to the ride: $e');
      return false;
    }
  }

  /// The ride's photos' bytes, back from the phone after a restore.
  Future<void> _loadPhotos(String localId, List<PendingMedia> media) async {
    final store = ref.read(localRideStoreProvider);
    for (final m in media) {
      if (m.isVideo || _photos.any((p) => p.media.id == m.id)) continue;
      final bytes = await store.loadMedia(localId, m);
      if (!ref.mounted || _localId != localId) return;
      if (bytes != null) _photos.add(RidePhoto(m, bytes));
    }
    _emit();
  }

  void pause() {
    _autoPaused = false;
    _waitingToMove = false;
    _ticker?.cancel();
    _tracker.pause();
    _status = RideStatus.paused;
    _emit();
    _persist();
  }

  /// CANCEL: the ride in progress is dropped, with the photos taken on it,
  /// and nothing is kept.
  void cancel() {
    if (_status == RideStatus.idle) return;
    _gen++; // a restore still on its way is for this ride
    final localId = _localId;
    _tracker.pause();
    _reset();
    _restored = false;
    final store = ref.read(localRideStoreProvider);
    unawaited(store.clearLive().catchError(
        (Object e) => debugPrint('Couldn\'t clear the cancelled ride: $e')));
    if (localId != null) {
      unawaited(store.deleteAllMedia(localId).catchError((Object e) =>
          debugPrint('Couldn\'t delete the cancelled ride\'s photos: $e')));
    }
    _stopGps();
    _emit();
    _updateIdleGps();
  }

  /// Keeps the ride in progress on the phone (see [_restoreLive]).
  void _persist() {
    if (_status == RideStatus.idle || !ref.mounted) return;
    ref.read(localRideStoreProvider).saveLive(_inProgress().toJson());
  }

  RideInProgress _inProgress() => RideInProgress(
        userId: ref.read(currentUserIdProvider),
        localId: _localId,
        secs: _secs,
        startedAt: _startedAt,
        bikeId: ref.read(selectedBikeProvider)?.id ??
            ref.read(pickedBikeIdProvider),
        tracker: _tracker.toJson(),
        details: _details,
      );

  /// Brings back a ride the app was closed (or killed) in the middle of,
  /// paused: the rider picks up where they were, or finishes it.
  Future<void> _restoreLive(int gen) async {
    final store = ref.read(localRideStoreProvider);
    final uid = ref.read(currentUserIdProvider);
    final json = await store.loadLive();
    final saved = json == null ? null : RideInProgress.fromJson(json);
    // Another rider's stays on the phone for them.
    if (json != null && saved == null) {
      await store.clearLive();
      return;
    }
    if (saved == null || uid == null || saved.userId != uid) return;
    // A ride started meanwhile: it's the one being kept now.
    if (!ref.mounted || gen != _gen || _status != RideStatus.idle) return;
    if (!_restoreFrom(saved)) {
      await store.clearLive();
      return;
    }
    _status = RideStatus.paused;
    _restored = true;
    _emit();
  }

  /// Picks the ride up from [saved]; false if it can't.
  bool _restoreFrom(RideInProgress saved) {
    try {
      _tracker.restore(saved.tracker);
    } catch (e) {
      debugPrint('Couldn\'t restore the ride in progress: $e');
      return false;
    }
    _secs = saved.secs;
    _startedAt = saved.startedAt;
    _localId = saved.localId;
    _details = saved.details;
    _photos.clear();
    final media = saved.details?.media ?? const [];
    if (saved.localId != null && media.isNotEmpty) {
      unawaited(_loadPhotos(saved.localId!, media));
    }
    final bikeId = saved.bikeId;
    if (bikeId != null) ref.read(pickedBikeIdProvider.notifier).pick(bikeId);
    return true;
  }

  /// RESUME after FINISH (it was a mistake): the finished ride carries on
  /// recording from where it stopped. What the rider added to it since
  /// (title, words, photos, bike) comes back when it's finished again.
  void resumeFinished() {
    final finished = ref.read(finishedRideProvider);
    final saved = finished?.resume;
    if (_status != RideStatus.idle ||
        finished == null ||
        saved == null ||
        !finished.canResume) {
      return;
    }
    _gen++; // a restore still on its way is for an older ride
    if (!_restoreFrom(
        saved.copyWith(bikeId: finished.ride.bikeId, details: null))) {
      _reset();
      return;
    }
    _details = finished.details;
    if (_localId != null && finished.details.media.isNotEmpty) {
      unawaited(_loadPhotos(_localId!, finished.details.media));
    }
    ref.read(finishedRideProvider.notifier).handBack();
    _status = RideStatus.paused;
    _restored = false;
    ride();
  }

  /// A ride is starting with location only while the app is in use: offer to
  /// keep recording with the screen off.
  Future<void> _checkBackgroundLocation() async {
    if (!_asksForBackground) return;
    try {
      final permission = await Geolocator.checkPermission();
      if (ref.mounted && permission == LocationPermission.whileInUse) {
        ref.read(backgroundLocationPromptProvider.notifier).ask();
      }
    } catch (_) {
      // Not knowing is no reason to interrupt the ride.
    }
  }

  /// Only iPhones need "Always" to record with the screen off. Android's
  /// location foreground service, started with the ride while the app is
  /// open, keeps "while using the app" location running (and Google Play
  /// reviews apps that ask for background location separately).
  static bool get _asksForBackground =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// FINISH: the ride's numbers are fixed, and it waits in
  /// [finishedRideProvider] for the rider to decide what to do with it.
  void finish() {
    _ticker?.cancel();
    _tracker.pause();
    final ride = _snapshot();
    final elapsed = _secs;
    final resume = _inProgress().copyWith(details: null);
    final details = _details;
    _reset();
    _restored = false;
    // From here it's kept as the finished ride's draft instead.
    unawaited(ref.read(localRideStoreProvider).clearLive());
    _stopGps(); // nothing left to track until the next ride
    ref
        .read(finishedRideProvider.notifier)
        .open(ride, elapsedSecs: elapsed, resume: resume, details: details);
  }

  PendingRide _snapshot() {
    final t = _tracker;
    final km = double.parse(t.distanceKm.toStringAsFixed(3));
    // If GPS never produced a moving segment, fall back to the clock.
    final moving = t.movingSecs > 0 ? t.movingSecs.round() : _secs;
    final now = DateTime.now();
    final bike = ref.read(selectedBikeProvider);
    return PendingRide(
      localId: _localId ?? const Uuid().v4(),
      userId: ref.read(currentUserIdProvider),
      title: PendingRide.defaultTitle(km),
      visibility: ref.read(finishedRideProvider.notifier).visibility,
      distanceKm: km,
      movingTimeSecs: moving,
      avgSpeedKmh: moving > 0 ? km / (moving / 3600) : 0,
      maxSpeedKmh: t.maxSpeedKmh,
      elevationM: t.elevationGainM.roundToDouble(),
      bikeName: bike?.name ?? '',
      bikeId: bike?.id,
      points: List.of(t.points),
      createdAt: now,
      startedAt: _startedAt ?? now,
      endedAt: now,
    );
  }

  void _reset() {
    _ticker?.cancel();
    _status = RideStatus.idle;
    _secs = 0;
    _startedAt = null;
    _localId = null;
    _details = null;
    _photos.clear();
    _autoPaused = false;
    _waitingToMove = false;
    _slowSecs = 0;
    _tracker.reset();
    _trail.clear();
    _trailShown = const [];
  }

  Future<void> _startGps() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(seconds: 5));
      if (!ref.mounted) return;
      if (!enabled) {
        _setGps('GPS unavailable');
        return;
      }

      var permission = await Geolocator.checkPermission()
          .timeout(const Duration(seconds: 5));
      // Home only warms GPS up if location's already allowed; it asks with
      // its own explanation first (askForLocationOnce). Record asks here.
      if (permission == LocationPermission.denied &&
          ref.read(currentTabProvider) != AppTab.record) {
        return;
      }
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission()
            .timeout(const Duration(seconds: 15));
        // They just picked "while using the app": explain why "always"
        // matters before they find out mid-ride.
        if (ref.mounted &&
            _asksForBackground &&
            permission == LocationPermission.whileInUse) {
          ref.read(backgroundLocationPromptProvider.notifier).ask();
        }
      }
      if (!ref.mounted) return;
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _setGps('Allow location to track');
        return;
      }

      // While we waited for permission the rider may have left the tab, a
      // ride may have been restored, or one may have started (and has its
      // own stream).
      if (_status != RideStatus.idle || !_wantsIdleGps) return;
      _listen(background: false);
      // Where the phone last knew it was, so the map is in the right place
      // while the first fix comes (not counted as a lock, or in a ride).
      if (_here == null) {
        final last = await Geolocator.getLastKnownPosition()
            .timeout(const Duration(seconds: 3))
            .catchError((Object _) => null);
        if (ref.mounted && last != null && _here == null && !_locked) {
          _here = LatLng(last.latitude, last.longitude);
          _hereAccuracy = last.accuracy;
          _emit();
        }
      }
    } catch (e) {
      debugPrint('GPS start failed: $e');
      if (ref.mounted) _setGps('GPS error');
    }
  }

  void _stopGps() {
    _idleGpsOff?.cancel();
    _idleGpsOff = null;
    final wasOn =
        _watch != null || _here != null || _gps != Recording.searchingGps;
    _watch?.cancel();
    _watch = null;
    if (!wasOn) return;
    // Don't keep showing a stale "GPS locked" from before.
    _gps = Recording.searchingGps;
    _locked = false;
    _here = null;
    _hereAccuracy = null;
    _emit();
  }

  /// While a ride is in progress the stream keeps running with the screen
  /// off / phone in a pocket (Android foreground service, iOS background
  /// location). Otherwise it's foreground-only.
  LocationSettings _settings({required bool background}) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 0,
          intervalDuration: const Duration(seconds: 1),
          foregroundNotificationConfig: background
              ? const ForegroundNotificationConfig(
                  notificationTitle: 'Recording ride',
                  notificationText: 'Throttle is tracking your ride',
                  notificationChannelName: 'Ride recording',
                  enableWakeLock: true,
                  setOngoing: true,
                )
              : null,
        );
      case TargetPlatform.iOS:
        return AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          activityType: ActivityType.automotiveNavigation,
          distanceFilter: 0,
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: background,
          showBackgroundLocationIndicator: background,
        );
      default:
        return const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 0,
        );
    }
  }

  void _listen({required bool background}) {
    if (_watch != null && _backgroundStream == background) return;
    _watch?.cancel();
    _backgroundStream = background;
    _watch = Geolocator.getPositionStream(
      locationSettings: _settings(background: background),
    ).listen(
      (p) {
        _gps = 'GPS locked · ±${p.accuracy.round()} m';
        _locked = true;
        _tracker.addFix(GpsFix(
          lat: p.latitude,
          lng: p.longitude,
          time: p.timestamp,
          accuracyM: p.accuracy,
          speedMps: p.speed,
          speedAccuracyMps: p.speedAccuracy,
          altitudeM: p.altitude,
          altitudeAccuracyM: p.altitudeAccuracy,
        ));
        _here = LatLng(p.latitude, p.longitude);
        _hereAccuracy = p.accuracy;
        _emit();
      },
      onError: (Object error) {
        debugPrint('Position stream error: $error');
        _setGps('Location error');
      },
    );
  }

  void _setGps(String gps) {
    _gps = gps;
    _locked = false;
    _emit();
  }

  void _emit() {
    final points = _tracker.points;
    for (var i = _trail.length; i < points.length; i++) {
      _trail.add(LatLng(points[i].lat, points[i].lng));
    }
    if (_trailShown.length != _trail.length) {
      _trailShown = List.unmodifiable(_trail);
    }
    state = Recording(
      status: _status,
      secs: _secs,
      gps: _gps,
      gpsLocked: _locked,
      here: _here,
      hereAccuracy: _hereAccuracy,
      trail: _trailShown,
      km: _tracker.distanceKm,
      speedKmh: _tracker.currentSpeedKmh,
      avgKmh: _tracker.avgSpeedKmh,
      restored: _restored,
      autoPaused: _status == RideStatus.riding && _autoPaused,
      waitingToMove: _status == RideStatus.riding && _waitingToMove,
      photos: List.unmodifiable(_photos),
    );
  }
}

/// The live ride's screen is showing on its dark theme: a ride under way
/// (not yet finished) while the rider has it dark.
final darkRideScreenProvider = Provider<bool>((ref) =>
    ref.watch(rideRecorderProvider.select((r) => r.status)) !=
        RideStatus.idle &&
    !ref.watch(finishedRideProvider.select((f) => f != null)) &&
    ref.watch(rideDarkProvider));

/// A finished ride: saved as soon as it's finished, then shown off and
/// edited until the rider is done with it.
@immutable
class FinishedRide {
  const FinishedRide({
    required this.ride,
    required this.visibility,
    required this.attachCard,
    this.bikePhotoUrl,
    this.bikeKind = VehicleKind.bike,
    this.elapsedSecs = 0,
    this.restored = false,
    this.saving = false,
    this.saved,
    this.saveError,
    this.resume,
    this.achievements,
    this.namingPlaces = false,
  });

  /// Its numbers are fixed at FINISH: the summary, the ride card and the
  /// saved ride all use these, so they always match. What the rider adds
  /// after (title, words, bike, photos) and its place names are kept on it
  /// too.
  final PendingRide ride;

  /// Who can see it.
  final RideVisibility visibility;

  /// Whether its ride card is posted with it.
  final bool attachCard;

  /// The photo of the bike it's credited to, if it has one.
  final String? bikePhotoUrl;

  /// A motorcycle or a car.
  final VehicleKind bikeKind;

  /// How long it was recorded for (unknown, 0, for a restored ride).
  final int elapsedSecs;

  /// It was left unsaved the last time the app was open.
  final bool restored;

  /// Being saved (on the phone, then uploaded).
  final bool saving;

  /// Set once it's saved: on the phone, and uploaded if [PendingRide.synced].
  final PendingRide? saved;
  final String? saveError;

  /// The recording as it was at FINISH, to carry on with it (RESUME).
  final RideInProgress? resume;

  /// What it earned, once worked out.
  final RideAchievements? achievements;

  /// Its start and end are being looked up by name.
  final bool namingPlaces;

  /// Finished by mistake? It can carry on recording (once it's done
  /// saving, so the saved ride is the one that carries on).
  /// RESUME works straight away: the ride is on the phone from FINISH, and
  /// its upload (if any) is safe to repeat once it's finished again.
  bool get canResume => resume != null;

  /// Saved (and celebrated) as soon as it's finished. An accidental
  /// START/FINISH isn't: it waits for SAVE RIDE.
  bool get worthSaving =>
      ride.distanceKm >= FinishedRideNotifier.minKeepKm ||
      ride.media.isNotEmpty;

  /// What it's called unless the rider names it: "Ride to Nagarkot" once
  /// the place it reached is known.
  String get defaultTitle => ride.endPlace != null
      ? PendingRide.placeTitle(ride.endPlace!)
      : PendingRide.defaultTitle(ride.distanceKm);

  /// The title the rider gave it; empty while it has a default one.
  String get customTitle =>
      ride.title == defaultTitle || PendingRide.isAutoTitle(ride.title)
          ? ''
          : ride.title;

  /// The ride as the ride card and share screen show it.
  FeedItem get item =>
      FeedItem.fromPending(ride, Profile(id: ride.userId ?? ''),
          bikePhotoUrl: bikePhotoUrl,
          bikeKind: bikeKind,
          pending: saved?.synced != true);

  /// What the rider added after FINISH, to keep while it's resumed.
  RideDetails get details => RideDetails(
        title: customTitle.isEmpty ? null : customTitle,
        journal: ride.journal,
        media: ride.media,
        attachCard: attachCard,
      );

  static const _keep = Object();

  FinishedRide copyWith({
    PendingRide? ride,
    RideVisibility? visibility,
    bool? attachCard,
    Object? bikePhotoUrl = _keep,
    VehicleKind? bikeKind,
    bool? saving,
    PendingRide? saved,
    Object? saveError = _keep,
    RideAchievements? achievements,
    bool? namingPlaces,
  }) =>
      FinishedRide(
        ride: ride ?? this.ride,
        visibility: visibility ?? this.visibility,
        attachCard: attachCard ?? this.attachCard,
        bikePhotoUrl: identical(bikePhotoUrl, _keep)
            ? this.bikePhotoUrl
            : bikePhotoUrl as String?,
        bikeKind: bikeKind ?? this.bikeKind,
        elapsedSecs: elapsedSecs,
        restored: restored,
        saving: saving ?? this.saving,
        saved: saved ?? this.saved,
        saveError:
            identical(saveError, _keep) ? this.saveError : saveError as String?,
        resume: resume,
        achievements: achievements ?? this.achievements,
        namingPlaces: namingPlaces ?? this.namingPlaces,
      );
}

/// Photos and videos added to a finished ride: how many went in, how many
/// don't say where they were taken, and how many couldn't be added.
typedef AddedMedia = ({int added, int unplaced, int skipped});

/// The ride just finished, from FINISH (or a ride left unsaved when the app
/// last closed) until the rider is done with it. It's saved straight away;
/// what the rider changes after goes to the saved ride. Null while there's
/// none.
final finishedRideProvider =
    NotifierProvider<FinishedRideNotifier, FinishedRide?>(
        FinishedRideNotifier.new);

class FinishedRideNotifier extends Notifier<FinishedRide?> {
  /// Shorter rides (an accidental START/FINISH) aren't kept as a draft and
  /// can be discarded without asking.
  static const minKeepKm = 0.05;

  /// Who can see the ride: what the rider picked for it, else their default
  /// from Settings (public unless changed).
  RideVisibility get visibility =>
      _picked ?? ref.read(defaultVisibilityProvider);

  /// What the rider picked for the ride open now (kept while it's resumed).
  RideVisibility? _picked;

  /// Bumped whenever the ride in question changes (one opens or closes, or a
  /// new one starts), so work for an earlier one (a save, a restore) doesn't
  /// land on the next.
  int _gen = 0;

  /// Typing goes to the saved ride once it pauses.
  Timer? _pushTimer;

  /// The save under way, so changes wait for it.
  Future<void>? _saving;

  /// The saved ride was seen waiting on the phone to upload (saved
  /// offline), so its leaving the queue means the sync uploaded it.
  bool _seenWaiting = false;

  @override
  FinishedRide? build() {
    ref.watch(currentUserIdProvider);
    ref.onDispose(() => _pushTimer?.cancel());
    ref.listen(myPendingRidesProvider, (_, next) => _uploadedLater(next.value));
    _picked = null;
    unawaited(_restoreDraft(++_gen));
    return null;
  }

  /// FINISH. The ride is saved straight away (and kept on the phone till
  /// then). [resume] is the recording, to carry on with it; [details] what
  /// the rider added before resuming it last time.
  void open(PendingRide ride,
      {required int elapsedSecs,
      RideInProgress? resume,
      RideDetails? details}) {
    final gen = ++_gen;
    _seenWaiting = false;
    var finished = _finished(ride, ref.read(myBikesProvider).value,
        elapsedSecs: elapsedSecs, resume: resume);
    if (details != null) finished = _withDetails(finished, details);
    state = finished;
    _keepDraft(finished);
    _start(gen);
  }

  /// Saving, and what's worked out about the ride meanwhile.
  void _start(int gen) {
    if (!(state?.worthSaving ?? false)) return;
    _saving = _save(gen);
    unawaited(_achievements(gen));
    unawaited(_namePlaces(gen));
  }

  FinishedRide _withDetails(FinishedRide finished, RideDetails details) =>
      finished.copyWith(
        ride: finished.ride.copyWith(
          title: details.title,
          journal: details.journal,
          media: details.media,
        ),
        attachCard: details.attachCard,
      );

  /// Keeps [finished] on the phone as the draft until it's saved, so
  /// closing the app first doesn't lose it.
  void _keepDraft(FinishedRide finished) {
    if (finished.saved != null || !finished.worthSaving) return;
    ref
        .read(localRideStoreProvider)
        .saveDraft(finished.ride.copyWith(visibility: finished.visibility),
            resume: finished.resume?.toJson())
        .catchError((Object e) =>
            debugPrint('Couldn\'t keep the ride on this phone: $e'));
  }

  /// Brings back a ride that was left unsaved when the app closed, and
  /// saves it.
  Future<void> _restoreDraft(int gen) async {
    try {
      final uid = ref.read(currentUserIdProvider);
      final store = ref.read(localRideStoreProvider);
      final draft = await store.loadDraft();
      if (draft == null || draft.ride.userId != uid) return;
      // The app closed while saving it: it's already in the upload queue.
      if ((await store.find(draft.ride.localId)) != null) {
        await store.clearDraft();
        return;
      }
      // Wait (briefly) for the bike, to offer its photo for the ride card.
      List<BikeRecord>? bikes;
      try {
        bikes = await ref
            .read(myBikesProvider.future)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        // Restored without the photo.
      }
      if (!ref.mounted || gen != _gen) return;
      _picked = draft.ride.visibility;
      _seenWaiting = false;
      final resume = draft.resume;
      state = _finished(draft.ride, bikes,
          restored: true,
          resume: resume == null ? null : RideInProgress.fromJson(resume));
      _start(gen);
    } catch (e) {
      debugPrint('Couldn\'t restore the unsaved ride: $e');
    }
  }

  /// The ride card starts as the bike's photo, attached, when there is one.
  FinishedRide _finished(PendingRide ride, List<BikeRecord>? bikes,
      {int elapsedSecs = 0, bool restored = false, RideInProgress? resume}) {
    final bike = bikes?.where((b) => b.id == ride.bikeId).firstOrNull;
    final photo = bike?.photoUrl;
    return FinishedRide(
      ride: ride,
      visibility: visibility,
      attachCard: photo != null,
      bikePhotoUrl: photo,
      bikeKind: bike?.kind ?? VehicleKind.bike,
      elapsedSecs: elapsedSecs,
      restored: restored,
      resume: resume,
    );
  }

  /// Saved offline: once the connection's back the sync uploads it, and it
  /// leaves the rides waiting on the phone.
  void _uploadedLater(List<PendingRide>? waiting) {
    final saved = state?.saved;
    if (saved == null || saved.synced || waiting == null) return;
    if (waiting.any((p) => p.localId == saved.localId)) {
      _seenWaiting = true;
    } else if (_seenWaiting) {
      state = state!.copyWith(saved: saved.copyWith(synced: true));
    }
  }

  /// A new ride started: an unsaved one still being restored isn't shown
  /// over it.
  void recordingStarted() => _gen++;

  /// Saves the ride: on the phone first, then uploaded (or synced later if
  /// offline). Its ride card follows separately ([setCard]).
  Future<void> _save(int gen) async {
    final ride = state;
    if (ride == null || ride.saving || ride.saved != null) return;
    state = ride.copyWith(saving: true, saveError: null);
    try {
      final saved = await ref
          .read(rideRepositoryProvider)
          // On the phone is saved: the upload goes on behind, so nothing
          // (RESUME, DONE) waits on the network.
          .saveRide(ride.ride.copyWith(visibility: ride.visibility),
              waitForUpload: false);
      if (!ref.mounted || gen != _gen) return;
      state = state?.copyWith(saving: false, saved: saved);
      // Anything changed while it was saving goes to the saved ride (not
      // awaited: the push waits for this save to be done).
      final now = state!;
      if (!identical(now.ride, ride.ride) ||
          now.visibility != ride.visibility) {
        unawaited(_push(gen));
      }
    } catch (e) {
      debugPrint('Ride save failed: $e');
      if (ref.mounted && gen == _gen) {
        state = state?.copyWith(
            saving: false, saveError: 'Couldn\'t save this ride. Try again.');
      }
    }
  }

  /// SAVE RIDE (a short ride isn't saved by itself), or tries again after
  /// saving failed.
  Future<void> save() {
    final ride = state;
    if (ride == null || ride.saving || ride.saved != null) {
      return Future.value();
    }
    final gen = _gen;
    if (ride.achievements == null) unawaited(_achievements(gen));
    return _saving = _save(gen);
  }

  /// Which flag it is and what it earned, against every other ride the
  /// rider has saved (uploaded, or still on the phone). Earns nothing if
  /// those can't be loaded (offline).
  Future<void> _achievements(int gen) async {
    final ride = state?.ride;
    if (ride == null) return;
    RideAchievements result;
    try {
      // Already loaded (Activity, Profile), else straight from the server:
      // the provider reloads as this ride saves.
      final history = ref.read(myRideHistoryProvider).value ??
          await ref
              .read(rideRepositoryProvider)
              .myRideHistory()
              .timeout(const Duration(seconds: 8));
      final pending = await ref.read(rideRepositoryProvider).myPendingRides();
      result = RideAchievements.compute(units: ref.read(unitsProvider), ride, [
        for (final r in history)
          if (r.localId != ride.localId) r,
        for (final p in notUploaded(pending, history))
          if (p.localId != ride.localId) p.toRecord(),
      ]);
    } catch (_) {
      result = RideAchievements.compute(ride, null);
    }
    if (ref.mounted && gen == _gen) {
      state = state?.copyWith(achievements: result);
    }
  }

  /// Where it set off from and where it reached, by name.
  Future<void> _namePlaces(int gen) async {
    final ride = state?.ride;
    final points = ride?.points ?? const <TrackPoint>[];
    final flag = flagPoint(points);
    if (ride == null || flag == null) return;
    state = state?.copyWith(namingPlaces: true);
    final places = ref.read(placeNamesProvider);
    try {
      final start = await places.nameOf(points.first.lat, points.first.lng);
      final end = await places.nameOf(flag.lat, flag.lng);
      if (!ref.mounted || gen != _gen || (start == null && end == null)) {
        return;
      }
      // Named after where it went, unless the rider named it.
      _edit((r) => r.copyWith(
          ride: r.ride.copyWith(
              startPlace: start,
              endPlace: end,
              title: end != null && r.customTitle.isEmpty
                  ? PendingRide.placeTitle(end)
                  : null)));
    } finally {
      if (ref.mounted && gen == _gen) {
        state = state?.copyWith(namingPlaces: false);
      }
    }
  }

  /// A change to the ride: kept on the phone (as the draft, before it's
  /// saved) and sent to the saved ride ([soon]: once typing pauses).
  void _edit(FinishedRide Function(FinishedRide ride) change,
      {bool soon = false}) {
    final ride = state;
    if (ride == null) return;
    state = change(ride);
    if (state!.saved == null) {
      _keepDraft(state!);
      return;
    }
    _pushTimer?.cancel();
    if (soon) {
      final gen = _gen;
      _pushTimer = Timer(const Duration(milliseconds: 800), () => _push(gen));
    } else {
      unawaited(_push(_gen));
    }
  }

  /// Sends what's changed to the saved ride (see
  /// [RideRepository.updateSaved]).
  Future<void> _push(int gen) async {
    _pushTimer?.cancel();
    await _saving;
    final ride = state;
    if (!ref.mounted || gen != _gen || ride?.saved == null) return;
    final updated = await _send(ride!);
    if (updated != null && ref.mounted && gen == _gen) {
      state = state?.copyWith(saved: updated);
    }
  }

  /// Brings the saved ride up to date with [ride]; null if it can't now.
  Future<PendingRide?> _send(FinishedRide ride) async {
    try {
      return await ref
          .read(rideRepositoryProvider)
          .updateSaved(ride.ride.copyWith(visibility: ride.visibility));
    } catch (e) {
      debugPrint('Couldn\'t change the saved ride: $e');
      return null;
    }
  }

  void setVisibility(RideVisibility value) {
    _picked = value; // kept if the ride is resumed; the next starts afresh
    _edit((r) => r.copyWith(visibility: value));
  }

  /// What it's called; blank gives it back its default title.
  void setTitle(String title) => _edit(
      (r) => r.copyWith(
          ride: r.ride.copyWith(
              title: title.trim().isEmpty ? r.defaultTitle : title.trim())),
      soon: true);

  /// What the rider wants to say about it.
  void setJournal(String text) =>
      _edit((r) => r.copyWith(ride: r.ride.copyWith(journal: text)),
          soon: true);

  /// Credits it to [bike] instead (and the next ride starts with it).
  void setBike(BikeRecord bike) {
    _edit((r) => r.copyWith(
          ride: r.ride.copyWith(bikeId: bike.id, bikeName: bike.name),
          bikePhotoUrl: bike.photoUrl,
          bikeKind: bike.kind,
        ));
    ref.read(pickedBikeIdProvider.notifier).pick(bike.id);
  }

  /// Whether its ride card is posted with it. Attached, the card itself
  /// follows ([setCard]); taken off, it goes now.
  void setAttachCard(bool attach) {
    final ride = state;
    if (ride == null) return;
    if (attach) {
      state = ride.copyWith(attachCard: true);
    } else {
      unawaited(setCard(null));
    }
  }

  /// Posts [jpeg] as its ride card, or takes the card off (null).
  Future<void> setCard(Uint8List? jpeg) async {
    final gen = _gen;
    final ride = state;
    if (ride == null) return;
    state = ride.copyWith(attachCard: jpeg != null);
    await _saving;
    final saved = state?.saved;
    if (!ref.mounted || gen != _gen || saved == null) return;
    try {
      final updated =
          await ref.read(rideRepositoryProvider).setCard(saved, jpeg);
      if (ref.mounted && gen == _gen) {
        state = state?.copyWith(saved: updated);
      }
    } catch (e) {
      debugPrint('Couldn\'t change the ride card: $e');
    }
  }

  /// Adds photos and videos to the ride: kept on the phone until it
  /// uploads, then into its journal, each where it was taken on the route
  /// when it says.
  Future<AddedMedia> addMedia(List<XFile> files) async {
    var added = 0, unplaced = 0, skipped = 0;
    final localId = state?.ride.localId;
    for (final file in files) {
      final ride = state;
      if (ride == null || ride.ride.localId != localId) break;
      try {
        final picked = await JournalRepository.prepare(file, ride.ride.points);
        if (picked == null) {
          skipped++;
          continue;
        }
        final media = PendingMedia(
          id: const Uuid().v4(),
          extension: picked.extension,
          lat: picked.lat,
          lng: picked.lng,
          takenAt: picked.takenAt,
        );
        await ref
            .read(localRideStoreProvider)
            .saveMedia(localId!, media, picked.bytes);
        if (!ref.mounted || state?.ride.localId != localId) break;
        _edit((r) =>
            r.copyWith(ride: r.ride.copyWith(media: [...r.ride.media, media])));
        added++;
        if (!picked.placed) unplaced++;
      } catch (e) {
        debugPrint('Couldn\'t add a photo to the ride: $e');
        skipped++;
      }
    }
    return (added: added, unplaced: unplaced, skipped: skipped);
  }

  Future<void> removeMedia(PendingMedia media) async {
    final ride = state;
    if (ride == null) return;
    state = ride.copyWith(
        ride: ride.ride.copyWith(media: [
      for (final m in ride.ride.media)
        if (m.id != media.id) m
    ]));
    if (state!.saved == null) {
      _keepDraft(state!);
      unawaited(ref
          .read(localRideStoreProvider)
          .deleteMedia(ride.ride.localId, media));
      return;
    }
    try {
      await ref.read(rideRepositoryProvider).removeMedia(state!.saved!, media);
    } catch (e) {
      debugPrint('Couldn\'t remove a photo: $e');
    }
  }

  /// RESUME: the ride goes back to [rideRecorderProvider] (see
  /// [RideRecorder.resumeFinished]), which keeps it as the ride in progress
  /// again. Once saved, it stays saved, and is brought up to date when it's
  /// finished again.
  void handBack() {
    _gen++;
    _pushTimer?.cancel();
    ref.read(localRideStoreProvider).clearDraft().catchError(
        (Object e) => debugPrint('Couldn\'t clear the unsaved ride: $e'));
    state = null;
  }

  /// DONE: on to the next ride.
  void close() {
    final ride = state;
    // Typing not sent yet goes now.
    if (_pushTimer?.isActive ?? false) {
      _pushTimer!.cancel();
      if (ride?.saved != null) unawaited(_send(ride!));
    }
    _gen++;
    _picked = null;
    state = null;
  }

  /// DISCARD: the ride goes, saved or not, with the photos added to it.
  /// Throws if an uploaded ride can't be deleted (offline). Leaves the page
  /// to [close] it once it has moved to Home, so the Record page's bike
  /// chooser doesn't flash up in between.
  Future<void> discard() async {
    final ride = state;
    if (ride == null) return;
    await _saving;
    final saved = state?.saved;
    final store = ref.read(localRideStoreProvider);
    if (saved != null) {
      await ref.read(rideRepositoryProvider).deleteSavedRide(saved);
    } else {
      await store.clearDraft().catchError(
          (Object e) => debugPrint('Couldn\'t clear the unsaved ride: $e'));
      await store.deleteAllMedia(ride.ride.localId);
    }
  }
}
