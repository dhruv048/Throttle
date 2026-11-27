import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// The rider's own flags as last loaded, kept on the phone so Home's globe
/// flies in straight away. The server's list replaces them as soon as it
/// arrives (and is kept in turn), so a new flag still shows up.
class FlagsCache {
  FlagsCache._();

  static String _key(String uid) => 'flags_cache_$uid';

  /// Null if there's nothing kept (or it can't be read).
  static Future<List<RideFlag>?> read(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null) return null;
      return [
        for (final f in jsonDecode(raw) as List)
          RideFlag.fromCache(f as Map<String, dynamic>),
      ];
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String uid, List<RideFlag> flags) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _key(uid), jsonEncode([for (final f in flags) f.toCache()]));
    } catch (_) {}
  }
}
