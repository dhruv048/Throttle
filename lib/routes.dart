import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/models.dart';
import 'providers/ride_actions.dart';
import 'screens/activity_screen.dart';
import 'screens/discover_screen.dart';
import 'screens/flags_map_screen.dart';
import 'screens/ride_detail_screen.dart';
import 'screens/ride_journal_screen.dart';
import 'screens/rider_profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/share_ride_screen.dart';
import 'widgets/share_card.dart' show ShareCardDesign;

// Every page pushed over the Shell's tabs. Widgets open pages through here
// rather than knowing the screens.

Future<void> _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

Future<void> openRide(BuildContext context, FeedItem item) =>
    _push(context, RideDetailScreen(item: item));

/// Opens [rider]'s profile page. What's already known about them shows
/// straight away while the rest loads.
Future<void> openRiderProfile(BuildContext context, Profile rider) =>
    _push(context, RiderProfileScreen(riderId: rider.id, initial: rider));

Future<void> openActivity(BuildContext context) =>
    _push(context, const ActivityScreen());

Future<void> openSettings(BuildContext context) =>
    _push(context, const SettingsScreen());

Future<void> openLeaderboard(BuildContext context) =>
    _push(context, const LeaderboardScreen());

/// [flags] full screen, to pan and zoom around.
Future<void> openFlagsMap(BuildContext context, List<RideFlag> flags) =>
    _push(context, FlagsMapScreen(flags: flags));

Future<void> openRideJournal(BuildContext context, FeedItem item) =>
    _push(context, RideJournalScreen(item: item));

/// The share card gallery for [item]; with [design], the card picked there
/// is the one in it. With [showDone] it has a Done button, and this
/// completes with true when the rider leaves by it.
Future<bool> openShareRide(BuildContext context, FeedItem item,
    {ValueNotifier<ShareCardDesign>? design, bool showDone = false}) async {
  final done = await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) =>
          ShareRideScreen(item: item, design: design, showDone: showDone)));
  return done ?? false;
}

/// Opens a ride that has to be looked up first ([find]), saying so if it
/// can't be found.
Future<void> openRideFound(
    BuildContext context, Future<FeedItem?> Function() find) async {
  FeedItem? item;
  try {
    item = await find();
  } catch (_) {
    item = null;
  }
  if (!context.mounted) return;
  if (item == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Couldn\'t open this ride. It may have been deleted, '
            'or try again in a moment.')));
    return;
  }
  await openRide(context, item);
}

/// Opens the ride behind [flag]: one still on this phone, or loaded.
Future<void> openFlagRide(BuildContext context, WidgetRef ref, RideFlag flag) =>
    openRideFound(context, () => ref.read(rideActionsProvider).forFlag(flag));
