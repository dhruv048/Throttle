import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/session.dart';

/// Whether the rider lets Throttle send notifications.
enum PushStatus { granted, denied, notDetermined, unsupported }

/// Push notifications on this phone through Firebase Cloud Messaging:
/// asking permission, and handing the phone's FCM token to Supabase
/// (`register_push_token()`), which sends notifications through the
/// send-push Edge Function. FCM reaches iPhones via APNs (the APNs key is
/// uploaded in the Firebase console) and Android phones directly.
///
/// Firebase reads its settings from ios/Runner/GoogleService-Info.plist
/// and android/app/google-services.json; see [Push.init].
class Push {
  Push([FirebaseMessaging? messaging]) : _messaging = messaging;

  FirebaseMessaging? _messaging;
  FirebaseMessaging get _fcm => _messaging ??= FirebaseMessaging.instance;

  static bool _ready = false;

  /// Whether Firebase started (see [init]) on a phone that can get pushes.
  static bool get supported =>
      _ready &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Starts Firebase, before runApp. Without it (say, a build with no
  /// Firebase config) pushes are off and the rest of the app runs as usual.
  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      // iPhone: show banners even while the app is open.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
              alert: true, badge: true, sound: true);
      _ready = true;
    } catch (e) {
      debugPrint('Firebase didn\'t start, so no push notifications: $e');
    }
  }

  static String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<PushStatus> status() async {
    if (!supported) return PushStatus.unsupported;
    try {
      final settings = await _fcm.getNotificationSettings();
      return switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional =>
          PushStatus.granted,
        // Android has no "not asked yet": before Android 13 asks, it reads
        // as denied. Asking again after a real "no" just returns no.
        AuthorizationStatus.denied =>
          defaultTargetPlatform == TargetPlatform.android
              ? PushStatus.notDetermined
              : PushStatus.denied,
        AuthorizationStatus.notDetermined => PushStatus.notDetermined,
      };
    } catch (_) {
      return PushStatus.unsupported;
    }
  }

  /// The system's prompt; true if allowed. Allowed: registers the token.
  Future<bool> request() async {
    if (!supported) return false;
    try {
      final settings = await _fcm.requestPermission();
      final granted = settings.authorizationStatus ==
              AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (granted) await register();
      return granted;
    } catch (e) {
      debugPrint('Couldn\'t ask for notifications: $e');
      return false;
    }
  }

  void Function(String token, String platform)? _handler;
  StreamSubscription<String>? _refresh;

  /// Fetches this phone's token (it can change) and hands it to [onToken].
  Future<void> register() async {
    if (!supported) return;
    try {
      // iPhone: FCM needs the APNs token first, which arrives a moment
      // after the app registers with Apple.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (var i = 0; i < 20 && await _fcm.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      // The FCM registration token send-push targets. (Deprecated in
      // firebase_messaging 17 for an installation ID used by FCM's newer
      // direct-send, which send-push doesn't use.)
      final token = await _fcm.getToken();
      if (token != null) _handler?.call(token, _platform);
    } catch (e) {
      debugPrint('Couldn\'t get a push token: $e');
    }
  }

  /// Called with each token: from [register], and whenever FCM renews it.
  void onToken(void Function(String token, String platform) handler) {
    _handler = handler;
    if (!supported) return;
    _refresh?.cancel();
    _refresh = _fcm.onTokenRefresh.listen((t) => handler(t, _platform));
  }

  void dispose() {
    _refresh?.cancel();
    _refresh = null;
    _handler = null;
  }
}

final pushProvider = Provider<Push>((ref) {
  final push = Push();
  ref.onDispose(push.dispose);
  return push;
});

/// While a rider is signed in: their phone's token goes to Supabase, so
/// their notifications reach it.
final pushRegistrationProvider = Provider<void>((ref) {
  if (!Push.supported) return;
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return;
  final push = ref.watch(pushProvider);
  final client = ref.watch(supabaseClientProvider);
  push.onToken((token, platform) async {
    try {
      await client.rpc('register_push_token', params: {
        'p_token': token,
        'p_platform': platform,
        // FCM picks Apple's sandbox or production host itself.
        'p_environment': 'production',
      });
    } catch (e) {
      debugPrint('Couldn\'t register for notifications: $e');
    }
  });
  unawaited(() async {
    if (await push.status() == PushStatus.granted) await push.register();
  }());
});
