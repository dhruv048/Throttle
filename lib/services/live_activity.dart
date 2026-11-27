import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers/recorder.dart';
import '../providers/rider.dart';
import '../providers/settings.dart';

/// The ride on the iPhone's Lock Screen and Dynamic Island while it records
/// (an iOS Live Activity; see ios/RideActivity). Nothing elsewhere.
///
/// It's all on the phone: the activity is started and updated from here,
/// and its clock ticks by itself, so updates go only when something shown
/// changes, at most every few seconds. No database rows, no pushes.
class LiveActivity {
  LiveActivity([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('throttle/live_activity');

  final MethodChannel _channel;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> start(Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<bool>('start', args) ?? false;
    } catch (e) {
      debugPrint('Live Activity didn\'t start: $e');
      return false;
    }
  }

  Future<void> update(Map<String, Object?> args) => _call('update', args);

  Future<void> photo(Uint8List bytes) => _call('photo', {'bytes': bytes});

  Future<void> end() => _call('end');

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (e) {
      debugPrint('Live Activity $method failed: $e');
    }
  }
}

final liveActivityChannelProvider =
    Provider<LiveActivity>((_) => LiveActivity());

/// Keeps the Live Activity in step with [rideRecorderProvider]: on at
/// START, updated as the ride goes, gone at FINISH.
final rideLiveActivityProvider = Provider<void>((ref) {
  if (!LiveActivity.supported) return;
  final live = ref.watch(liveActivityChannelProvider);
  var on = false;

  Map<String, Object?>? sent;

  /// After an update, the next waits this long (iOS limits how often an
  /// activity may change); what changes meanwhile goes when it's over.
  const every = Duration(seconds: 3);
  Timer? cooling;
  var pending = false;
  var photos = 0;

  Map<String, Object?> content(Recording r) {
    final units = ref.read(unitsProvider);
    final paused = r.status == RideStatus.paused;
    return {
      'distance': units.fixed(r.km, units.distance(r.km) < 10 ? 2 : 1),
      'distanceUnit': units.distanceUnit,
      'speed': '${units.speed(r.speedKmh).round()}',
      'speedUnit': units.speedUnit,
      'secs': r.secs,
      // Waiting for the rider to move off: the clock hasn't started.
      'running': !paused && !r.autoPaused && !r.waitingToMove,
      'elapsed': clock(r.secs),
      'paused': paused,
      'autoPaused': r.autoPaused,
      'photos': r.photos.length,
      'photoVersion': r.photos.length,
    };
  }

  /// What changes enough to send: not the clock, which ticks by itself.
  bool differs(Map<String, Object?> a, Map<String, Object?> b) {
    for (final key in a.keys) {
      if (key == 'secs' || key == 'elapsed') continue;
      if (a[key] != b[key]) return true;
    }
    return false;
  }

  void send(Recording r) {
    final next = content(r);
    final last = sent;
    if (last != null && !differs(next, last)) return;
    // A pause, a stop or a photo shows at once; distance and speed at most
    // every few seconds.
    final urgent = last == null ||
        next['paused'] != last['paused'] ||
        next['autoPaused'] != last['autoPaused'] ||
        next['running'] != last['running'] ||
        next['photos'] != last['photos'];
    if (!urgent && cooling != null) {
      pending = true;
      return;
    }
    sent = next;
    pending = false;
    unawaited(live.update(next));
    cooling?.cancel();
    cooling = Timer(every, () {
      cooling = null;
      if (pending && on) send(ref.read(rideRecorderProvider));
    });
  }

  ref.listen<Recording>(rideRecorderProvider, (_, r) async {
    if (r.status == RideStatus.idle) {
      cooling?.cancel();
      cooling = null;
      pending = false;
      if (on) {
        on = false;
        sent = null;
        photos = 0;
        await live.end();
      }
      return;
    }
    if (!on) {
      on = true;
      final bike = ref.read(selectedBikeProvider);
      final args = content(r);
      sent = args;
      cooling?.cancel();
      cooling = Timer(every, () {
        cooling = null;
        if (pending && on) send(ref.read(rideRecorderProvider));
      });
      final started = await live.start({
        ...args,
        'vehicleName': bike?.name ?? 'Ride',
        'vehicle': bike?.kind.dbValue ?? 'bike',
      });
      // Not now (Live Activities off, say): try again on the next change.
      if (!started) {
        on = false;
        sent = null;
        return;
      }
    }
    if (r.photos.length != photos) {
      photos = r.photos.length;
      if (r.photos.isNotEmpty) await live.photo(r.photos.last.bytes);
    }
    send(r);
  });
  ref.onDispose(() {
    cooling?.cancel();
    if (on) unawaited(live.end());
  });
});
