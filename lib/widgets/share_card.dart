import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import 'capture.dart';
import 'share_cards/bold_cards.dart';
import 'share_cards/classic_card.dart';
import 'share_cards/craft_cards.dart';
import 'share_cards/data_cards.dart';
import 'share_cards/editorial_cards.dart';
import 'share_cards/minimal_cards.dart';
import 'share_cards/moto_cards.dart';
import 'share_cards/poster_card.dart';
import 'share_cards/retro_cards.dart';
import 'share_cards/screen_cards.dart';
import 'share_cards/social_cards.dart';
import 'share_cards/design.dart';
import 'share_cards/kit.dart';
import 'share_cards/trace_card.dart';
import 'throttle_mark.dart';

export 'share_cards/design.dart';

/// The ride card, in the design's style, at [shareCardSize].
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.item, required this.design});

  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    // Its own Material, so its text looks the same wherever it's rendered,
    // and the same size whatever text size the phone is set to: the card is
    // a fixed 1080×1350 image.
    return MediaQuery.withNoTextScaling(
      child: Material(
        type: MaterialType.transparency,
        child: CardMapScope(
          map: design.map,
          child: switch (design.style) {
            ShareCardStyle.poster => PosterCard(item: item, design: design),
            ShareCardStyle.trace => TraceCard(item: item, design: design),
            ShareCardStyle.classic => ClassicCard(item: item, design: design),
            ShareCardStyle.sticker => StickerCard(item: item, design: design),
            ShareCardStyle.glass => GlassCard(item: item, design: design),
            ShareCardStyle.split => SplitCard(item: item, design: design),
            ShareCardStyle.broadcast =>
              BroadcastCard(item: item, design: design),
            ShareCardStyle.magazine => MagazineCard(item: item, design: design),
            ShareCardStyle.serif => SerifCard(item: item, design: design),
            ShareCardStyle.knockout => KnockoutCard(item: item, design: design),
            ShareCardStyle.echo => EchoCard(item: item, design: design),
            ShareCardStyle.brutalist =>
              BrutalistCard(item: item, design: design),
            ShareCardStyle.duotone => DuotoneCard(item: item, design: design),
            ShareCardStyle.riso => RisoCard(item: item, design: design),
            ShareCardStyle.stacked => StackedCard(item: item, design: design),
            ShareCardStyle.polaroid => PolaroidCard(item: item, design: design),
            ShareCardStyle.filmStrip =>
              FilmStripCard(item: item, design: design),
            ShareCardStyle.racePoster =>
              RacePosterCard(item: item, design: design),
            ShareCardStyle.neon => NeonCard(item: item, design: design),
            ShareCardStyle.calendar => CalendarCard(item: item, design: design),
            ShareCardStyle.telemetry =>
              TelemetryCard(item: item, design: design),
            ShareCardStyle.patch => PatchCard(item: item, design: design),
            ShareCardStyle.altitude => AltitudeCard(item: item, design: design),
            ShareCardStyle.blueprint =>
              BlueprintCard(item: item, design: design),
            ShareCardStyle.metro => MetroCard(item: item, design: design),
            ShareCardStyle.playerCard => PlayerCard(item: item, design: design),
            ShareCardStyle.lockScreen =>
              LockScreenCard(item: item, design: design),
            ShareCardStyle.wrapped => WrappedCard(item: item, design: design),
            ShareCardStyle.bento => BentoCard(item: item, design: design),
            ShareCardStyle.unlocked => UnlockedCard(item: item, design: design),
            ShareCardStyle.orbit => OrbitCard(item: item, design: design),
          },
        ),
      ),
    );
  }
}

/// A [ShareCard] laid out at its full size and scaled to fit whatever space
/// it's given, inside a boundary that [renderShareCard] can capture.
class ShareCardFrame extends StatelessWidget {
  const ShareCardFrame({
    super.key,
    required this.boundaryKey,
    required this.item,
    required this.design,
  });

  final GlobalKey boundaryKey;
  final FeedItem item;
  final ShareCardDesign design;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      child: RepaintBoundary(
        key: boundaryKey,
        child: SizedBox.fromSize(
          size: shareCardSize,
          child: ClipRect(child: ShareCard(item: item, design: design)),
        ),
      ),
    );
  }
}

/// Renders the [ShareCardFrame] behind [boundaryKey] as a 1080×1350 image.
/// Waits for a background photo, the logo and the card's fonts to finish
/// loading first, so the image never captures a placeholder.
Future<ui.Image> renderShareCard(
  BuildContext context,
  GlobalKey boundaryKey, {
  required FeedItem item,
  required ShareCardDesign design,
}) async {
  final photo = cardPhoto(item, design);
  await Future.wait([
    ThrottleMark.precache(context),
    // A photo that can't load falls back to the plain background.
    if (photo != null) precacheImage(photo, context, onError: (_, __) {}),
  ]).timeout(const Duration(seconds: 10), onTimeout: () => []);
  // Fonts that couldn't be fetched draw in the fallback font.
  await GoogleFonts.pendingFonts()
      .then((_) {}, onError: (_) {})
      .timeout(const Duration(seconds: 10), onTimeout: () {});
  await WidgetsBinding.instance.endOfFrame;
  final boundary = boundaryKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('Ride card no longer shown');
  }
  return boundary.toImage(pixelRatio: shareCardPixelRatio);
}

/// A ride card as a JPEG, made without it being on screen (see
/// [captureOffscreen]).
Future<Uint8List> renderShareCardJpeg(
  BuildContext context, {
  required FeedItem item,
  required ShareCardDesign design,
}) async {
  final image = await captureOffscreen(
    context,
    width: shareCardSize.width,
    height: shareCardSize.height,
    builder: (key) =>
        ShareCardFrame(boundaryKey: key, item: item, design: design),
    capture: (key) => renderShareCard(context, key, item: item, design: design),
  );
  try {
    return await encodeJpeg(image);
  } finally {
    image.dispose();
  }
}
