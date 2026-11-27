import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../theme.dart';
import 'photo_cropper.dart';

/// A picked photo with its bytes already loaded, so previews work on every
/// platform (Image.memory) and the bytes can be uploaded or drawn directly.
class PickedPhoto {
  const PickedPhoto(this.file, this.bytes);

  final XFile file;
  final List<int> bytes;
}

/// Asks camera vs. library, then returns a resized JPEG (≤[maxSide] px, at
/// [quality]). With [cropAspect] (width / height) the rider frames it to
/// that shape first ([cropCircle]: shown round, for a profile photo);
/// backing out of that picks nothing.
Future<PickedPhoto?> pickPhoto(BuildContext context,
    {String title = 'Add photo',
    double maxSide = 1600,
    int quality = 85,
    double? cropAspect,
    bool cropCircle = false}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(title, style: displayStyle(size: 20)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from library'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
  if (source == null) return null;
  try {
    // To be cropped: a little bigger, so a zoomed-in crop isn't soft.
    final pickSide = cropAspect == null ? maxSide : maxSide * 2;
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: pickSide,
      maxHeight: pickSide,
      imageQuality: cropAspect == null ? quality : 95,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (cropAspect == null || !context.mounted) return PickedPhoto(file, bytes);
    // Picked at full size, so cropping in still leaves a sharp photo.
    final cropped = await cropPhoto(context, bytes,
        aspect: cropAspect,
        circle: cropCircle,
        title: title,
        maxSide: maxSide,
        quality: quality);
    if (cropped == null) return null;
    return PickedPhoto(await _jpegFile(cropped), cropped);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t open photos: $e')),
      );
    }
    return null;
  }
}

/// [jpeg] as a file (callers upload it and keep its path), or in memory
/// where there's no file system.
Future<XFile> _jpegFile(Uint8List jpeg) async {
  final name = 'crop_${DateTime.now().microsecondsSinceEpoch}.jpg';
  if (kIsWeb) return XFile.fromData(jpeg, mimeType: 'image/jpeg', name: name);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(jpeg, flush: true);
  return XFile(file.path, mimeType: 'image/jpeg', name: name);
}
