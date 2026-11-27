import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/rider.dart';
import '../theme.dart';
import '../usernames.dart';
import 'ui.dart';

/// Where a username being typed stands.
enum UsernameCheck {
  /// Not a username yet: too short, or empty.
  invalid,

  /// Waiting to look it up.
  checking,

  /// Free to take.
  available,

  /// Already the rider's: their username now, or the one they reserved.
  yours,

  /// Another rider's.
  taken,

  /// Someone else reserved it when they pre-registered.
  reserved,

  /// Couldn't be looked up (offline, say). Saving finds out.
  unknown;

  bool get canSave => this == available || this == yours || this == unknown;
}

/// A @username field that looks the name up as it's typed (after a short
/// pause) and says whether it can be had. [current] and [reserved] are the
/// rider's own, so they aren't looked up.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({
    super.key,
    required this.controller,
    this.current,
    this.reserved,
    this.onCheck,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.enabled = true,
    this.soft = false,
  });

  final TextEditingController controller;

  /// The sign-up look: a sentence-case label instead of the mono caps one,
  /// and a shorter box.
  final bool soft;

  /// The rider's username now.
  final String? current;

  /// The username the rider reserved when they pre-registered, if any.
  final String? reserved;

  /// Told whenever where the name stands changes.
  final ValueChanged<UsernameCheck>? onCheck;

  /// When the rider edits the name (not when it's set in code).
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final bool autofocus;
  final bool enabled;

  /// How long typing pauses before the name is looked up.
  static const lookupDelay = Duration(milliseconds: 400);

  @override
  ConsumerState<UsernameField> createState() => _UsernameFieldState();
}

class _UsernameFieldState extends ConsumerState<UsernameField> {
  Timer? _pause;

  /// The name being looked up: what's typed, once typing pauses.
  late String _lookup = normalizeUsername(widget.controller.text);
  UsernameCheck? _told;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(covariant UsernameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
      _onText();
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    final name = normalizeUsername(widget.controller.text);
    _pause?.cancel();
    if (name == _lookup) return setState(() {});
    _pause = Timer(UsernameField.lookupDelay, () {
      if (mounted) setState(() => _lookup = name);
    });
    setState(() {}); // shows "checking" meanwhile
  }

  UsernameCheck _checkOf(String name) {
    if (usernameProblem(name) != null) return UsernameCheck.invalid;
    if (name == widget.current || name == widget.reserved) {
      return UsernameCheck.yours;
    }
    if (name != _lookup) return UsernameCheck.checking;
    final status = ref.watch(usernameStatusProvider(name));
    if (status.isLoading) return UsernameCheck.checking;
    if (status.hasError) return UsernameCheck.unknown;
    return switch (status.requireValue) {
      UsernameStatus.available => UsernameCheck.available,
      UsernameStatus.taken => UsernameCheck.taken,
      UsernameStatus.reserved => UsernameCheck.reserved,
      UsernameStatus.invalid => UsernameCheck.invalid,
    };
  }

  @override
  Widget build(BuildContext context) {
    final name = normalizeUsername(widget.controller.text);
    final check = _checkOf(name);
    if (check != _told) {
      _told = check;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _told == check) widget.onCheck?.call(check);
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: widget.soft
              ? const EdgeInsets.fromLTRB(16, 10, 14, 2)
              : const EdgeInsets.fromLTRB(16, 12, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              widget.soft
                  ? const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text('Username', style: softFieldLabel),
                    )
                  : const LabelMono('Username'),
              Row(
                children: [
                  Text('@',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: AppColors.mutedForeground
                              .withValues(alpha: 0.8))),
                  const SizedBox(width: 2),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      enabled: widget.enabled,
                      autofocus: widget.autofocus,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newUsername],
                      textInputAction: TextInputAction.done,
                      onChanged: widget.onChanged,
                      onSubmitted: (_) => widget.onSubmitted?.call(),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[a-zA-Z0-9_]')),
                        const LowerCaseTextFormatter(),
                        LengthLimitingTextInputFormatter(usernameMaxLength),
                      ],
                      decoration: InputDecoration(
                        hintText: 'death_rider',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                            vertical: widget.soft ? 6 : 10),
                        hintStyle: TextStyle(
                            color: AppColors.mutedForeground
                                .withValues(alpha: 0.6)),
                      ),
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: switch (check) {
                      UsernameCheck.checking => const Padding(
                          padding: EdgeInsets.all(3),
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.mutedForeground),
                        ),
                      UsernameCheck.available ||
                      UsernameCheck.yours =>
                        const Icon(Icons.check_circle,
                            color: AppColors.success, size: 22),
                      UsernameCheck.taken ||
                      UsernameCheck.reserved =>
                        const Icon(Icons.cancel,
                            color: AppColors.danger, size: 22),
                      _ => null,
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child:
              _CheckLine(check: check, name: name, reserved: widget.reserved),
        ),
      ],
    );
  }
}

/// What the check found, under the field.
class _CheckLine extends StatelessWidget {
  const _CheckLine({required this.check, required this.name, this.reserved});

  final UsernameCheck check;
  final String name;
  final String? reserved;

  @override
  Widget build(BuildContext context) {
    final (icon, text, color) = switch (check) {
      UsernameCheck.invalid => (
          null,
          usernameProblem(name) ?? 'Not a username',
          AppColors.mutedForeground
        ),
      UsernameCheck.checking => (
          null,
          'Checking @$name…',
          AppColors.mutedForeground
        ),
      UsernameCheck.available => (
          null,
          '@$name is available',
          AppColors.success
        ),
      UsernameCheck.yours when name == reserved => (
          Icons.flag_rounded,
          'Reserved for you when you pre-registered',
          AppColors.primary
        ),
      UsernameCheck.yours => (null, 'This is your username', AppColors.success),
      UsernameCheck.taken => (
          null,
          '@$name is taken. Try another.',
          AppColors.danger
        ),
      UsernameCheck.reserved => (
          null,
          '@$name is reserved by a founding rider. Try another.',
          AppColors.danger
        ),
      UsernameCheck.unknown => (
          null,
          'Couldn\'t check right now. It\'s checked again when you save.',
          AppColors.mutedForeground
        ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            text,
            style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: color,
                fontWeight: color == AppColors.mutedForeground
                    ? FontWeight.w400
                    : FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Change the signed-in rider's username. Returns the saved profile, or
/// null if they left it as it was.
Future<Profile?> showUsernameSheet(BuildContext context,
    {required Profile profile}) {
  return showModalBottomSheet<Profile>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    builder: (_) => _UsernameSheet(profile: profile),
  );
}

class _UsernameSheet extends ConsumerStatefulWidget {
  const _UsernameSheet({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends ConsumerState<_UsernameSheet> {
  late final _name = TextEditingController(text: widget.profile.username ?? '');
  var _check = UsernameCheck.yours;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _changed =>
      normalizeUsername(_name.text) != (widget.profile.username ?? '');

  Future<void> _save() async {
    if (_saving) return;
    if (!_changed) return Navigator.pop(context);
    if (!_check.canSave) return;
    final name = normalizeUsername(_name.text);
    hideKeyboard();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile =
          await ref.read(myProfileProvider.notifier).claimUsername(name);
      if (mounted) Navigator.pop(context, profile);
    } on UsernameUnavailableException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn\'t change your username: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reserved = ref.watch(myReservedUsernameProvider).value;
    final typed = normalizeUsername(_name.text);
    final offerReserved = reserved != null &&
        reserved != typed &&
        reserved != widget.profile.username;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 24, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LabelMono('Account'),
            const SizedBox(height: 4),
            Text('Change username', style: displayStyle(size: 26)),
            const SizedBox(height: 8),
            const Text(
              'Riders find, follow and tag you by it. Your old username '
              'becomes free for anyone to take.',
              style: TextStyle(
                  fontSize: 14, height: 1.4, color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 16),
            UsernameField(
              controller: _name,
              current: widget.profile.username,
              reserved: reserved,
              autofocus: true,
              enabled: !_saving,
              onCheck: (c) => setState(() => _check = c),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: _save,
            ),
            if (offerReserved)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _name.text = reserved;
                            _error = null;
                          }),
                  icon: const Icon(Icons.flag_rounded, size: 16),
                  label: Text('Use your reserved @$reserved'),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style:
                      const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed:
                    _saving || !_changed || !_check.canSave ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text('SAVE USERNAME',
                        style: displayStyle(size: 18, color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
