import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The Throttle logo: the orange T with speed lines, and the name. Drawn
/// from two masks (assets/logos/layers, cut from assets/logos) so the
/// lettering and the T can each take a colour: cream lettering for dark
/// backgrounds (the default), [ink] for light ones.
class ThrottleMark extends StatelessWidget {
  const ThrottleMark({
    super.key,
    this.size = 16,
    this.color = cream,
    this.accent = AppColors.primary,
    this.glow,
  });

  /// About the height of the lettering's capitals, like a font size; the
  /// whole logo is a little taller, for the T.
  final double size;

  /// The lettering.
  final Color color;

  /// The T.
  final Color accent;

  /// A soft halo of this colour round the whole logo (e.g. neon).
  final Color? glow;

  /// The logo's own lettering colours, on light and on dark.
  static const ink = Color(0xFF161616);
  static const cream = Color(0xFFFDFCF5);

  static const _aspect = 1827 / 304;
  static const word = AssetImage('assets/logos/layers/throttle_word.png');
  static const t = AssetImage('assets/logos/layers/throttle_t.png');

  /// Loads the logo, so a card captured straight away doesn't miss it.
  static Future<void> precache(BuildContext context) => Future.wait([
        precacheImage(word, context, onError: (_, __) {}),
        precacheImage(t, context, onError: (_, __) {}),
      ]);

  @override
  Widget build(BuildContext context) {
    final height = size * 1.05;
    Widget layers(Color word, Color t) => Stack(
          fit: StackFit.expand,
          children: [
            for (final (image, tint) in [
              (ThrottleMark.word, word),
              (ThrottleMark.t, t)
            ])
              Image(
                image: image,
                color: tint,
                colorBlendMode: BlendMode.srcIn,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              ),
          ],
        );
    return Semantics(
      label: 'Throttle',
      image: true,
      child: SizedBox(
        width: height * _aspect,
        height: height,
        child: glow == null
            ? layers(color, accent)
            : Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                        sigmaX: height * 0.3, sigmaY: height * 0.3),
                    child: layers(glow!, glow!),
                  ),
                  layers(color, accent),
                ],
              ),
      ),
    );
  }
}
