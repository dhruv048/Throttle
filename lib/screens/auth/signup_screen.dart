import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../providers/rider.dart';
import '../../providers/settings.dart';
import '../../providers/signup.dart';
import '../../theme.dart';
import '../../units.dart';
import '../../usernames.dart';
import '../../widgets/country_flag.dart';
import '../../widgets/bike_photo.dart';
import '../../widgets/country_picker.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/rider_avatar.dart';
import '../../widgets/sign_out.dart';
import '../../widgets/ui.dart';
import '../../widgets/username_field.dart';

/// After the intro, before signing up: three pages, like the intro's.
/// How riders see you (username and country), what you drive (a motorcycle
/// or a car), and your units. Kept as a [SignupDraft] and saved to the
/// profile once the rider signs up ([onDone]).
///
/// The same pages set up a rider who signed in before setting up (from
/// "Already riding with us? Sign in", with a new account): with [account],
/// their username so far (or the one they reserved) comes pre-filled, and
/// finishing saves the draft, which [FinishSignup] applies like any other.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({
    super.key,
    this.onDone,
    this.onBack,
    this.onSignIn,
    this.account,
    this.initialError,
    this.active = true,
  });

  /// Signed in already, to this profile, which isn't set up yet.
  final Profile? account;

  /// Shown from the start, e.g. the username was taken meanwhile.
  final String? initialError;

  /// On screen, rather than kept underneath the sign-in page (so going back
  /// from there lands on the page the rider left).
  final bool active;

  /// Filled in: on to signing up.
  final VoidCallback? onDone;

  /// Back to the intro, from the first page (none: no way back).
  final VoidCallback? onBack;

  /// A rider who already has an account: straight to signing in.
  final VoidCallback? onSignIn;

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

enum _Page { you, vehicle, units }

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _pages = PageController();
  final _username = TextEditingController();
  final _vehicle = TextEditingController();
  var _page = _Page.you;
  var _check = UsernameCheck.invalid;

  /// Nepal unless the rider picks another.
  String? _country = 'NP';
  var _kind = VehicleKind.bike;

  /// Picked the yacht. We don't do yachts.
  bool _yacht = false;
  PickedPhoto? _photo;

  /// Their profile photo; initials without one.
  PickedPhoto? _avatar;
  late String? _error = widget.initialError;

  /// The username a signed-in rider reserved when pre-registering.
  String? _reserved;
  bool _typedUsername = false;

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    if (account != null) {
      _username.text = account.username ?? '';
      if (account.country != null) _country = account.country;
      // A founding rider's reserved name comes pre-filled (unless they've
      // started typing another).
      ref.listenManual(myReservedUsernameProvider, (_, next) {
        final reserved = next.value;
        if (reserved == null || !mounted) return;
        setState(() {
          _reserved = reserved;
          if (!_typedUsername) _username.text = reserved;
        });
      }, fireImmediately: true);
    }
    // Back from signing in (or a username taken meanwhile): what they
    // filled in is still there.
    final draft = ref.read(signupDraftProvider).value;
    if (draft != null) {
      _typedUsername = true;
      _username.text = draft.username;
      _country = draft.country;
      _kind = draft.vehicleKind;
      _vehicle.text = draft.vehicleName;
      _photo = _kept(draft.vehiclePhotoPath);
      _avatar = _kept(draft.avatarPath);
    }
  }

  /// A photo picked earlier, if its file is still on the phone.
  static PickedPhoto? _kept(String? path) =>
      path != null && File(path).existsSync()
          ? PickedPhoto(XFile(path), File(path).readAsBytesSync())
          : null;

  Future<void> _pickAvatar() async {
    final photo = await pickPhoto(context,
        title: 'Profile photo', cropAspect: 1, cropCircle: true);
    if (photo != null && mounted) setState(() => _avatar = photo);
  }

  /// Asked on Continue once, if there's no photo: true to add one, false
  /// to skip, null if dismissed.
  bool _photoAsked = false;

  Future<bool?> _askForPhoto() {
    final noun = _kind == VehicleKind.car ? 'car' : 'motorcycle';
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        icon: Icon(_kind.icon, size: 36, color: AppColors.primary),
        title: Text('Add a photo of your $noun?'),
        content: Text(
          'It shows in your garage and on your ride cards. You can add one '
          'later too.',
          textAlign: TextAlign.center,
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: const StadiumBorder()),
            child: const Text('Add photo'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickPhoto() async {
    final photo = await pickPhoto(context,
        title: _kind == VehicleKind.car ? 'Car photo' : 'Bike photo',
        cropAspect: BikePhoto.aspectRatio);
    if (photo != null && mounted) setState(() => _photo = photo);
  }

  @override
  void dispose() {
    _pages.dispose();
    _username.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  void _show(_Page page) {
    hideKeyboard();
    setState(() {
      _page = page;
      _error = null;
    });
    _pages.animateToPage(page.index,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic);
  }

  void _back() {
    if (_page == _Page.you) return widget.onBack?.call();
    _show(_Page.values[_page.index - 1]);
  }

  /// What's missing on this page, if anything.
  String? get _problem => switch (_page) {
        _Page.you => (_username.text.trim().isEmpty
                ? 'Choose a username'
                : usernameProblem(normalizeUsername(_username.text))) ??
            (!_check.canSave
                ? switch (_check) {
                    UsernameCheck.taken => 'That username is taken',
                    UsernameCheck.reserved => 'That username is reserved',
                    _ => 'Checking that username…',
                  }
                : _country == null
                    ? 'Choose your country'
                    : null),
        _Page.vehicle => _yacht
            ? 'Pick something with wheels.'
            : _vehicle.text.trim().isEmpty
                ? 'Name your ${_kind.noun}'
                : null,
        _Page.units => null,
      };

  Future<void> _next() async {
    final problem = _problem;
    if (problem != null) return setState(() => _error = problem);
    // No photo of the vehicle yet: offer one, once, before moving on.
    if (_page == _Page.vehicle && !_yacht && _photo == null && !_photoAsked) {
      _photoAsked = true;
      hideKeyboard();
      final add = await _askForPhoto();
      if (!mounted || add == null) return;
      if (add) {
        await _pickPhoto();
        // Changed their mind in the picker: stay, the photo box is there.
        if (!mounted || _photo == null) return;
      }
    }
    if (_page != _Page.units) return _show(_Page.values[_page.index + 1]);
    hideKeyboard();
    await ref.read(signupDraftProvider.notifier).save(SignupDraft(
          username: normalizeUsername(_username.text),
          country: _country!,
          vehicleKind: _kind,
          vehicleName: _vehicle.text.trim(),
          vehiclePhotoPath: _photo?.file.path,
          avatarPath: _avatar?.file.path,
        ));
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _Page.units;
    final signedIn = widget.account != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.active) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      OnboardingStepBar(
                        step: _page.index,
                        of: _Page.values.length,
                        onBack: _page == _Page.you && widget.onBack == null
                            ? null
                            : _back,
                      ),
                      Expanded(
                        // Squarer cards and fields on these pages.
                        child: CardRadius(
                          radius: _radius,
                          child: PageView(
                            controller: _pages,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              _youPage(),
                              _vehiclePage(),
                              _unitsPage()
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              alignment: Alignment.topCenter,
                              child: _error == null
                                  ? const SizedBox(width: double.infinity)
                                  : Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: Text(_error!,
                                          style: const TextStyle(
                                              color: AppColors.danger,
                                              fontSize: 13)),
                                    ),
                            ),
                            SizedBox(
                              height: 54,
                              child: FilledButton(
                                onPressed: _next,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: const StadiumBorder(),
                                ),
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 200),
                                  child: Row(
                                    key: ValueKey(last),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        !last
                                            ? 'Continue'
                                            : signedIn
                                                ? 'Let\'s ride'
                                                : 'Create account',
                                        style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w600),
                                      ),
                                      if (!last) ...[
                                        const SizedBox(width: 8),
                                        const Icon(Icons.arrow_forward_rounded,
                                            size: 20),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (signedIn)
                              Center(
                                child: TextButton(
                                  onPressed: () =>
                                      signOutWithVeil(context, ref),
                                  child: const Text(
                                    'Sign out / switch account',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.mutedForeground),
                                  ),
                                ),
                              )
                            else
                              Center(
                                child: TextButton(
                                  onPressed: widget.onSignIn,
                                  child: const Text.rich(
                                    TextSpan(children: [
                                      TextSpan(
                                          text: 'Already riding with us? '),
                                      TextSpan(
                                          text: 'Sign in',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.primary)),
                                    ]),
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.foreground),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(String title, String body) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: displayStyle(size: 36).copyWith(height: 1.08)),
          const SizedBox(height: 12),
          Text(body,
              style: const TextStyle(
                  fontSize: 16,
                  height: 1.45,
                  color: AppColors.mutedForeground)),
          const SizedBox(height: 24),
        ],
      );

  Widget _scroll(List<Widget> children) => ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        children: children,
      );

  /// Username and country, with the card other riders will see.
  Widget _youPage() {
    final name = normalizeUsername(_username.text);
    return _scroll([
      _title('Claim your\nUsername', 'Your username is how riders find you.'),
      if (_reserved != null) ...[
        _FoundingBanner(username: _reserved!),
        const SizedBox(height: 16),
      ],
      UsernameField(
        controller: _username,
        soft: true,
        // Signed in: their username so far, and the one they reserved,
        // are theirs.
        current: widget.account?.username,
        reserved: _reserved,
        onCheck: (c) => setState(() => _check = c),
        onChanged: (_) => setState(() {
          _typedUsername = true;
          _error = null;
        }),
        onSubmitted: _next,
      ),
      const SizedBox(height: 14),
      CountryField(
        country: _country,
        soft: true,
        onChanged: (c) => setState(() {
          _country = c;
          _error = null;
        }),
      ),
      const SizedBox(height: 14),
      _AvatarField(photo: _avatar, onTap: _pickAvatar),
      const SizedBox(height: 24),
      const Text('Preview',
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.foreground)),
      const SizedBox(height: 8),
      _Tinted(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _avatar != null
                ? _PhotoCircle(_avatar!, size: 48)
                : RiderAvatar(
                    initials:
                        Profile(id: '', username: name.isEmpty ? '?' : name)
                            .initials,
                    size: 48,
                  ),
            const SizedBox(width: 14),
            Expanded(
              child: NameWithFlag(
                name.isEmpty ? '@username' : '@$name',
                country: _country,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                flagSize: 24,
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  /// A motorcycle or a car (or, apparently, a yacht), its photo and name.
  Widget _vehiclePage() {
    final car = _kind == VehicleKind.car;
    Widget tile({
      required bool selected,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) =>
        Expanded(
          child: _ChoiceTile(
            selected: selected,
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
            child: Column(
              children: [
                Icon(icon, size: 36, color: AppColors.foreground),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.foreground)),
                ),
              ],
            ),
          ),
        );
    return _scroll([
      _title('What do you\ndrive?', 'Pick one, you can add more later.'),
      Row(
        children: [
          for (final kind in VehicleKind.values) ...[
            tile(
              selected: !_yacht && _kind == kind,
              icon: kind.icon,
              label: kind.label,
              onTap: () => setState(() {
                _kind = kind;
                _yacht = false;
                _error = null;
              }),
            ),
            const SizedBox(width: 12),
          ],
          tile(
            selected: _yacht,
            icon: Icons.sailing_rounded,
            label: 'Yacht',
            onTap: () {
              hideKeyboard();
              setState(() {
                _yacht = true;
                _error = null;
              });
            },
          ),
        ],
      ),
      const SizedBox(height: 24),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        child: _yacht
            ? const _YachtNotice(key: ValueKey('yacht'))
            : Column(
                key: const ValueKey('vehicle'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(car ? 'Your car' : 'Your motorcycle',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.foreground)),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _vehicle,
                    hint: car ? 'Toyota GR86' : 'Yamaha MT-15',
                    capitalize: true,
                    onChanged: () => setState(() => _error = null),
                  ),
                  const SizedBox(height: 16),
                  _PhotoSlot(
                    photo: _photo,
                    icon: _kind.icon,
                    label: car
                        ? 'Add a photo of your car'
                        : 'Add a photo of your motorcycle',
                    onTap: _pickPhoto,
                  ),
                ],
              ),
      ),
    ]);
  }

  /// Kilometres or miles: set straight away, so the rest of the app reads
  /// the same.
  Widget _unitsPage() {
    final units = ref.watch(unitsProvider);
    return _scroll([
      _title(
          'Pick your\nunits',
          'How distances and speeds read everywhere. You can switch any time '
              'in Settings.'),
      for (final u in Units.values) ...[
        if (u != Units.values.first) const SizedBox(height: 14),
        _ChoiceTile(
          selected: units == u,
          onTap: () => ref.read(unitsProvider.notifier).set(u),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Row(
            children: [
              Icon(u == Units.metric ? Icons.route_rounded : Icons.speed,
                  size: 34, color: AppColors.foreground),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u == Units.metric ? 'KILOMETRES' : 'MILES',
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.foreground)),
                    const SizedBox(height: 4),
                    Text('${u.distanceUnit} · ${u.speedUnit}',
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.mutedForeground)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ]);
  }
}

/// How round the cards and fields on these pages are.
const _radius = 8.0;

/// A soft peach card, for what's optional or a preview.
class _Tinted extends StatelessWidget {
  const _Tinted({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(_radius),
        ),
        child: child,
      );
}

/// A card to pick: ringed in orange, with a tick on its corner, once
/// picked.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.selected,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
  });

  final bool selected;
  final EdgeInsets padding;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: double.infinity,
              padding: padding,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(_radius),
                boxShadow: [
                  BoxShadow(
                    color: (selected ? AppColors.primary : Colors.black)
                        .withValues(alpha: selected ? 0.12 : 0.05),
                    blurRadius: selected ? 14 : 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              // Over the card, so picking it doesn't shift what's inside.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_radius),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: child,
            ),
            Positioned(
              top: -8,
              right: -8,
              child: AnimatedScale(
                scale: selected ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                curve: selected ? Curves.easeOutBack : Curves.easeIn,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(Icons.check_rounded,
                      size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    this.capitalize = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final bool capitalize;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged == null ? null : (_) => onChanged!(),
        textCapitalization:
            capitalize ? TextCapitalization.words : TextCapitalization.none,
        inputFormatters: [
          if (capitalize) const CapitalizeFirstFormatter(),
        ],
        decoration: InputDecoration(
          hintText: hint,
          border: InputBorder.none,
          hintStyle: TextStyle(
              color: AppColors.mutedForeground.withValues(alpha: 0.7)),
        ),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// The vehicle's photo, the width of the page: tap to add or change.
class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({
    required this.photo,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final PickedPhoto? photo;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    return Semantics(
      button: true,
      label: photo == null ? label : 'Change photo',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          height: 170,
          child: photo != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(_radius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Shown whole, however it was framed.
                      BikePhoto(bytes: Uint8List.fromList(photo.bytes)),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit_outlined,
                              size: 16, color: AppColors.foreground),
                        ),
                      ),
                    ],
                  ),
                )
              : _Tinted(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 48, color: const Color(0xFF3A3E47)),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.photo_camera_rounded,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.primary)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text('Optional',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.mutedForeground)),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// What a rider gets for picking the yacht.
class _YachtNotice extends StatelessWidget {
  const _YachtNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: AppColors.night,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Row(
        children: [
          const Icon(Icons.anchor_rounded, color: AppColors.primary, size: 26),
          const SizedBox(width: 12),
          Flexible(
            child: Text('Pure sarcasm.',
                style: displayStyle(size: 24, color: Colors.white)),
          )
        ],
      ),
    );
  }
}

/// A picked photo in a circle.
class _PhotoCircle extends StatelessWidget {
  const _PhotoCircle(this.photo, {required this.size});

  final PickedPhoto photo;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
        child: Image.memory(Uint8List.fromList(photo.bytes),
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true),
      );
}

/// "Add a photo": a camera to tap, then the photo in its circle.
class _AvatarField extends StatelessWidget {
  const _AvatarField({required this.photo, required this.onTap});

  final PickedPhoto? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    return Semantics(
      button: true,
      label: photo == null ? 'Add a profile photo' : 'Change profile photo',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: _Tinted(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          child: Row(
            children: [
              photo != null
                  ? _PhotoCircle(photo, size: 40)
                  : Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.photo_camera_rounded,
                          size: 20, color: Color(0xFF3A3E47)),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  photo == null ? 'Add a photo · optional' : 'Looking good',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.foreground),
                ),
              ),
              Text(photo == null ? 'Add' : 'Change',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Step 1 of 3" over a bar per step, centred, with a way back.
class OnboardingStepBar extends StatelessWidget {
  const OnboardingStepBar(
      {super.key, required this.step, required this.of, this.onBack});

  final int step;
  final int of;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: onBack == null
                  ? null
                  : IconButton(
                      onPressed: onBack,
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Step ${step + 1} of $of',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.foreground),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 220,
                    child: Row(
                      children: [
                        for (var i = 0; i < of; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              height: 4,
                              decoration: BoxDecoration(
                                color: i <= step
                                    ? AppColors.primary
                                    : AppColors.border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 48), // balances Back
          ],
        ),
      ),
    );
  }
}

/// Tells a founding rider their reserved name is waiting.
class _FoundingBanner extends StatelessWidget {
  const _FoundingBanner({required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
                color: AppColors.primary, shape: BoxShape.circle),
            child: const Icon(Icons.flag_rounded,
                size: 18, color: AppColors.primaryForeground),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('FOUNDING RIDER',
                    style:
                        labelMono(size: 10, color: AppColors.accentForeground)
                            .copyWith(
                                letterSpacing: 2, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'You reserved @$username when you pre-registered. It\'s '
                  'yours: keep it, or pick another.',
                  style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: AppColors.accentForeground),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
