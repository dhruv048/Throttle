import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// What a new rider told us before signing up: how others see them and what
/// they drive. Kept on the phone (sign-in can leave the app for the
/// browser), and turned into their profile and first vehicle once they've
/// signed in.
@immutable
class SignupDraft {
  const SignupDraft({
    required this.username,
    required this.country,
    required this.vehicleKind,
    required this.vehicleName,
    this.vehicleYear,
    this.vehiclePhotoPath,
    this.avatarPath,
  });

  final String username;
  final String country;
  final VehicleKind vehicleKind;
  final String vehicleName;
  final int? vehicleYear;

  /// The vehicle's photo, as picked: a file on the phone, uploaded once
  /// they've signed up.
  final String? vehiclePhotoPath;

  /// Their profile photo, as picked (a file on the phone).
  final String? avatarPath;

  Map<String, dynamic> toJson() => {
        'username': username,
        'country': country,
        'vehicle_kind': vehicleKind.dbValue,
        'vehicle_name': vehicleName,
        if (vehicleYear != null) 'vehicle_year': vehicleYear,
        if (vehiclePhotoPath != null) 'vehicle_photo': vehiclePhotoPath,
        if (avatarPath != null) 'avatar': avatarPath,
      };

  static SignupDraft? fromJson(Object? json) {
    if (json is! Map) return null;
    final username = json['username'];
    final country = json['country'];
    final name = json['vehicle_name'];
    if (username is! String || country is! String || name is! String) {
      return null;
    }
    return SignupDraft(
      username: username,
      country: country,
      vehicleKind: VehicleKind.fromDb(json['vehicle_kind']),
      vehicleName: name,
      vehicleYear: json['vehicle_year'] as int?,
      vehiclePhotoPath: json['vehicle_photo'] as String?,
      avatarPath: json['avatar'] as String?,
    );
  }
}

/// The new rider's [SignupDraft], or null when there's none (a returning
/// rider signing in, or one whose profile is already set up).
class SignupDraftNotifier extends AsyncNotifier<SignupDraft?> {
  static const _key = 'signup_draft';

  @override
  Future<SignupDraft?> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final kept = prefs.getString(_key);
      return kept == null ? null : SignupDraft.fromJson(jsonDecode(kept));
    } catch (e) {
      debugPrint('Couldn\'t read the sign-up draft: $e');
      return null;
    }
  }

  Future<void> save(SignupDraft draft) async {
    state = AsyncData(draft);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(draft.toJson()));
    } catch (e) {
      debugPrint('Couldn\'t keep the sign-up draft: $e');
    }
  }

  Future<void> clear() async {
    state = const AsyncData(null);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}

final signupDraftProvider =
    AsyncNotifierProvider<SignupDraftNotifier, SignupDraft?>(
        SignupDraftNotifier.new);
