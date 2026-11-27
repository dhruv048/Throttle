import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Files the app keeps on the phone, by path within its own folder
/// ("ride_cards/abc.jpg").
abstract class PhoneFiles {
  /// Null if there's no such file.
  Future<Uint8List?> read(String path);

  /// Replaces the file whole: a kill mid-write leaves the last copy.
  Future<void> write(String path, List<int> bytes);

  Future<void> delete(String path);

  /// Every file under [folder].
  Future<void> deleteFolder(String folder);
}

/// The app's documents folder.
class DiskFiles implements PhoneFiles {
  Future<String> _path(String path) async =>
      '${(await getApplicationDocumentsDirectory()).path}/$path';

  @override
  Future<Uint8List?> read(String path) async {
    final file = File(await _path(path));
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> write(String path, List<int> bytes) async {
    final file = File(await _path(path));
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<void> delete(String path) async {
    final file = File(await _path(path));
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> deleteFolder(String folder) async {
    final dir = Directory(await _path(folder));
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
