import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'skeleton.dart';

/// A bike photo shown whole, however it was framed: the photo fitted inside
/// the box, over a blurred copy of itself filling the rest. From [url], or
/// from [bytes] for a photo just picked.
class BikePhoto extends StatelessWidget {
  const BikePhoto({super.key, this.url, this.bytes, this.fallback})
      : assert(url != null || bytes != null);

  /// Width to height of bike photo frames: portrait, the way most bikes are
  /// photographed (landscape ones still show whole, letterboxed).
  static const aspectRatio = 3 / 4;

  final String? url;
  final Uint8List? bytes;

  /// Shown if the photo can't load; defaults to a plain panel.
  final Widget? fallback;

  Widget _image(BoxFit fit, {Widget? fallback}) {
    final bytes = this.bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: fit, gaplessPlayback: true);
    }
    return NetworkPhoto(url!, fit: fit, fallback: fallback);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.panel),
          // Scaled up so the blur's soft edges fall outside the box.
          Transform.scale(
            scale: 1.15,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: _image(BoxFit.cover, fallback: const SizedBox.shrink()),
            ),
          ),
          _image(BoxFit.contain, fallback: fallback),
        ],
      ),
    );
  }
}
