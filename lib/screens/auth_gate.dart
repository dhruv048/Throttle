import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core.dart';
import '../providers/rider.dart';
import '../providers/signup.dart';
import '../services/live_activity.dart';
import '../pro/store.dart';
import '../services/push.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import 'auth/intro_screen.dart';
import 'auth/login_screen.dart';
import 'auth/finish_signup.dart';
import 'auth/signup_screen.dart';

/// Signed out: the intro pages, then onboarding (how riders see you, what
/// you drive, your units), then signing up with Apple or Google. A rider
/// who already has an account skips straight to signing in. Shown afresh
/// every time the rider is signed out, so signing out lands on the intro.
class WelcomeFlow extends StatefulWidget {
  const WelcomeFlow({super.key});

  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

enum _Welcome { intro, signup, login }

class _WelcomeFlowState extends State<WelcomeFlow> {
  var _at = _Welcome.intro;

  /// Came to sign in from onboarding (back goes there), not to sign up.
  bool _signingIn = false;

  void _go(_Welcome to) => setState(() => _at = to);

  @override
  Widget build(BuildContext context) {
    final onLogin = _at == _Welcome.login;
    // Onboarding stays built under the sign-in page, so Back from there
    // lands on the page the rider left, as they left it.
    final onboarding = Stack(
      children: [
        SignupScreen(
          active: !onLogin,
          onBack: () => _go(_Welcome.intro),
          onDone: () {
            _signingIn = false;
            _go(_Welcome.login);
          },
          onSignIn: () {
            _signingIn = true;
            _go(_Welcome.login);
          },
        ),
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
                    .animate(animation),
                child: child,
              ),
            ),
            child: onLogin
                ? _SignIn(
                    key: const ValueKey(_Welcome.login),
                    signingIn: _signingIn,
                    onBack: () => _go(_Welcome.signup),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _at == _Welcome.intro
          ? IntroScreen(
              key: const ValueKey(_Welcome.intro),
              onDone: () => _go(_Welcome.signup),
            )
          : KeyedSubtree(key: const ValueKey('onboarding'), child: onboarding),
    );
  }
}

/// The sign-in page. Coming to sign in to an existing account, any half
/// finished sign-up is dropped, so it isn't applied to that account.
class _SignIn extends ConsumerStatefulWidget {
  const _SignIn({super.key, required this.signingIn, required this.onBack});

  final bool signingIn;
  final VoidCallback onBack;

  @override
  ConsumerState<_SignIn> createState() => _SignInState();
}

class _SignInState extends ConsumerState<_SignIn> {
  @override
  void initState() {
    super.initState();
    if (widget.signingIn) {
      Future.microtask(() => ref.read(signupDraftProvider.notifier).clear());
    }
  }

  @override
  Widget build(BuildContext context) => LoginScreen(onBack: widget.onBack);
}

/// Routes unauthenticated / incomplete profiles before the main shell:
/// intro, the sign-up pages and signing in. A rider signed in to an account
/// that isn't set up (they signed in instead of signing up) gets the same
/// sign-up pages; what they fill in is applied by [FinishSignup], as for
/// everyone.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // While a rider is signed in, rides saved on this phone upload and
    // changes made elsewhere stream in.
    ref.watch(rideSyncProvider);
    ref.watch(realtimeProvider);
    // The ride on the Lock Screen while it records (iPhone).
    ref.watch(rideLiveActivityProvider);
    // Notifications reach this phone (once allowed).
    ref.watch(pushRegistrationProvider);
    // Store purchases (Pro) belong to the signed-in rider.
    ref.watch(proStoreSessionProvider);

    if (ref.watch(sessionProvider) == null) return const WelcomeFlow();

    final profile = ref.watch(myProfileProvider);
    if (profile.isLoading && !profile.hasValue) return const PageSkeleton();

    final loaded = profile.value;
    if (loaded == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  profile.hasError
                      ? '${profile.error}'
                      : 'Could not load profile yet. Try again.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref.invalidate(myProfileProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final draft = ref.watch(signupDraftProvider);
    if (!loaded.onboardingCompleted) {
      // Waiting to read what they filled in before signing up.
      if (draft.isLoading && !draft.hasValue) return const PageSkeleton();
      // A new draft (filled in again after a username was taken) starts
      // the saving over.
      if (draft.value case final SignupDraft d) {
        return FinishSignup(key: ObjectKey(d), draft: d);
      }
      return SignupScreen(account: loaded);
    }

    // Signed in to an account that was already set up: nothing to apply.
    if (draft.value != null) {
      Future.microtask(() => ref.read(signupDraftProvider.notifier).clear());
    }
    return child;
  }
}
