import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/rider.dart';
import '../providers/session.dart';
import 'store.dart';
import '../widgets/share_cards/design.dart';

/// Throttle Pro: what it costs, what it unlocks, and whether the rider has
/// it. Bought in the app (Apple In-App Purchase, Google Play Billing, via
/// RevenueCat: store.dart), or given by a coupon code; either way it lands
/// on `profiles.pro_until` (migrations 20261120000000_throttle_pro.sql and
/// 20261121000000_store_purchases.sql).
abstract final class Pro {
  /// Whether Pro can be bought yet. Off until launch: the Pro page shows
  /// what Pro brings and "Launching soon", with no price, purchase, restore
  /// or code entry (nothing is offered that can't be bought, as both stores
  /// ask). Turn on when the store products are live; nothing else changes.
  static bool salesOpen = false;

  /// Shown until the store says what it costs where the rider is.
  static const price = r'$15.99';
  static const period = 'year';

  /// The ride cards free riders get; every other style is Pro. Pick these
  /// by name from [ShareCardStyle].
  static const freeCards = {
    ShareCardStyle.poster,
    ShareCardStyle.trace,
    ShareCardStyle.classic,
  };

  /// How many vehicles a free garage holds.
  static const freeVehicles = 1;

  static bool cardIsFree(ShareCardStyle style) => freeCards.contains(style);
}

/// Something only Pro unlocks, for the "Upgrade to unlock" sheet.
enum ProFeature {
  charts('Speed & elevation charts',
      'See how fast you rode and how high you climbed.'),
  garage('Unlimited garage',
      'Keep every bike and car you ride, each with its own km.'),
  cards('Every ride card',
      'Share your rides with every card design, not just three.'),

  follow(
      'Follow riders', 'Follow riders to see their rides and cheer them on.'),
  pro('Throttle Pro', 'Everything Throttle has, unlocked.');

  const ProFeature(this.title, this.body);

  final String title;
  final String body;
}

/// Whether the signed-in rider has Pro now: their profile says so, or the
/// store has just said yes (before Supabase hears about it).
final isProProvider = Provider<bool>((ref) =>
    ref.watch(myProfileProvider.select((p) => p.value?.isPro ?? false)) ||
    (ref.watch(storeProProvider).value?.active ?? false));

/// Why a code didn't work.
class ReferralCodeException implements Exception {
  const ReferralCodeException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProRepository {
  ProRepository(this._client);

  final SupabaseClient _client;

  /// Redeems [code]; the rider's new end of Pro.
  Future<DateTime> redeem(String code) async {
    try {
      final until = await _client
          .rpc('redeem_referral_code', params: {'p_code': code.trim()});
      return DateTime.parse(until as String);
    } on PostgrestException catch (e) {
      final why = '${e.hint} ${e.message}';
      if (why.contains('code_used_up')) {
        throw const ReferralCodeException('That code has been used up.');
      }
      if (why.contains('code_used')) {
        throw const ReferralCodeException('You\'ve already used that code.');
      }
      if (why.contains('invalid_code')) {
        throw const ReferralCodeException(
            'That code doesn\'t work. Check it and try again.');
      }
      rethrow;
    }
  }
}

final proRepositoryProvider = Provider<ProRepository>(
    (ref) => ProRepository(ref.watch(supabaseClientProvider)));
