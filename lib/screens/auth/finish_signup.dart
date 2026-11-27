import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/core.dart';
import '../../providers/rider.dart';
import '../../providers/signup.dart';
import '../../theme.dart';
import '../../usernames.dart';
import '../../widgets/throttle_mark.dart';
import 'signup_screen.dart';

/// Just signed up: saves what the rider filled in before signing up (their
/// username, country and first vehicle) to their new profile. If the
/// username went to someone else meanwhile, the sign-up pages come back
/// with the rest filled in.
class FinishSignup extends ConsumerStatefulWidget {
  const FinishSignup({super.key, required this.draft});

  final SignupDraft draft;

  @override
  ConsumerState<FinishSignup> createState() => _FinishSignupState();
}

class _FinishSignupState extends ConsumerState<FinishSignup> {
  String? _error;
  String? _usernameTaken;

  @override
  void initState() {
    super.initState();
    _save();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    final d = widget.draft;
    try {
      final profile = ref.read(myProfileProvider).value;
      if (profile?.username != d.username) {
        await ref.read(myProfileProvider.notifier).claimUsername(d.username);
      }
      final saved = await ref.read(authServiceProvider).completeOnboarding(
            username: d.username,
            bikeName: d.vehicleName,
            bikeKind: d.vehicleKind,
            bikeYear: d.vehicleYear,
            country: d.country,
            displayName: profile?.displayName,
            bikePhoto: _photo(d.vehiclePhotoPath),
          );
      // Their photo goes up before Home takes over; without it, initials.
      var withPhoto = saved;
      final avatar = _photo(d.avatarPath);
      if (avatar != null) {
        try {
          withPhoto = await ref
              .read(profileRepositoryProvider)
              .setAvatar(saved, avatar);
        } catch (e) {
          debugPrint('Profile photo upload failed: $e');
        }
      }
      if (!mounted) return;
      ref.read(myProfileProvider.notifier).set(withPhoto);
      await ref.read(signupDraftProvider.notifier).clear();
    } on UsernameUnavailableException catch (e) {
      if (mounted) setState(() => _usernameTaken = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// The picked photo, if its file is still on the phone.
  static XFile? _photo(String? path) =>
      path != null && File(path).existsSync() ? XFile(path) : null;

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final account = ref.read(myProfileProvider).value;
    if (_usernameTaken != null && account != null) {
      // Saving the pages again makes a new draft, and a new FinishSignup.
      return SignupScreen(account: account, initialError: _usernameTaken);
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ThrottleMark(size: 26, color: ThrottleMark.ink),
                const SizedBox(height: 28),
                if (_error == null) ...[
                  Icon(d.vehicleKind.icon, size: 36, color: AppColors.primary),
                  const SizedBox(height: 14),
                  Text('Setting up\nyour garage',
                      textAlign: TextAlign.center,
                      style: displayStyle(size: 30).copyWith(height: 1.05)),
                  const SizedBox(height: 22),
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.4, color: AppColors.primary),
                  ),
                ] else ...[
                  Text('Couldn\'t finish\nsetting up',
                      textAlign: TextAlign.center,
                      style: displayStyle(size: 30).copyWith(height: 1.05)),
                  const SizedBox(height: 10),
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.mutedForeground)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.foreground),
                    child: const Text('Try again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
