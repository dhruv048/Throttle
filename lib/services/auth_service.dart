import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';
import '../repositories/bike_repository.dart';
import '../repositories/profile_repository.dart';
import '../usernames.dart';

class AuthService {
  AuthService({
    required SupabaseClient client,
    required ProfileRepository profiles,
    required BikeRepository bikes,
  })  : _client = client,
        _profiles = profiles,
        _bikes = bikes;

  final SupabaseClient _client;
  final ProfileRepository _profiles;
  final BikeRepository _bikes;
  final GoogleSignIn _google = GoogleSignIn.instance;
  bool _googleReady = false;

  User? get currentUser => _client.auth.currentUser;

  Future<void> _ensureGoogleInitialized() async {
    if (_googleReady) return;
    await _google.initialize(
      clientId: SupabaseConfig.googleIosClientId.isEmpty
          ? null
          : SupabaseConfig.googleIosClientId,
      serverClientId: SupabaseConfig.googleWebClientId.isEmpty
          ? null
          : SupabaseConfig.googleWebClientId,
    );
    _googleReady = true;
  }

  Future<AuthResponse> signInWithGoogle() async {
    await _ensureGoogleInitialized();

    if (SupabaseConfig.googleWebClientId.isEmpty) {
      // Native sign-in needs a web client ID; use the browser until it's set.
      return _browserSignIn();
    }

    try {
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthException('No ID token from Google Sign-In');
      }

      // Optional: Supabase only needs the ID token. Never let this step fail
      // a sign-in that Google already approved.
      String? accessToken;
      try {
        final authorization = await account.authorizationClient
            .authorizationForScopes(const ['email', 'profile']);
        accessToken = authorization?.accessToken;
      } catch (_) {}

      return await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
    } on GoogleSignInException catch (e) {
      // Android's Credential Manager also reports setup errors as "canceled"
      // ("[16] Account reauth failed", "[10] ..."), so look at the message.
      final misconfigured =
          RegExp(r'\[(10|16)\]').hasMatch(e.description ?? '') ||
              e.code == GoogleSignInExceptionCode.clientConfigurationError ||
              e.code == GoogleSignInExceptionCode.providerConfigurationError;
      if (e.code == GoogleSignInExceptionCode.canceled && !misconfigured) {
        return AuthResponse(); // the rider closed the account picker
      }
      debugPrint(
          'Native Google sign-in failed ($e), falling back to browser sign-in.');
      return _browserSignIn();
    } catch (e) {
      debugPrint(
          'Native Google sign-in failed ($e), falling back to browser sign-in.');
      return _browserSignIn();
    }
  }

  /// Sign in with Apple. On iPhone: Apple's own sheet (Face ID, no
  /// browser), whose ID token Supabase checks against the bundle ID in the
  /// Apple provider's Client IDs. Elsewhere: the browser (Supabase's Apple
  /// provider, through the Services ID).
  Future<void> signInWithApple() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _nativeAppleSignIn();
    }
    await _client.auth.signInWithOAuth(
      OAuthProvider.apple,
      redirectTo: kIsWeb ? null : SupabaseConfig.authRedirect,
      authScreenLaunchMode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
  }

  Future<void> _nativeAppleSignIn() async {
    // Apple gets the nonce's hash and puts it in the ID token; Supabase
    // gets the nonce itself and checks the two match (no replayed tokens).
    final random = Random.secure();
    final rawNonce = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      // Closing Apple's sheet isn't an error worth showing.
      if (e.code == AuthorizationErrorCode.canceled) return;
      rethrow;
    }
    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthException('No ID token from Sign in with Apple');
    }
    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    );

    // Apple shares the name only the first time, and never in the token:
    // keep it with the account. Never fail a sign-in over it.
    final name = [credential.givenName, credential.familyName]
        .whereType<String>()
        .where((part) => part.trim().isNotEmpty)
        .join(' ');
    if (name.isNotEmpty) {
      try {
        await _client.auth.updateUser(UserAttributes(data: {
          'full_name': name,
          'given_name': credential.givenName,
          'family_name': credential.familyName,
        }));
      } catch (e) {
        debugPrint('Couldn\'t save the name from Apple: $e');
      }
    }
  }

  Future<AuthResponse> _browserSignIn() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : SupabaseConfig.authRedirect,
      authScreenLaunchMode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
    return AuthResponse(session: _client.auth.currentSession);
  }

  /// Deletes the signed-in rider's account for good: their files in
  /// Storage (bike and profile photos, ride cards, journal photos and
  /// videos), then the account itself and everything in it
  /// (`delete_my_account()`), then signs out. Throws if the account
  /// couldn't be deleted; files that couldn't be removed don't stop it.
  Future<void> deleteAccount() async {
    final uid = currentUser?.id;
    if (uid == null) throw const AuthException('Not signed in');
    for (final bucket in _ownBuckets) {
      try {
        await _removeFolder(bucket, uid);
      } catch (e) {
        debugPrint('Couldn\'t clear $bucket/$uid: $e');
      }
    }
    await _client.rpc<void>('delete_my_account');
    try {
      await _google.signOut();
    } catch (_) {}
    try {
      // The account is gone; only this phone's session is left to drop.
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  /// Buckets with a folder per rider (`<user id>/...`).
  static const _ownBuckets = ['bike-photos', 'ride-cards', 'ride-media'];

  /// Everything under [path] in [bucket], folders included.
  Future<void> _removeFolder(String bucket, String path) async {
    final files = _client.storage.from(bucket);
    const page = 1000;
    final found = <String>[];
    final folders = <String>[];
    for (var offset = 0;; offset += page) {
      final entries = await files.list(
          path: path,
          searchOptions: SearchOptions(limit: page, offset: offset));
      for (final e in entries) {
        // Folders come back without an id.
        (e.id == null ? folders : found).add('$path/${e.name}');
      }
      if (entries.length < page) break;
    }
    for (var i = 0; i < found.length; i += page) {
      await files.remove(found.sublist(i, (i + page).clamp(0, found.length)));
    }
    for (final folder in folders) {
      await _removeFolder(bucket, folder);
    }
  }

  Future<void> signOut() async {
    try {
      await _google.signOut();
    } catch (_) {
      // Google may not be initialized / signed in.
    }
    await _client.auth.signOut();
  }

  Future<Profile> completeOnboarding({
    required String username,
    required String bikeName,
    VehicleKind bikeKind = VehicleKind.bike,
    int? bikeYear,
    String? city,
    String? country,
    String? displayName,
    XFile? bikePhoto,
  }) async {
    final uid = currentUser?.id;
    if (uid == null) {
      throw const AuthException('Not signed in');
    }

    final profile = await _profiles.update(
      uid,
      username: normalizeUsername(username),
      displayName: displayName?.trim().isNotEmpty == true
          ? displayName!.trim()
          : username.trim(),
      city: city?.trim(),
      country: country,
      onboardingCompleted: true,
    );

    final bike = await _bikes.create(
      userId: uid,
      name: bikeName.trim(),
      year: bikeYear,
      isPrimary: true,
      kind: bikeKind,
    );
    if (bikePhoto != null) {
      try {
        await _bikes.setPhoto(bike, bikePhoto);
      } catch (e) {
        // Onboarding shouldn't fail over a photo; it can be added in Profile.
        debugPrint('Bike photo upload failed: $e');
      }
    }

    return profile;
  }
}
