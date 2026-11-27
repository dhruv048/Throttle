import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// The Supabase client and the signed-in session. Everything holding a
// rider's data watches [currentUserIdProvider] and starts over for the next
// rider.

/// Riverpod retries failing providers by default. Screens here say what
/// failed and reload on pull-to-refresh, tab switch and resume instead.
Duration? noRetry(int retryCount, Object error) => null;

final supabaseClientProvider =
    Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// Sign-ins, sign-outs and token refreshes.
final authStateProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(supabaseClientProvider).auth.onAuthStateChange,
);

/// The signed-in session; null when signed out.
final sessionProvider = Provider<Session?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseClientProvider).auth.currentSession;
});

/// The signed-in rider's id, or null. It only changes on sign-in and
/// sign-out.
final currentUserIdProvider =
    Provider<String?>((ref) => ref.watch(sessionProvider)?.user.id);
