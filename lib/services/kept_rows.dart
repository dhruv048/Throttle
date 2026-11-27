import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'phone_files.dart';

/// The signed-in rider's own data as the server last sent it (their profile,
/// bikes, rides and totals), kept on the phone as the raw rows. Pages show
/// it straight away when the app opens, and offline, while the server is
/// asked again (see `keptFirst`).
class KeptRows {
  KeptRows(this._files);

  final PhoneFiles _files;

  static String _path(String uid, String name) => 'kept/$uid/$name.json';

  /// Null if nothing's kept (or it can't be read).
  Future<Object?> read(String uid, String name) async {
    try {
      final bytes = await _files.read(_path(uid, name));
      if (bytes == null) return null;
      return jsonDecode(utf8.decode(bytes));
    } catch (e) {
      debugPrint('Couldn\'t read kept $name: $e');
      return null;
    }
  }

  /// Fire and forget: failing to keep a copy never fails the load.
  void write(String uid, String name, Object? json) {
    _files.write(_path(uid, name), utf8.encode(jsonEncode(json))).catchError(
        (Object e) => debugPrint('Couldn\'t keep $name on the phone: $e'));
  }
}

/// Keys served from the phone this app run: only a page's first load shows
/// what was kept; later loads (pull to refresh, a ride saved) wait for the
/// server as before.
final _servedKept = <String>{};

/// [fresh], unless this is [key]'s first load this app run and the phone
/// kept a copy: then that copy at once, and [onFresh] with the server's
/// answer when it comes (if [stillShowing] the copy then). If the server
/// can't be reached, the copy stays.
Future<T> keptFirst<T>({
  required String key,
  required Future<T?> Function() kept,
  required Future<T> Function() fresh,
  required bool Function(T copy) stillShowing,
  required void Function(T value) onFresh,
}) async {
  if (_servedKept.add(key)) {
    T? copy;
    try {
      copy = await kept();
    } catch (_) {}
    if (copy != null) {
      final shown = copy;
      fresh().then((value) {
        if (stillShowing(shown)) onFresh(value);
      }, onError: (Object e) {
        debugPrint('Showing $key kept on the phone; server: $e');
      });
      return shown;
    }
  }
  return fresh();
}
