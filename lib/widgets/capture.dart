import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';

/// A picture of a widget that isn't on screen: [builder]'s widget (under a
/// boundary with the key it's given) is laid out off to the side in the
/// app's root overlay (above every page, so nothing covers it) just long
/// enough to capture. [capture] does the capturing (e.g. waiting for its
/// images first); by default it's taken as soon as it's laid out.
Future<ui.Image> captureOffscreen(
  BuildContext context, {
  required double width,
  double? height,
  double pixelRatio = 3,
  required Widget Function(GlobalKey key) builder,
  Future<ui.Image> Function(GlobalKey key)? capture,
}) async {
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -4 * width,
      top: 0,
      width: width,
      height: height,
      child: IgnorePointer(child: builder(key)),
    ),
  );
  if (!context.mounted) throw StateError('Picture no longer needed');
  Overlay.of(context, rootOverlay: true).insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) throw StateError('Picture no longer needed');
    if (capture != null) return await capture(key);
    return await (key.currentContext!.findRenderObject()!
            as RenderRepaintBoundary)
        .toImage(pixelRatio: pixelRatio);
  } finally {
    entry.remove();
  }
}

/// Shares [png] of a ride with another app, with [text]. [origin] is the
/// widget it was shared from (where the share sheet points, on iPad).
Future<void> shareRideImage(Uint8List png,
    {required String text, required BuildContext origin}) {
  final box = origin.findRenderObject() as RenderBox?;
  return SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png')],
    fileNameOverrides: [
      'throttle-ride-${DateTime.now().millisecondsSinceEpoch}.png'
    ],
    text: text,
    sharePositionOrigin:
        box == null ? null : box.localToGlobal(Offset.zero) & box.size,
  ));
}

/// PNG for sharing to other apps (lossless; size doesn't matter there).
Future<Uint8List> encodePng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw StateError('Could not render image');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// JPEG for uploading: a tenth of the PNG's size for a photo background,
/// which everyone who opens the ride downloads. Encoded off the UI thread.
Future<Uint8List> encodeJpeg(ui.Image image, {int quality = 85}) async {
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (rgba == null) throw StateError('Could not render image');
  return compute(
    _encodeJpeg,
    (
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      image.width,
      image.height,
      quality,
    ),
  );
}

Uint8List _encodeJpeg((Uint8List, int, int, int) args) {
  final (rgba, width, height, quality) = args;
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    order: img.ChannelOrder.rgba,
  );
  return img.encodeJpg(image, quality: quality, chroma: img.JpegChroma.yuv420);
}
