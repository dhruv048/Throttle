import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/env.dart';
import '../providers/session.dart';

/// Throttle Pro through the stores: Apple In-App Purchase on iPhone, Google
/// Play Billing on Android, both through RevenueCat. RevenueCat checks every
/// purchase with the store and tells Supabase (the revenuecat-webhook
/// function), which keeps `profiles.pro_until`; the app also unlocks the
/// moment the store says yes.
///
/// RevenueCat's public SDK keys (Project settings > API keys), safe to ship.
/// Pass with --dart-define, or fill them in `lib/config/env.dart`.
abstract final class StoreConfig {
  static const appleKey = String.fromEnvironment('REVENUECAT_APPLE_KEY',
      defaultValue: Env.revenueCatAppleKey);
  static const googleKey = String.fromEnvironment('REVENUECAT_GOOGLE_KEY',
      defaultValue: Env.revenueCatGoogleKey);

  /// The RevenueCat entitlement Pro is.
  static const entitlement = 'pro';

  static String? get key => kIsWeb
      ? null
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS ||
          TargetPlatform.macOS =>
            appleKey.isEmpty ? null : appleKey,
          TargetPlatform.android => googleKey.isEmpty ? null : googleKey,
          _ => null,
        };
}

/// Why buying (or restoring) didn't work, to show.
class StoreException implements Exception {
  const StoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The yearly subscription as the store sells it here: its price in the
/// rider's currency.
@immutable
class ProOffer {
  const ProOffer(this.package);

  final Package package;

  /// "$15.99", "Rs 2,100", as the store prices it.
  String get price => package.storeProduct.priceString;
}

/// What the store says about the rider's Pro.
@immutable
class StorePro {
  const StorePro({
    this.active = false,
    this.willRenew = false,
    this.expires,
    this.manageUrl,
  });

  final bool active;
  final bool willRenew;
  final DateTime? expires;

  /// The store's page to cancel or change it.
  final String? manageUrl;

  factory StorePro.of(CustomerInfo info) {
    final e = info.entitlements.active[StoreConfig.entitlement];
    return StorePro(
      active: e?.isActive ?? false,
      willRenew: e?.willRenew ?? false,
      expires: DateTime.tryParse(e?.expirationDate ?? ''),
      manageUrl: info.managementURL,
    );
  }
}

class ProStore {
  bool _configured = false;
  String? _user;
  final _changes = StreamController<StorePro>.broadcast();

  /// Purchases work on this phone (keys set, a store to buy from).
  bool get available => StoreConfig.key != null;

  Stream<StorePro> get changes => _changes.stream;

  /// Ties purchases to the signed-in rider ([uid] is their Supabase id, so
  /// the webhook knows whose Pro it is); null when they sign out.
  Future<void> signedIn(String? uid) async {
    final key = StoreConfig.key;
    if (key == null || uid == _user) return;
    try {
      if (!_configured) {
        if (uid == null) return;
        await Purchases.configure(PurchasesConfiguration(key)..appUserID = uid);
        Purchases.addCustomerInfoUpdateListener(
            (info) => _changes.add(StorePro.of(info)));
        _configured = true;
      } else if (uid == null) {
        await Purchases.logOut();
      } else {
        await Purchases.logIn(uid);
      }
      _user = uid;
      if (uid != null) {
        _changes.add(StorePro.of(await Purchases.getCustomerInfo()));
      }
    } catch (e) {
      debugPrint('Store sign-in failed: $e');
    }
  }

  Future<ProOffer?> offer() async {
    if (!_configured) return null;
    try {
      final package = (await Purchases.getOfferings()).current?.annual;
      return package == null ? null : ProOffer(package);
    } catch (e) {
      debugPrint('Couldn\'t load the Pro offer: $e');
      return null;
    }
  }

  /// The store's purchase sheet. True if bought; false if the rider backed
  /// out.
  Future<bool> buy(ProOffer offer) async {
    try {
      final result =
          await Purchases.purchase(PurchaseParams.package(offer.package));
      final pro = StorePro.of(result.customerInfo);
      _changes.add(pro);
      return pro.active;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) return false;
      throw StoreException(switch (code) {
        PurchasesErrorCode.paymentPendingError =>
          'Your payment is waiting for approval. Pro switches on once it goes through.',
        PurchasesErrorCode.purchaseNotAllowedError =>
          'Purchases aren\'t allowed on this device.',
        PurchasesErrorCode.networkError =>
          'Couldn\'t reach the store. Check your connection and try again.',
        _ => 'The purchase didn\'t go through. Try again.',
      });
    }
  }

  /// Apple's offer code sheet (iPhone): codes made in App Store Connect.
  /// What a code gives arrives like a purchase, through [changes].
  static bool get offerCodes =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> redeemOfferCode() async {
    if (!_configured) {
      throw const StoreException(
          'Codes aren\'t available yet. Try again later.');
    }
    try {
      await Purchases.presentCodeRedemptionSheet();
    } on PlatformException {
      throw const StoreException('Couldn\'t open the code sheet. Try again.');
    }
  }

  /// Asks the store again (after a code sheet closes, say).
  Future<void> refresh() async {
    if (!_configured) return;
    try {
      _changes.add(StorePro.of(await Purchases.getCustomerInfo()));
    } catch (_) {}
  }

  /// Restore purchases (a new phone, or reinstalled): true if Pro is back.
  Future<bool> restore() async {
    try {
      final pro = StorePro.of(await Purchases.restorePurchases());
      _changes.add(pro);
      return pro.active;
    } on PlatformException {
      throw const StoreException('Couldn\'t restore purchases. Try again.');
    }
  }
}

final proStoreProvider = Provider<ProStore>((_) => ProStore());

/// What the store says now; inactive until it's asked (or without keys).
final storeProProvider = StreamProvider<StorePro>((ref) {
  return ref.watch(proStoreProvider).changes;
});

/// While a rider is signed in, purchases are theirs.
final proStoreSessionProvider = Provider<void>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  unawaited(ref.read(proStoreProvider).signedIn(uid));
});
