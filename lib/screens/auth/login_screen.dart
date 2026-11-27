import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/core.dart';
import '../../providers/signup.dart';
import '../../theme.dart';
import '../../widgets/legal_links.dart';
import '../../widgets/throttle_mark.dart';

enum _Provider { apple, google }

/// Signing up (after the onboarding pages) or signing back in: Apple or
/// Google.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.onBack});

  /// Back to the page before, if there is one.
  final VoidCallback? onBack;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  _Provider? _busy;
  String? _error;

  Future<void> _signIn(_Provider provider) async {
    setState(() {
      _busy = provider;
      _error = null;
    });
    try {
      final auth = ref.read(authServiceProvider);
      switch (provider) {
        case _Provider.apple:
          await auth.signInWithApple();
        case _Provider.google:
          await auth.signInWithGoogle();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signingUp = ref.watch(signupDraftProvider).value != null;
    // Apple first on Apple's phones, as Apple asks.
    final providers = defaultTargetPlatform == TargetPlatform.iOS
        ? _Provider.values
        : _Provider.values.reversed.toList();
    // Small phones (iPhone SE and the like): tighter, so the buttons fit
    // under the heading with larger text sizes too.
    final short = MediaQuery.sizeOf(context).height < 700;
    return PopScope(
      canPop: widget.onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack?.call();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 48,
                          child: widget.onBack == null
                              ? null
                              : Transform.translate(
                                  offset: const Offset(-12, 0),
                                  child: IconButton(
                                    onPressed:
                                        _busy == null ? widget.onBack : null,
                                    tooltip: 'Back',
                                    icon: const Icon(Icons.arrow_back_rounded),
                                  ),
                                ),
                        ),
                        SizedBox(height: short ? 0 : 4),
                        const ThrottleMark(size: 26, color: ThrottleMark.ink),
                        SizedBox(height: short ? 16 : 24),
                        Text(signingUp ? 'One last step.' : 'Welcome back.',
                            style: displayStyle(size: short ? 34 : 38)
                                .copyWith(height: 1.05)),
                        const SizedBox(height: 12),
                        Text(
                          signingUp
                              ? 'Create your account to save your profile '
                                  'online.'
                              : 'Sign in to pick up your rides, garage and '
                                  'crew.',
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.45,
                            color: AppColors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // The rider at sunset: edge to edge, fading in at the top
                  // and cut by a sweep at the foot.
                  const Expanded(child: _Sunset()),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error != null) ...[
                          Text(
                            _error!,
                            style: const TextStyle(
                                color: AppColors.danger, fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                        ],
                        for (final p in providers) ...[
                          if (p != providers.first) const SizedBox(height: 12),
                          _ProviderButton(
                            provider: p,
                            busy: _busy == p,
                            onPressed: _busy == null ? () => _signIn(p) : null,
                          ),
                        ],
                        const SizedBox(height: 18),
                        // Right under the sign-in buttons, as both stores ask.
                        const AgreeToTerms(
                            color: AppColors.foreground,
                            linkColor: AppColors.primary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Continue with Apple" (black, as Apple asks) or "Continue with Google"
/// (white).
class _ProviderButton extends StatelessWidget {
  const _ProviderButton(
      {required this.provider, required this.busy, this.onPressed});

  final _Provider provider;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final apple = provider == _Provider.apple;
    final fg = apple ? Colors.white : AppColors.foreground;
    final bg = apple ? Colors.black : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: apple
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            disabledBackgroundColor: bg.withValues(alpha: 0.6),
            disabledForegroundColor: fg.withValues(alpha: 0.6),
            elevation: 0,
            shape: StadiumBorder(
              side: apple
                  ? BorderSide.none
                  : const BorderSide(color: AppColors.border),
            ),
          ),
          child: busy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 24,
                      child: apple
                          ? const Icon(Icons.apple,
                              size: 24, color: Colors.white)
                          : const _GoogleG(),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          apple
                              ? 'Continue with Apple'
                              : 'Continue with Google',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: fg),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Google's "G", in its blue.
class _GoogleG extends StatelessWidget {
  const _GoogleG();

  @override
  Widget build(BuildContext context) => const Text(
        'G',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: Color(0xFF4285F4),
          height: 1,
        ),
      );
}

/// The rider at sunset, filling the room it's given: soft into the white at
/// the top, cut by a sweep at the foot (lower on the left).
class _Sunset extends StatelessWidget {
  const _Sunset();

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const _SweepClipper(),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.white],
          stops: [0, 0.16],
        ).createShader(rect),
        child: Image.asset(
          'assets/onboarding/bike.webp',
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          // The rider sits right of centre: keep them in view.
          alignment: const Alignment(0.35, 0.2),
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const SizedBox(),
        ),
      ),
    );
  }
}

/// Square at the top; the foot sweeps from the bottom-left corner up to a
/// fifth of the way up the right side.
class _SweepClipper extends CustomClipper<Path> {
  const _SweepClipper();

  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    final rise = math.min(h * 0.2, 90.0);
    return Path()
      ..lineTo(w, 0)
      ..lineTo(w, h - rise)
      ..cubicTo(w * 0.7, h - rise * 0.55, w * 0.35, h - rise * 0.1, 0, h)
      ..close();
  }

  @override
  bool shouldReclip(covariant _SweepClipper old) => false;
}
