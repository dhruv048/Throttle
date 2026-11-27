import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_identity.dart';
import '../format.dart';
import '../providers/rider.dart';
import '../theme.dart';
import '../widgets/throttle_mark.dart';
import '../widgets/ui.dart';
import 'pro.dart';
import 'store.dart';

/// "Upgrade to unlock": what [feature] is, then Upgrade (on to the Pro
/// page) or Nevermind. Used wherever a free rider reaches something Pro.
Future<void> showUpgradeSheet(BuildContext context, ProFeature feature) async {
  final upgrade = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    // As tall as it needs (large text included), scrolling past that.
    isScrollControlled: true,
    builder: (_) => _UpgradeSheet(feature),
  );
  if (upgrade == true && context.mounted) await openProScreen(context);
}

/// The Pro page: what Pro unlocks, the price, Upgrade, and a referral code.
/// [welcome]: shown right after signing up, with "Not now".
Future<void> openProScreen(BuildContext context, {bool welcome = false}) =>
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ProScreen(welcome: welcome),
    ));

class _UpgradeSheet extends StatelessWidget {
  const _UpgradeSheet(this.feature);

  final ProFeature feature;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                    color: AppColors.accent, shape: BoxShape.circle),
                child: const Icon(Icons.lock_rounded,
                    color: AppColors.primary, size: 26),
              ),
            ),
            const SizedBox(height: 16),
            Text(Pro.salesOpen ? 'Upgrade to unlock' : 'Coming with Pro',
                textAlign: TextAlign.center, style: displayStyle(size: 26)),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '${feature.title} ',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.foreground)),
                const TextSpan(text: 'is part of '),
                const TextSpan(
                    text: 'Throttle Pro',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.primary)),
                TextSpan(text: '. ${feature.body}'),
              ]),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, height: 1.45, color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(Pro.salesOpen ? 'UPGRADE' : 'SEE WHAT\'S IN PRO',
                    style: displayStyle(
                        size: 18, color: AppColors.primaryForeground)),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Nevermind',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.mutedForeground)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "PRO", small, in orange: beside a Pro rider's name.
class ProBadge extends StatelessWidget {
  const ProBadge({super.key, this.size = 11});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          EdgeInsets.symmetric(horizontal: size * 0.55, vertical: size * 0.18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFFF08A3C), AppColors.primary]),
        borderRadius: BorderRadius.circular(size * 0.5),
      ),
      child: Text('PRO',
          style: TextStyle(
              fontFamily: 'Inter',
              fontSize: size,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: size * 0.08,
              color: Colors.white)),
    );
  }
}

/// The Pro page (one template, everywhere): what Pro unlocks, $15.99 a
/// year, Upgrade, and a referral code. A Pro rider sees until when, and
/// how to manage the subscription.
class ProScreen extends ConsumerStatefulWidget {
  const ProScreen({super.key, this.welcome = false});

  final bool welcome;

  @override
  ConsumerState<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends ConsumerState<ProScreen> {
  bool _busy = false;
  String? _error;
  bool _codeOpen = false;
  final _code = TextEditingController();
  bool _redeeming = false;
  String? _codeError;

  /// The yearly subscription as the store prices it here; null until it
  /// loads (or without a store).
  ProOffer? _offer;

  /// Back from Apple's code sheet (or the store's own pages): ask again.
  late final _lifecycle = AppLifecycleListener(onResume: () {
    _check();
    unawaited(ref.read(proStoreProvider).refresh());
  });

  ProStore get _store => ref.read(proStoreProvider);

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
    unawaited(_loadOffer());
  }

  Future<void> _loadOffer() async {
    final offer = await _store.offer();
    if (mounted) setState(() => _offer = offer);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _code.dispose();
    super.dispose();
  }

  void _check() => ref.invalidate(myProfileProvider);

  /// Runs a store action with the button busy, showing what went wrong.
  Future<void> _storeAction(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on StoreException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Store action failed: $e');
      if (mounted) setState(() => _error = 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String get _storeName =>
      ProStore.offerCodes ? 'the App Store' : 'Google Play';

  /// The store's purchase sheet for the yearly subscription.
  Future<void> _upgrade() => _storeAction(() async {
        if (!_store.available) {
          throw const StoreException(
              'Upgrading isn\'t available yet. Please try again later.');
        }
        final offer = _offer ?? await _store.offer();
        if (offer == null) {
          throw StoreException(
              'Couldn\'t load Pro from $_storeName. Check your connection '
              'and try again.');
        }
        if (await _store.buy(offer)) _check();
      });

  /// Restore purchases: Pro bought before, on this account in the store.
  Future<void> _restore() => _storeAction(() async {
        if (!_store.available) {
          throw const StoreException('Purchases aren\'t available yet.');
        }
        if (await _store.restore()) {
          _check();
        } else {
          throw StoreException('No Pro purchase found on $_storeName.');
        }
      });

  /// The store's page to cancel (any time) or change the subscription.
  Future<void> _manage(String url) => _storeAction(() async {
        final opened = await launchUrl(Uri.parse(url),
            mode: LaunchMode.externalApplication);
        if (!opened) {
          throw const StoreException('Couldn\'t open your subscription.');
        }
      });

  /// iPhone: Apple's sheet for an offer code.
  Future<void> _offerCode() => _storeAction(_store.redeemOfferCode);

  Future<void> _redeem() async {
    final code = _code.text.trim();
    if (code.isEmpty || _redeeming) return;
    hideKeyboard();
    setState(() {
      _redeeming = true;
      _codeError = null;
    });
    try {
      await ref.read(proRepositoryProvider).redeem(code);
      _check();
      if (mounted) setState(() => _codeOpen = false);
    } on ReferralCodeException catch (e) {
      if (mounted) setState(() => _codeError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _codeError = 'Couldn\'t check that code. Try again.');
      }
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider).value;
    final pro = ref.watch(isProProvider);
    final storePro = ref.watch(storeProProvider).value;
    final manageUrl = storePro?.active ?? false ? storePro?.manageUrl : null;
    final price = _offer?.price ?? Pro.price;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.night,
      body: Stack(
        children: [
          // A warm glow behind the title.
          Positioned(
            top: -140,
            right: -120,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  AppColors.primary.withValues(alpha: 0.45),
                  AppColors.primary.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Row(
                    children: [
                      if (!widget.welcome)
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white),
                        ),
                      const Spacer(),
                      if (widget.welcome)
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(pro ? 'Done' : 'Not now',
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white70)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    children: [
                      Row(
                        children: [
                          const ThrottleMark(size: 22, color: Colors.white),
                          const SizedBox(width: 10),
                          const ProBadge(size: 13),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        pro ? 'You\'re Pro.' : 'Ride with Flex',
                        style: displayStyle(size: 40, color: Colors.white)
                            .copyWith(height: 1.04),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        pro
                            ? 'Everything Throttle has is yours'
                                '${profile?.proUntil == null ? '' : ' until ${formatDate(profile!.proUntil!.toLocal())}'}.'
                            : 'Throttle is free to ride. Pro is for riders '
                                'who want all of it.',
                        style: TextStyle(
                            fontSize: 15,
                            height: 1.45,
                            color: Colors.white.withValues(alpha: 0.65)),
                      ),
                      const SizedBox(height: 28),
                      for (final f in const [
                        (Icons.show_chart_rounded, ProFeature.charts),
                        (Icons.style_rounded, ProFeature.cards),
                        (Icons.garage_rounded, ProFeature.garage),
                        (Icons.group_add_rounded, ProFeature.follow),
                      ])
                        _Benefit(icon: f.$1, feature: f.$2, unlocked: pro),
                      const SizedBox(height: 12),
                      if (!pro && Pro.salesOpen) _PriceCard(price: price),
                      if (pro) const _Subscription(),
                      const SizedBox(height: 18),
                      if (!pro && Pro.salesOpen) _codeButton(),
                      if (!pro && Pro.salesOpen)
                        Center(
                          child: TextButton(
                            onPressed: _busy ? null : _restore,
                            child: const Text('Restore purchases',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white54)),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.fromLTRB(24, 12, 24, bottom + 16),
                  decoration: BoxDecoration(
                    color: AppColors.night,
                    border: Border(
                        top: BorderSide(
                            color: Colors.white.withValues(alpha: 0.06))),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 13, color: Color(0xFFFF8A80))),
                        const SizedBox(height: 10),
                      ],
                      // Not on sale yet: what Pro brings, and when.
                      if (!pro && !Pro.salesOpen)
                        const _LaunchingSoon()
                      else
                        SizedBox(
                          height: 58,
                          child: FilledButton(
                            onPressed: _busy
                                ? null
                                : pro
                                    ? (manageUrl == null
                                        ? () => Navigator.pop(context)
                                        : () => _manage(manageUrl))
                                    : _upgrade,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              disabledBackgroundColor:
                                  AppColors.primary.withValues(alpha: 0.5),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18)),
                            ),
                            child: _busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white))
                                : Text(
                                    pro
                                        ? (manageUrl == null
                                            ? 'LET\'S RIDE'
                                            : 'MANAGE SUBSCRIPTION')
                                        : 'UPGRADE TO PRO',
                                    style: displayStyle(
                                        size: 19, color: Colors.white)),
                          ),
                        ),
                      if (!pro && Pro.salesOpen) ...[
                        const SizedBox(height: 10),
                        Text(
                          '$price/${Pro.period}, billed yearly through $_storeName. No commitment, cancel anytime.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.5)),
                        ),
                        const _LegalLinks(),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A code for Pro. iPhone: Apple's offer code sheet (codes made in App
  /// Store Connect). Android: a field for our own codes (referral_codes).
  Widget _codeButton() {
    if (ProStore.offerCodes) {
      return Center(
        child: TextButton.icon(
          onPressed: _busy ? null : _offerCode,
          icon: const Icon(Icons.confirmation_number_outlined,
              size: 18, color: Colors.white70),
          label: const Text('Have a code?',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70)),
        ),
      );
    }
    if (!_codeOpen) {
      return Center(
        child: TextButton.icon(
          onPressed: () => setState(() => _codeOpen = true),
          icon: const Icon(Icons.confirmation_number_outlined,
              size: 18, color: Colors.white70),
          label: const Text('Have a code?',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70)),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.night2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: _codeError != null
                ? const Color(0xFFFF8A80)
                : Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _redeem(),
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Code',
                    border: InputBorder.none,
                    hintStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.35)),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: _redeeming ? null : _redeem,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.night,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _redeeming
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Apply',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          if (_codeError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_codeError!,
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFFFF8A80))),
            ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit(
      {required this.icon, required this.feature, required this.unlocked});

  final IconData icon;
  final ProFeature feature;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: AppColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(feature.title,
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                    ),
                    if (unlocked) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.check_circle_rounded,
                          size: 16, color: Color(0xFF2FB344)),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(feature.body,
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: Colors.white.withValues(alpha: 0.6))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// $15.99 a year (as the store prices it), big.
class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.price});

  final String price;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: AppColors.night2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('YEARLY',
                    style: labelMono(size: 11, color: AppColors.primary)
                        .copyWith(
                            letterSpacing: 1.6, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('No commitment.\nCancel anytime.',
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.65))),
              ],
            ),
          ),
          // Long local prices ("Rs 2,100.00") shrink rather than overflow.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: price,
                    style: displayStyle(size: 34, color: Colors.white)),
                TextSpan(
                    text: ' /${Pro.period}',
                    style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.6))),
              ])),
            ),
          ),
        ],
      ),
    );
  }
}

/// A Pro rider's subscription: renews, or ends, on a date.
class _Subscription extends ConsumerWidget {
  const _Subscription();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProProvider).value;
    final until = ref.watch(myProfileProvider).value?.proUntil;
    final line = store != null && store.active
        ? store.willRenew
            ? 'Renews ${store.expires == null ? 'yearly' : formatDate(store.expires!.toLocal())}'
            : 'Cancelled · Pro until ${formatDate((store.expires ?? until ?? DateTime.now()).toLocal())}'
        : until == null
            ? 'Throttle Pro'
            : 'Pro until ${formatDate(until.toLocal())}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.night2,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(line,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// On the rider's profile: a big "Upgrade to Pro" for a free rider; for a
/// Pro rider, a quiet row to their subscription.
class UpgradeButton extends ConsumerWidget {
  const UpgradeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).value;
    if (profile == null) return const SizedBox.shrink();
    if (ref.watch(isProProvider)) {
      return InkWell(
        onTap: () => openProScreen(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const ProBadge(size: 11),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  profile.proUntil == null
                      ? 'Throttle Pro'
                      : 'Throttle Pro · until ${formatDate(profile.proUntil!.toLocal())}',
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accentForeground),
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.accentForeground),
            ],
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: 'Upgrade to Throttle Pro',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => openProScreen(context),
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1B1D22), AppColors.night],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                    color: AppColors.primary, shape: BoxShape.circle),
                child: const Icon(Icons.bolt_rounded,
                    color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Pro.salesOpen ? 'UPGRADE TO PRO' : 'THROTTLE PRO',
                        style: displayStyle(size: 19, color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(
                        Pro.salesOpen
                            ? 'Charts, every card, unlimited garage · ${Pro.price}/yr'
                            : 'Launching soon · see what\'s coming',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.65))),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Right after signing in, once on this phone: the Pro page, with "Not
/// now". Not for a rider who's already Pro.
Future<void> offerProOnce(BuildContext context, WidgetRef ref) async {
  const key = 'pro_offer_shown';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) == true) return;
    final profile = await ref.read(myProfileProvider.future);
    // Nothing to buy yet: no Pro page pushed on new riders.
    if (!Pro.salesOpen) return;
    if (profile == null || ref.read(isProProvider) || !context.mounted) return;
    await prefs.setBool(key, true);
    if (context.mounted) await openProScreen(context, welcome: true);
  } catch (e) {
    debugPrint('Couldn\'t offer Pro: $e');
  }
}

/// Terms of Use and Privacy Policy, which the stores ask every subscription
/// page to link to.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  @override
  Widget build(BuildContext context) {
    final terms = termsUrl, privacy = privacyPolicyUrl;
    if (terms == null || privacy == null) return const SizedBox.shrink();
    Widget link(String label, Uri url) => TextButton(
          onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
          style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8)),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white.withValues(alpha: 0.5),
                  color: Colors.white.withValues(alpha: 0.5))),
        );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        link('Terms of Use', terms),
        Text('·', style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
        link('Privacy Policy', privacy),
      ],
    );
  }
}

/// In place of the buy button until Pro goes on sale.
class _LaunchingSoon extends StatelessWidget {
  const _LaunchingSoon();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.night2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule_rounded,
              size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Text('THROTTLE PRO · LAUNCHING SOON',
              style: displayStyle(size: 16, color: Colors.white)),
        ],
      ),
    );
  }
}
