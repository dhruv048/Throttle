import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/bike_repository.dart';
import '../repositories/feedback_repository.dart';
import '../repositories/journal_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/profile_repository.dart';
import '../repositories/ride_repository.dart';
import '../services/auth_service.dart';
import '../services/kept_rows.dart';
import '../services/local_ride_store.dart';
import '../services/phone_files.dart';
import '../services/place_names.dart';
import '../services/realtime_service.dart';
import '../services/ride_sync_service.dart';
import 'live.dart';
import 'session.dart';

export 'session.dart';

// The app's services, on top of the signed-in session. Every other provider
// builds on these, so tests can swap any of them with an override.

final localRideStoreProvider =
    Provider<LocalRideStore>((ref) => LocalRideStore(DiskFiles()));

/// The rider's own data as last loaded, so pages needn't wait for the
/// server (or a connection) to show it.
final keptRowsProvider = Provider<KeptRows>((ref) => KeptRows(DiskFiles()));

/// Names places from coordinates (where rides set off from and reached).
final placeNamesProvider = Provider<PlaceNames>((ref) => PlaceNames());

final bikeRepositoryProvider = Provider<BikeRepository>(
  (ref) => BikeRepository(
    client: ref.watch(supabaseClientProvider),
    changes: ref.watch(dataChangesProvider),
    kept: ref.watch(keptRowsProvider),
  ),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(
    client: ref.watch(supabaseClientProvider),
    changes: ref.watch(dataChangesProvider),
    kept: ref.watch(keptRowsProvider),
  ),
);

final journalRepositoryProvider = Provider<JournalRepository>(
  (ref) => JournalRepository(client: ref.watch(supabaseClientProvider)),
);

final rideRepositoryProvider = Provider<RideRepository>(
  (ref) => RideRepository(
    client: ref.watch(supabaseClientProvider),
    store: ref.watch(localRideStoreProvider),
    bikes: ref.watch(bikeRepositoryProvider),
    journal: ref.watch(journalRepositoryProvider),
    changes: ref.watch(dataChangesProvider),
    kept: ref.watch(keptRowsProvider),
  ),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(
    client: ref.watch(supabaseClientProvider),
    changes: ref.watch(dataChangesProvider),
  ),
);

final feedbackRepositoryProvider = Provider<FeedbackRepository>(
  (ref) => FeedbackRepository(client: ref.watch(supabaseClientProvider)),
);

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(
    client: ref.watch(supabaseClientProvider),
    profiles: ref.watch(profileRepositoryProvider),
    bikes: ref.watch(bikeRepositoryProvider),
  ),
);

final rideSyncServiceProvider = Provider<RideSyncService>(
  (ref) => RideSyncService(
    store: ref.watch(localRideStoreProvider),
    rides: ref.watch(rideRepositoryProvider),
    changes: ref.watch(dataChangesProvider),
  ),
);

final realtimeServiceProvider = Provider<RealtimeService>(
  (ref) => RealtimeService(
    client: ref.watch(supabaseClientProvider),
    changes: ref.watch(dataChangesProvider),
  ),
);

/// While a rider is signed in, rides saved on this phone keep uploading:
/// right away, and whenever the connection comes back.
final rideSyncProvider = Provider<void>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return;
  final sync = ref.watch(rideSyncServiceProvider);
  sync.start();
  ref.onDispose(sync.stop);
});

/// While a rider is signed in, database changes made anywhere (other riders,
/// other devices, server triggers) stream in through Supabase Realtime.
final realtimeProvider = Provider<void>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return;
  final realtime = ref.watch(realtimeServiceProvider);
  realtime.start(uid);
  ref.onDispose(realtime.stop);
});
