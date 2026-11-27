import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/recorder.dart';
import '../services/push.dart';
import '../theme.dart';

const _askedKey = 'location_asked';

/// The first time Home opens on this phone, before location was ever asked
/// for: says why Throttle wants it, then asks. "While using the app" leads
/// on to why "Always" matters (see the Record page's prompt).
Future<void> askForLocationOnce(BuildContext context, WidgetRef ref) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return;
  }
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedKey) == true) return;
    final permission =
        await Geolocator.checkPermission().timeout(const Duration(seconds: 5));
    if (permission != LocationPermission.denied) {
      // Already answered, here or in Settings.
      await prefs.setBool(_askedKey, true);
      return;
    }
    if (!context.mounted) return;
    final allow = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: true,
      builder: (_) => const _AskSheet(
        icon: Icons.near_me_rounded,
        title: 'Turn on location',
        body: 'Throttle uses your location to record rides: distance, speed '
            'and the road you took. It\'s only used while you\'re riding.',
        allow: 'ALLOW LOCATION',
      ),
    );
    await prefs.setBool(_askedKey, true);
    if (allow != true) return;
    final answer = await Geolocator.requestPermission()
        .timeout(const Duration(seconds: 30));
    if (answer == LocationPermission.whileInUse ||
        answer == LocationPermission.always) {
      ref.read(rideRecorderProvider.notifier).locationAllowed();
    }
    // iPhone only: see RideRecorder._asksForBackground.
    if (answer == LocationPermission.whileInUse &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        context.mounted) {
      ref.read(backgroundLocationPromptProvider.notifier).ask();
    }
  } catch (e) {
    debugPrint('Couldn\'t ask for location: $e');
  }
}

class _AskSheet extends StatelessWidget {
  const _AskSheet({
    required this.icon,
    required this.title,
    required this.body,
    required this.allow,
  });

  final IconData icon;
  final String title;
  final String body;
  final String allow;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                  color: AppColors.accent, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.primary, size: 26),
            ),
            const SizedBox(height: 18),
            Text(title, style: displayStyle(size: 28)),
            const SizedBox(height: 8),
            Text(
              body,
              style: const TextStyle(
                  fontSize: 15, height: 1.45, color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(allow,
                    style: displayStyle(
                        size: 18, color: AppColors.primaryForeground)),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text('Not now',
                    style: monoStyle(
                        size: 12,
                        tracking: 0,
                        color: AppColors.mutedForeground)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _notificationsAskedKey = 'notifications_asked';

/// After location, once: notifications, so kudos and new followers reach
/// the rider (sent from Supabase; see `send-push`). Says why first, then
/// the system asks.
Future<void> askForNotificationsOnce(
    BuildContext context, WidgetRef ref) async {
  final push = ref.read(pushProvider);
  if (!Push.supported) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_notificationsAskedKey) == true) return;
    if (await push.status() != PushStatus.notDetermined) {
      await prefs.setBool(_notificationsAskedKey, true);
      return;
    }
    if (!context.mounted) return;
    final allow = await showModalBottomSheet<bool>(
      context: context,
      builder: (_) => const _AskSheet(
        icon: Icons.notifications_active_rounded,
        title: 'Turn on notifications',
        body: 'Hear it when riders give kudos on your rides or start '
            'following you. Nothing else, no spam.',
        allow: 'ALLOW NOTIFICATIONS',
      ),
    );
    await prefs.setBool(_notificationsAskedKey, true);
    if (allow == true) await push.request();
  } catch (e) {
    debugPrint('Couldn\'t ask for notifications: $e');
  }
}
