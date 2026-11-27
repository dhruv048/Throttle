import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../units.dart';

/// A setting the rider picks, kept on this phone. It starts as [initial]
/// and becomes the kept value once that's read.
class PhoneSetting<T> extends Notifier<T> {
  PhoneSetting(this.key, this.initial,
      {required this.encode, required this.decode});

  final String key;
  final T initial;

  /// A String or a bool, as SharedPreferences keeps it.
  final Object Function(T value) encode;

  /// Null for a kept value that no longer means anything.
  final T? Function(Object kept) decode;

  /// Set by the rider since the kept value was asked for: that read is
  /// out of date.
  bool _changed = false;

  @override
  T build() {
    _changed = false;
    _load();
    return initial;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final kept = prefs.get(key);
      final value = kept == null ? null : decode(kept);
      if (value != null && ref.mounted && !_changed) state = value;
    } catch (e) {
      debugPrint('Couldn\'t read the $key setting: $e');
    }
  }

  Future<void> set(T value) async {
    _changed = true;
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      switch (encode(value)) {
        case final bool flag:
          await prefs.setBool(key, flag);
        case final Object other:
          await prefs.setString(key, '$other');
      }
    } catch (e) {
      debugPrint('Couldn\'t save the $key setting: $e');
    }
  }
}

/// Km or miles, as the rider picked in Settings.
final unitsProvider = NotifierProvider<PhoneSetting<Units>, Units>(
  () => PhoneSetting('units', Units.metric,
      encode: (u) => u.name, decode: (kept) => Units.fromName('$kept')),
);

/// Who sees a new ride unless the rider picks otherwise for it, as set in
/// Settings. Public unless changed.
final defaultVisibilityProvider =
    NotifierProvider<PhoneSetting<RideVisibility>, RideVisibility>(
  () => PhoneSetting('default_visibility', RideVisibility.public,
      encode: (v) => v.dbValue,
      decode: (kept) => RideVisibility.fromDb('$kept')),
);

/// The live ride screen light (the default) or dark, as the rider sets it
/// in Settings.
final rideDarkProvider = NotifierProvider<PhoneSetting<bool>, bool>(
  () => PhoneSetting('ride_dark', false,
      encode: (dark) => dark, decode: (kept) => kept is bool ? kept : null),
);
