import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_identity.dart';
import '../countries.dart';
import '../models/models.dart';
import '../providers/core.dart';
import '../providers/rider.dart';
import '../providers/settings.dart';
import '../theme.dart';
import '../units.dart';
import '../widgets/country_picker.dart';
import '../widgets/photo_picker.dart';
import '../widgets/rider_avatar.dart';
import '../widgets/sign_out.dart';
import '../widgets/ui.dart';
import '../widgets/username_field.dart';
import '../widgets/visibility_picker.dart';

/// The rider's account and the app's settings: name and username, units,
/// who sees new rides, location access, and signing out.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _changeUsername(BuildContext context, Profile profile) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showUsernameSheet(context, profile: profile);
    if (saved?.username != null) {
      messenger.showSnackBar(
          SnackBar(content: Text('You\'re now @${saved!.username}')));
    }
  }

  /// Picks a new profile photo; with one already set, asks whether to
  /// change or remove it first.
  Future<void> _changePhoto(
      BuildContext context, WidgetRef ref, Profile profile) async {
    final messenger = ScaffoldMessenger.of(context);
    var remove = false;
    if (profile.avatarUrl != null) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Profile photo', style: displayStyle(size: 20)),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_outlined),
                  title: const Text('Change photo'),
                  onTap: () => Navigator.pop(ctx, false),
                ),
                ListTile(
                  leading:
                      const Icon(Icons.delete_outline, color: AppColors.danger),
                  title: const Text('Remove photo',
                      style: TextStyle(color: AppColors.danger)),
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ),
        ),
      );
      if (choice == null || !context.mounted) return;
      remove = choice;
    }
    final picked = remove
        ? null
        : await pickPhoto(context,
            title: 'Profile photo', cropAspect: 1, cropCircle: true);
    if (!remove && picked == null) return;
    try {
      await ref.read(myProfileProvider.notifier).setAvatar(picked?.file);
      messenger.showSnackBar(SnackBar(
          content: Text(remove ? 'Photo removed' : 'Profile photo updated')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Couldn\'t save your photo. Try again.')));
    }
  }

  /// Riders who signed up before countries pick theirs, once.
  Future<void> _setCountry(
      BuildContext context, WidgetRef ref, Profile profile) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showCountryPicker(context);
    if (picked == null || !context.mounted) return;
    final confirmed = await confirm(context,
        title: '${flagEmoji(picked)} ${countryName(picked)}?',
        message: 'Your country can\'t be changed once it\'s set.',
        action: 'Set country');
    if (!confirmed) return;
    try {
      await ref.read(myProfileProvider.notifier).edit(country: picked);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Couldn\'t save your country. Try again.')));
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed =
        await confirm(context, title: 'Sign out?', action: 'Sign out');
    if (!confirmed || !context.mounted) return;
    await signOutWithVeil(context, ref);
  }

  /// Asks (typing DELETE to be sure), then deletes the account for good.
  Future<void> _deleteAccount(
      BuildContext context, WidgetRef ref, Profile? profile) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteAccountDialog(pro: profile?.isPro ?? false),
    );
    if (ok != true || !context.mounted) return;
    try {
      await deleteAccountWithVeil(context, ref);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('Couldn\'t delete your account. Check your '
              'connection and try again. ($e)')));
    }
  }

  Future<void> _openLocationSettings(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await Geolocator.openAppSettings();
    } catch (_) {}
    if (!opened) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Couldn\'t open Settings. Find Throttle in your '
              'phone\'s Settings app.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).value;
    final units = ref.watch(unitsProvider);
    final visibility = ref.watch(defaultVisibilityProvider);
    final rideDark = ref.watch(rideDarkProvider);
    final email = ref.watch(supabaseClientProvider).auth.currentUser?.email;

    final username = profile?.username;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Settings', style: displayStyle(size: 20)),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const LabelMono('Profile'),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                children: [
                  _Row(
                    label: 'Profile photo',
                    value:
                        profile?.avatarUrl == null ? 'Add a photo' : 'Change',
                    valueStyle: const TextStyle(
                        fontSize: 13, color: AppColors.mutedForeground),
                    trailing: RiderAvatar(
                        initials: profile?.initials ?? '',
                        photoUrl: profile?.avatarUrl,
                        size: 44),
                    onTap: profile == null
                        ? null
                        : () => _changePhoto(context, ref, profile),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _Row(
                    label: 'Username',
                    value: username == null ? '—' : '@$username',
                    onTap: profile == null
                        ? null
                        : () => _changeUsername(context, profile),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _Row(
                    label: 'Country',
                    value: countryName(profile?.country) == null
                        ? 'Not set'
                        : '${flagEmoji(profile?.country)}  '
                            '${countryName(profile?.country)}',
                    // Set once, then locked.
                    trailing: profile?.country != null
                        ? const Icon(Icons.lock_outline,
                            size: 18, color: AppColors.mutedForeground)
                        : null,
                    onTap: profile == null || profile.country != null
                        ? null
                        : () => _setCountry(context, ref, profile),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const LabelMono('Units'),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Distance and speed',
                      style: TextStyle(fontSize: 14)),
                  const SizedBox(height: 10),
                  UnitsPicker(
                    value: units,
                    onChanged: ref.read(unitsProvider.notifier).set,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const LabelMono('Privacy'),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Who sees your new rides',
                      style: TextStyle(fontSize: 14)),
                  const SizedBox(height: 10),
                  VisibilityPicker(
                    value: visibility,
                    onChanged: ref.read(defaultVisibilityProvider.notifier).set,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${visibilityAudience(visibility)} You can still change '
                    'it for any ride after you save it.',
                    style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColors.mutedForeground),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const LabelMono('App'),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                children: [
                  _Row(
                    label: 'Location access',
                    // Android records with "while using the app" (the
                    // ride's foreground service); iPhones need Always.
                    value: defaultTargetPlatform == TargetPlatform.iOS
                        ? 'Set it to Always so rides keep recording with the '
                            'screen off.'
                        : 'Throttle records rides with "Allow only while '
                            'using the app".',
                    valueStyle: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColors.mutedForeground),
                    trailing: const Icon(Icons.open_in_new,
                        size: 18, color: AppColors.mutedForeground),
                    onTap: () => _openLocationSettings(context),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _Row(
                    label: 'Dark ride screen',
                    value: 'Show the live ride in dark colours.',
                    valueStyle: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColors.mutedForeground),
                    trailing: Switch.adaptive(
                      value: rideDark,
                      activeTrackColor: AppColors.primary,
                      onChanged: ref.read(rideDarkProvider.notifier).set,
                    ),
                    onTap: () =>
                        ref.read(rideDarkProvider.notifier).set(!rideDark),
                  ),
                  for (final (label, url) in [
                    ('Privacy policy', privacyPolicyUrl),
                    ('Terms of use', termsUrl),
                  ])
                    if (url != null) ...[
                      const Divider(height: 1, color: AppColors.border),
                      _Row(
                        label: label,
                        trailing: const Icon(Icons.open_in_new,
                            size: 18, color: AppColors.mutedForeground),
                        onTap: () => launchUrl(url,
                            mode: LaunchMode.externalApplication),
                      ),
                    ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            const LabelMono('Account'),
            const SizedBox(height: 8),
            AppCard(
              child: Column(
                children: [
                  _Row(
                    label: 'Sign out',
                    labelColor: AppColors.primary,
                    value: email == null ? null : 'Signed in as $email',
                    valueStyle: const TextStyle(
                        fontSize: 13, color: AppColors.mutedForeground),
                    trailing: const Icon(Icons.logout,
                        size: 20, color: AppColors.primary),
                    onTap: () => _signOut(context, ref),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  _Row(
                    label: 'Delete account',
                    labelColor: AppColors.danger,
                    value: 'Your rides, bikes, photos and followers, for good.',
                    valueStyle: const TextStyle(
                        fontSize: 13, color: AppColors.mutedForeground),
                    trailing: const Icon(Icons.delete_forever_outlined,
                        size: 20, color: AppColors.danger),
                    onTap: () => _deleteAccount(context, ref, profile),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Delete your account?": what goes, and DELETE typed to enable the
/// button. Pro riders are told their subscription isn't cancelled by it.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.pro});

  final bool pro;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _typed = TextEditingController();

  static const _word = 'DELETE';

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: AppColors.danger),
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This deletes your profile, every ride with its route, photos '
              'and journal, your bikes, kudos, comments and followers. It '
              'can\'t be undone.',
              style: TextStyle(height: 1.4),
            ),
            if (widget.pro) ...[
              const SizedBox(height: 10),
              const Text(
                'Throttle Pro isn\'t cancelled by this: cancel your '
                'subscription first so you aren\'t charged again.',
                style: TextStyle(height: 1.4, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 14),
            const Text('Type $_word to confirm.',
                style:
                    TextStyle(fontSize: 13, color: AppColors.mutedForeground)),
            const SizedBox(height: 6),
            TextField(
              controller: _typed,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(hintText: _word),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        TextButton(
          onPressed: _typed.text.trim().toUpperCase() == _word
              ? () => Navigator.pop(context, true)
              : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Delete account',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

/// A tappable settings row: a label, what it's set to, and a chevron.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    this.value,
    this.valueStyle,
    this.labelColor,
    this.trailing,
    this.onTap,
  });

  final String label;
  final String? value;
  final TextStyle? valueStyle;
  final Color? labelColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 14, color: labelColor)),
                  if (value != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      value!,
                      style: valueStyle ??
                          const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                const Icon(Icons.chevron_right,
                    color: AppColors.mutedForeground),
          ],
        ),
      ),
    );
  }
}

/// Kilometres or miles, as two segments.
class UnitsPicker extends StatelessWidget {
  const UnitsPicker({super.key, required this.value, required this.onChanged});

  final Units value;
  final ValueChanged<Units> onChanged;

  static const _labels = {
    Units.metric: 'Kilometres · km/h',
    Units.imperial: 'Miles · mph',
  };

  @override
  Widget build(BuildContext context) => SegmentedPills(
        options: Units.values,
        value: value,
        onChanged: onChanged,
        label: (u) => _labels[u]!,
      );
}

