import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core.dart';
import '../theme.dart';

/// Signs the rider out behind a full-screen veil, so the tap answers at
/// once (signing out takes a second or two), then lands back on the intro.
Future<void> signOutWithVeil(BuildContext context, WidgetRef ref) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    useRootNavigator: true,
    pageBuilder: (_, __, ___) => const SigningOutVeil(),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
  ));
  try {
    await ref.read(authServiceProvider).signOut();
  } finally {
    // The intro takes over from the app underneath; the veil goes with
    // every page above it.
    if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
  }
}

/// Deletes the rider's account (and what's kept of it on this phone)
/// behind the same veil, then lands back on the intro. On failure the veil
/// goes and the error is rethrown, with the rider still signed in.
Future<void> deleteAccountWithVeil(BuildContext context, WidgetRef ref) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final uid = ref.read(currentUserIdProvider);
  unawaited(showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    useRootNavigator: true,
    pageBuilder: (_, __, ___) =>
        const SigningOutVeil(label: 'DELETING ACCOUNT'),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
  ));
  try {
    await ref.read(authServiceProvider).deleteAccount();
  } catch (_) {
    if (navigator.mounted) navigator.pop(); // the veil
    rethrow;
  }
  if (uid != null) {
    try {
      await ref.read(localRideStoreProvider).forgetUser(uid);
    } catch (_) {}
  }
  if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
}

/// Gray, see-through, a spinner and "Signing out" (or [label]).
class SigningOutVeil extends StatelessWidget {
  const SigningOutVeil({super.key, this.label = 'SIGNING OUT'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Material(
        color: AppColors.foreground.withValues(alpha: 0.55),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                    strokeWidth: 2.6, color: Colors.white),
              ),
              const SizedBox(height: 16),
              Text(label,
                  style: labelMono(size: 11, color: Colors.white).copyWith(
                      letterSpacing: 2.2, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
