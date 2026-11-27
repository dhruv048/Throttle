import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_identity.dart';

const _url = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// What Throttle calls itself to OpenStreetMap's tile servers: its own name,
/// the same on every request and release. Their tile policy blocks generic
/// library user agents.
const tileUserAgent = 'Throttle/1.0 ($appPackage)';

/// Where every map's tiles come from: OpenStreetMap's tile servers, kept by
/// their usage policy (operations.osmfoundation.org/policies/tiles): only
/// the tiles a map is showing are fetched (nothing ahead of time or for
/// offline), each is kept on the phone as long as the server says it's good
/// (a week at least) and then checked with a conditional request, two
/// downloads at most at a time over one connection, under Throttle's own
/// User-Agent, backing off when the servers push back. Tests serve their
/// own.
final tileSourceProvider =
    Provider<TileProvider>((ref) => _CachedTileProvider());

/// The map tiles under every map in the app; [dark] shows them in night
/// colours.
///
/// Only the tiles in view are loaded. [lookAhead] adds the ring just
/// outside it, for a map that keeps moving (the live ride's, following the
/// rider), so the edge isn't blank as it pans; still maps don't need it.
class MapTileLayer extends ConsumerWidget {
  const MapTileLayer({super.key, this.dark = false, this.lookAhead = false});

  final bool dark;
  final bool lookAhead;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TileLayer(
        urlTemplate: _url,
        userAgentPackageName: appPackage,
        tileProvider: ref.watch(tileSourceProvider),
        tileBuilder: dark ? darkModeTileBuilder : null,
        panBuffer: lookAhead ? 1 : 0,
      );
}

/// One map tile from [tiles], as a picture (e.g. to wrap a globe in).
ImageProvider tileImage(TileProvider tiles, int z, int x, int y) =>
    tiles.getImage(TileCoordinates(x, y, z), TileLayer(urlTemplate: _url));

/// The credit OpenStreetMap's tile licence requires on every map; a tap
/// opens their copyright page.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({
    super.key,
    this.alignment = Alignment.bottomRight,
    this.margin = const EdgeInsets.all(4),
  });

  final Alignment alignment;
  final EdgeInsets margin;

  static final _copyright =
      Uri.parse('https://www.openstreetmap.org/copyright');

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        child: GestureDetector(
          onTap: () =>
              launchUrl(_copyright, mode: LaunchMode.externalApplication),
          child: Container(
            margin: margin,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            color: const Color(0xBFFFFFFF),
            child: const Text('© OpenStreetMap contributors',
                style: TextStyle(fontSize: 9, color: Color(0xFF555555))),
          ),
        ),
      );
}

/// How a map can be moved.
abstract final class MapGestures {
  /// Inside a scrolling page: two fingers, so one still scrolls the page.
  static const inPage = InteractiveFlag.pinchZoom |
      InteractiveFlag.pinchMove |
      InteractiveFlag.doubleTapZoom |
      InteractiveFlag.scrollWheelZoom;

  /// On its own: any way but turning it.
  static const free = InteractiveFlag.all & ~InteractiveFlag.rotate;
}

class _CachedTileProvider extends TileProvider {
  // A tile that leaves the screen before its turn to download is dropped.
  @override
  bool get supportsCancelLoading => true;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _CachedTileImage(coordinates.z, coordinates.x, coordinates.y);

  @override
  ImageProvider getImageWithCancelLoadingSupport(TileCoordinates coordinates,
          TileLayer options, Future<void> cancelLoading) =>
      _CachedTileImage(coordinates.z, coordinates.x, coordinates.y,
          cancel: cancelLoading);
}

/// A tile's bytes, by the rules in [tileSourceProvider]'s note. [cancel]
/// completing (the tile left the screen) before its download starts means
/// it's never asked for.
@visibleForTesting
Future<Uint8List> loadTile(int z, int x, int y, {Future<void>? cancel}) =>
    _TileStore.bytes(z, x, y, cancel: cancel);

/// Starts the tile store over, with [client] for the network, tiles kept in
/// [folder] (none: not kept) and [now] for the time.
@visibleForTesting
void debugResetTileStore(
    {http.Client? client, Directory? folder, DateTime Function()? now}) {
  _TileStore._client = client ?? http.Client();
  _TileStore._dir = Future.value(folder);
  _TileStore._now = now ?? DateTime.now;
  _TileStore._expiry.clear();
  _TileStore._fetching.clear();
  _TileStore._waiting.clear();
  _TileStore._running = 0;
  _TileStore._backOffUntil = null;
}

/// The tile was dropped before it was downloaded.
class TileCancelled implements Exception {
  const TileCancelled();
}

/// Tiles kept on the phone, and the downloads behind them.
abstract final class _TileStore {
  /// Kept at least this long, whatever the server says.
  static const _minAge = Duration(days: 7);

  /// Downloads at once, over one kept-alive connection.
  static const _maxDownloads = 2;

  /// How long to stop asking after the servers refuse (rate-limited or
  /// blocked), unless they say how long.
  static const _backOff = Duration(minutes: 10);

  static http.Client _client = http.Client();
  static Future<Directory?>? _dir;
  static DateTime Function() _now = DateTime.now;

  /// When each tile seen this run needs checking again, so a fresh one is
  /// read straight from the phone.
  static final _expiry = <String, DateTime>{};

  /// Downloads under way: one per tile however many maps want it.
  static final _fetching = <String, Future<Uint8List>>{};

  /// Waiting for a download slot.
  static final _waiting = Queue<Completer<bool>>();
  static int _running = 0;

  /// The servers said to stop; nothing is asked for till then.
  static DateTime? _backOffUntil;

  static String _key(int z, int x, int y) => '${z}_${x}_$y';

  /// The tiles' folder; null where there's no file system.
  static Future<Directory?> _folder() => _dir ??= () async {
        try {
          final dir = Directory(
              '${(await getApplicationCacheDirectory()).path}/map_tiles');
          await dir.create(recursive: true);
          return dir;
        } catch (_) {
          return null;
        }
      }();

  static Future<Uint8List> bytes(int z, int x, int y,
      {Future<void>? cancel}) async {
    final key = _key(z, x, y);
    final dir = await _folder();
    final file = dir == null ? null : File('${dir.path}/$key.png');
    final metaFile = dir == null ? null : File('${dir.path}/$key.json');

    Uint8List? kept;
    _TileMeta? meta;
    try {
      if (file != null && await file.exists()) {
        kept = await file.readAsBytes();
        if (kept.isEmpty) kept = null;
      }
      if (kept != null) {
        meta = await _TileMeta.read(metaFile!) ??
            // Kept before validators were: a week from when it came.
            _TileMeta(expires: (await file!.lastModified()).add(_minAge));
        _expiry[key] = meta.expires;
        if (_now().isBefore(meta.expires)) return kept;
      }
    } catch (_) {}

    // Someone's already fetching it: the same answer.
    final pending = _fetching[key];
    if (pending != null) return _orKept(pending, kept);

    if (_backingOff) return _keptOr(kept);
    if (!await _slot(cancel)) {
      if (kept != null) return kept;
      throw const TileCancelled();
    }
    try {
      // Maybe fetched while this one waited.
      final now = _fetching[key];
      if (now != null) return await _orKept(now, kept);
      if (_backingOff) return _keptOr(kept);
      final fetch = _fetching[key] = _download(z, x, y,
          kept: kept, meta: meta, file: file, metaFile: metaFile);
      try {
        // Offline, say: the copy kept, however old, beats none.
        return await _orKept(fetch, kept);
      } finally {
        _fetching.remove(key);
      }
    } finally {
      _release();
    }
  }

  static bool get _backingOff {
    final until = _backOffUntil;
    return until != null && _now().isBefore(until);
  }

  static Uint8List _keptOr(Uint8List? kept) =>
      kept ?? (throw HttpException('Tile servers asked to wait'));

  static Future<Uint8List> _orKept(
      Future<Uint8List> fetch, Uint8List? kept) async {
    try {
      return await fetch;
    } catch (_) {
      if (kept != null) return kept;
      rethrow;
    }
  }

  /// Waits for a download slot; false if [cancel] came first.
  static Future<bool> _slot(Future<void>? cancel) {
    if (_running < _maxDownloads) {
      _running++;
      return Future.value(true);
    }
    final turn = Completer<bool>();
    _waiting.add(turn);
    cancel?.then((_) {
      if (!turn.isCompleted && _waiting.remove(turn)) turn.complete(false);
    });
    return turn.future;
  }

  static void _release() {
    while (_waiting.isNotEmpty) {
      final next = _waiting.removeFirst();
      if (!next.isCompleted) {
        next.complete(true); // the slot passes straight to it
        return;
      }
    }
    _running--;
  }

  static Future<Uint8List> _download(int z, int x, int y,
      {Uint8List? kept, _TileMeta? meta, File? file, File? metaFile}) async {
    final key = _key(z, x, y);
    final url = Uri.parse(_url
        .replaceFirst('{z}', '$z')
        .replaceFirst('{x}', '$x')
        .replaceFirst('{y}', '$y'));
    final res = await _client.get(url, headers: {
      'User-Agent': tileUserAgent,
      // Expired but kept: only the news, if there is any.
      if (kept != null && meta?.etag != null) 'If-None-Match': meta!.etag!,
      if (kept != null && meta?.lastModified != null)
        'If-Modified-Since': meta!.lastModified!,
    }).timeout(const Duration(seconds: 15));

    switch (res.statusCode) {
      case 200 when res.bodyBytes.isNotEmpty:
        final fresh = _TileMeta.from(res, _now(), _minAge);
        _expiry[key] = fresh.expires;
        if (file != null) {
          try {
            await file.writeAsBytes(res.bodyBytes);
            await fresh.write(metaFile!);
          } catch (_) {}
        }
        return res.bodyBytes;
      case 304 when kept != null:
        // Unchanged: good for another while.
        final fresh = _TileMeta.from(res, _now(), _minAge, previous: meta);
        _expiry[key] = fresh.expires;
        if (metaFile != null) {
          try {
            await fresh.write(metaFile);
          } catch (_) {}
        }
        return kept;
      case 429 || 403 || 418 || 509:
        // Too many, or refused: stop asking for a while.
        final wait = int.tryParse(res.headers['retry-after'] ?? '');
        _backOffUntil = _now()
            .add(wait != null && wait > 0 ? Duration(seconds: wait) : _backOff);
    }
    if (kept != null) return kept;
    throw HttpException('Tile $z/$x/$y: ${res.statusCode}');
  }
}

/// When a kept tile needs checking again, and what to check it with.
class _TileMeta {
  const _TileMeta({required this.expires, this.etag, this.lastModified});

  final DateTime expires;
  final String? etag;
  final String? lastModified;

  /// From the server's caching headers (`Cache-Control: max-age`, else
  /// `Expires`), kept no less than [minAge].
  factory _TileMeta.from(http.Response res, DateTime now, Duration minAge,
      {_TileMeta? previous}) {
    final h = res.headers;
    DateTime? until;
    final maxAge =
        RegExp(r'max-age=(\d+)').firstMatch(h['cache-control'] ?? '')?.group(1);
    if (maxAge != null) {
      until = now.add(Duration(seconds: int.parse(maxAge)));
    } else if (h['expires'] != null) {
      try {
        until = HttpDate.parse(h['expires']!);
      } catch (_) {}
    }
    final floor = now.add(minAge);
    return _TileMeta(
      expires: until == null || until.isBefore(floor) ? floor : until,
      etag: h['etag'] ?? previous?.etag,
      lastModified: h['last-modified'] ?? previous?.lastModified,
    );
  }

  static Future<_TileMeta?> read(File file) async {
    try {
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString()) as Map;
      return _TileMeta(
        expires: DateTime.fromMillisecondsSinceEpoch(json['expires'] as int),
        etag: json['etag'] as String?,
        lastModified: json['lastModified'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(File file) => file.writeAsString(jsonEncode({
        'expires': expires.millisecondsSinceEpoch,
        if (etag != null) 'etag': etag,
        if (lastModified != null) 'lastModified': lastModified,
      }));
}

/// An OpenStreetMap tile, through [_TileStore].
@immutable
class _CachedTileImage extends ImageProvider<_CachedTileImage> {
  const _CachedTileImage(this.z, this.x, this.y, {this.cancel});

  final int z;
  final int x;
  final int y;

  /// Completes if the tile leaves the screen. Not part of its identity.
  final Future<void>? cancel;

  @override
  Future<_CachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          _CachedTileImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(decode));

  Future<ImageInfo> _load(ImageDecoderCallback decode) async {
    final bytes = await _TileStore.bytes(z, x, y, cancel: cancel);
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    final frame = await codec.getNextFrame();
    return ImageInfo(image: frame.image);
  }

  @override
  bool operator ==(Object other) =>
      other is _CachedTileImage && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);
}
