import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Size;

import '../../models/models.dart';

/// A ride card's size, laid out in logical pixels; rendered at
/// [shareCardPixelRatio], i.e. a 1080×1350 (4:5) image.
const shareCardSize = Size(360, 450);
const shareCardPixelRatio = 3.0;

/// What's behind the stats on a ride card.
enum ShareBackground {
  bike('Bike photo'),
  photo('Your photo'),
  map('Route map'),
  plain('Plain');

  const ShareBackground(this.label);

  final String label;
}

/// How the route map behind a card is coloured.
enum MapStyle {
  /// OpenStreetMap's usual street map.
  light('Light'),

  /// The same map in night colours.
  dark('Dark');

  const MapStyle(this.label);

  final String label;
}

/// How a ride card is laid out.
enum ShareCardStyle {
  /// A magazine cover: the photo, the ride's name and a huge distance.
  poster('Poster'),

  /// The route as the hero, glowing and coloured by speed.
  trace('Trace', mapStyle: MapStyle.dark),

  /// The original card: speeds and route over the background.
  classic('Original'),

  // ── Minimal ──
  /// Strava's stats sticker: route and three numbers, centred.
  sticker('Stats sticker', mapStyle: MapStyle.dark),

  /// A frosted-glass panel of stats.
  glass('Glass'),

  /// Photo above, brand colour below, top speed where they meet.
  split('Split'),

  /// A sports broadcast: scorebug and lower third.
  broadcast('Broadcast'),

  // ── Editorial ──
  /// A magazine cover with cover lines.
  magazine('Magazine', mapStyle: MapStyle.dark),

  /// One huge serif numeral.
  serif('Serif', mapStyle: MapStyle.dark),

  // ── Bold ──
  /// The distance cut out of paper, the photo through it.
  knockout('Knockout'),

  /// The destination repeated, outlined, one line lit.
  echo('Echo', mapStyle: MapStyle.dark),

  /// Black boxes, a yellow block, mono labels.
  brutalist('Brutalist'),

  /// The photo in two inks under big type.
  duotone('Duotone'),

  /// A two-ink risograph print.
  riso('Riso'),

  /// Every number on its own line, filling the width.
  stacked('Stacked', mapStyle: MapStyle.dark),

  // ── Retro ──
  /// A Polaroid taped down, with a sticky note of numbers.
  polaroid('Polaroid'),

  /// A strip of 35mm film on a light table.
  filmStrip('Film strip'),

  /// A vintage road-race poster.
  racePoster('Race poster'),

  // ── Screens ──

  /// A neon sign on a brick wall.
  neon('Neon', mapStyle: MapStyle.dark),

  // ── Craft ──

  /// A wall calendar with the day circled.
  calendar('Calendar'),

  // ── Moto ──
  /// Race telemetry: speed trace, sectors, track map.
  telemetry('Telemetry', mapStyle: MapStyle.dark),

  /// A motorcycle club's back patch.
  patch('Club patch', mapStyle: MapStyle.dark),

  // ── Data ──
  /// The climb as a mountain range.
  altitude('Altitude', mapStyle: MapStyle.dark),

  /// An engineering drawing of the route.
  blueprint('Blueprint'),

  /// The route as a metro line with stations.
  metro('Metro'),

  // ── Social ──

  /// A football game's gold player card.
  playerCard('Player card', mapStyle: MapStyle.dark),

  /// A phone's lock screen with the ride's notification.
  lockScreen('Lock screen', mapStyle: MapStyle.dark),

  /// "Your ride, wrapped".
  wrapped('Wrapped'),

  /// A bento box of tiles.
  bento('Bento'),

  /// A game's achievement unlocked.
  unlocked('Unlocked', mapStyle: MapStyle.dark),

  /// The picture in a circle with text round it.
  orbit('Orbit');

  const ShareCardStyle(this.label, {this.mapStyle = MapStyle.light});

  final String label;

  /// The map this style was designed over, until the rider picks another.
  final MapStyle mapStyle;
}

/// The rider's choices for a ride card.
@immutable
class ShareCardDesign {
  const ShareCardDesign(this.background,
      {this.photo, this.style = ShareCardStyle.poster, this.mapStyle});

  /// The bike's photo if it has one, else the route map, else plain.
  factory ShareCardDesign.initial(FeedItem item) => ShareCardDesign(
        item.bikePhotoUrl != null
            ? ShareBackground.bike
            : item.hasTrack
                ? ShareBackground.map
                : ShareBackground.plain,
      );

  final ShareBackground background;
  final ShareCardStyle style;

  /// The rider's own photo. Kept while another background is picked, so
  /// switching back doesn't lose it.
  final Uint8List? photo;

  /// The rider's pick of map colours; null for the style's own
  /// ([ShareCardStyle.mapStyle]).
  final MapStyle? mapStyle;

  /// The map colours the card is drawn with.
  MapStyle get map => mapStyle ?? style.mapStyle;

  ShareCardDesign withMapStyle(MapStyle mapStyle) => ShareCardDesign(background,
      photo: photo, style: style, mapStyle: mapStyle);

  /// The rider's own [photo] in place of the bike's on every photo card
  /// (null: back to the bike's). A map or plain card stays as it is.
  ShareCardDesign withOwnPhoto(Uint8List? photo) => ShareCardDesign(
        switch (background) {
          ShareBackground.bike ||
          ShareBackground.photo =>
            photo != null ? ShareBackground.photo : ShareBackground.bike,
          _ => background,
        },
        photo: photo,
        style: style,
        mapStyle: mapStyle,
      );

  /// A photo background: the rider's own, else the bike's.
  bool get onPhoto =>
      background == ShareBackground.bike || background == ShareBackground.photo;

  @override
  bool operator ==(Object other) =>
      other is ShareCardDesign &&
      other.background == background &&
      other.style == style &&
      other.map == map &&
      identical(other.photo, photo);

  @override
  int get hashCode =>
      Object.hash(background, style, map, identityHashCode(photo));
}
