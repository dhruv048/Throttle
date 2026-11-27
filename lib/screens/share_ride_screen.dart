import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../pro/pro.dart';
import '../pro/upgrade.dart';
import '../theme.dart';
import '../widgets/photo_picker.dart';
import '../units.dart';
import '../widgets/capture.dart';
import '../widgets/share_card.dart';
import '../widgets/share_cards/kit.dart';

/// Every ride card at once, each style on the ride's photo and on its route
/// map; tap one to see it big, change its photo and share it as a
/// 1080×1350 (4:5) image.
class ShareRideScreen extends ConsumerStatefulWidget {
  const ShareRideScreen(
      {super.key, required this.item, this.design, this.showDone = false});

  final FeedItem item;

  /// The card's design, when it's also used elsewhere (the card posted with
  /// a ride): changes made here show up there too.
  final ValueNotifier<ShareCardDesign>? design;

  /// A Done button in the app bar (after a ride: it finishes the ride's
  /// page too). The route pops with true when it's pressed.
  final bool showDone;

  @override
  ConsumerState<ShareRideScreen> createState() => _ShareRideScreenState();
}

class _ShareRideScreenState extends ConsumerState<ShareRideScreen> {
  /// One per card, so each keeps its state as the photo changes.
  final _cardKeys = <ShareCardDesign, GlobalKey>{};
  late final ValueNotifier<ShareCardDesign> _design =
      widget.design ?? ValueNotifier(ShareCardDesign.initial(item));

  FeedItem get item => widget.item;

  @override
  void dispose() {
    if (widget.design == null) _design.dispose();
    super.dispose();
  }

  /// The cards to pick from: every style on the photo (the rider's own,
  /// else the bike's) and on the route map, whichever the ride has; plain
  /// when it has neither.
  List<ShareCardDesign> _cards(ShareCardDesign design) {
    final photo = design.photo != null
        ? ShareBackground.photo
        : item.bikePhotoUrl != null
            ? ShareBackground.bike
            : null;
    final hasTrack = item.hasTrack;
    final backgrounds = [
      if (photo != null) photo,
      if (hasTrack) ShareBackground.map,
      if (photo == null && !hasTrack) ShareBackground.plain,
    ];
    return [
      for (final style in ShareCardStyle.values)
        for (final background in backgrounds)
          ShareCardDesign(background,
              photo: design.photo,
              style: style,
              // The card posted with the ride, on the map it was posted on.
              mapStyle:
                  style == design.style && background == ShareBackground.map
                      ? design.mapStyle
                      : null),
    ];
  }

  /// The card, big, popped up over this page.
  Future<void> _open(ShareCardDesign card) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.75),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => Stack(
        children: [
          // The cards behind, blurred, so this one stands out.
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: const SizedBox.expand(),
            ),
          ),
          ShareCardPreview(item: item, card: card, design: _design),
        ],
      ),
      transitionBuilder: (_, animation, __, child) {
        final curve =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.0).animate(curve),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Share ride', style: displayStyle(size: 20)),
        actions: [
          if (widget.showDone)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _DoneButton(onTap: () => Navigator.of(context).pop(true)),
            ),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<ShareCardDesign>(
          valueListenable: _design,
          builder: (context, design, _) {
            final cards = _cards(design);
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Text('Tap a card to see it big and share it.',
                        style: monoStyle(size: 11, tracking: 0)),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 16,
                      // The card, then its name under it.
                      childAspectRatio: 0.68,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (context, i) => _tile(design, cards[i]),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// One card: tap to see it big.
  Widget _tile(ShareCardDesign design, ShareCardDesign card) {
    // The one posted with the ride.
    final current = widget.design != null && design == card;
    final key = _cardKeys.putIfAbsent(
        ShareCardDesign(card.background, style: card.style), GlobalKey.new);
    // Throttle Pro: the rest are shown, locked.
    final locked = !Pro.cardIsFree(card.style) && !ref.watch(isProProvider);
    return Semantics(
      button: true,
      label: 'The ${card.style.label} card, ${card.background.label}'
          '${locked ? (Pro.salesOpen ? '. Upgrade to unlock' : '. Coming with Pro') : ''}',
      child: GestureDetector(
        onTap: () =>
            locked ? showUpgradeSheet(context, ProFeature.cards) : _open(card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: shareCardSize.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CardBox(
                    highlight: current,
                    child: ShareCardFrame(
                        boundaryKey: key, item: item, design: card),
                  ),
                  if (locked) ...[
                    // Dimmed a touch, with a lock in the corner.
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.night.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.lock_rounded,
                            size: 15, color: Colors.white),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                // Its number, to tell the many styles apart.
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    (card.style.index + 1).toString().padLeft(2, '0'),
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.mutedForeground),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: card.style.label,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      TextSpan(
                          text: '  ${card.background.label}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.mutedForeground)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (current)
                  const Icon(Icons.check_circle,
                      size: 16, color: AppColors.primary)
                else if (locked)
                  const ProBadge(size: 9),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One card, big, popped up over the cards, to share; on a photo card, the
/// photo can be changed (the rider's own photo goes on every photo card).
/// [design] is the card posted with the ride: sharing a card makes it that
/// one.
class ShareCardPreview extends StatefulWidget {
  const ShareCardPreview({
    super.key,
    required this.item,
    required this.card,
    required this.design,
  });

  final FeedItem item;
  final ShareCardDesign card;
  final ValueNotifier<ShareCardDesign> design;

  @override
  State<ShareCardPreview> createState() => _ShareCardPreviewState();
}

class _ShareCardPreviewState extends State<ShareCardPreview> {
  final _key = GlobalKey();
  late ShareCardDesign _card = widget.card;
  bool _sharing = false;

  FeedItem get item => widget.item;

  /// Puts the rider's own photo on the card (and every photo card).
  Future<void> _choosePhoto() async {
    final picked = await pickPhoto(context,
        title: 'Card photo',
        cropAspect: shareCardSize.width / shareCardSize.height);
    if (picked == null || !mounted) return;
    final photo = Uint8List.fromList(picked.bytes);
    widget.design.value = widget.design.value.withOwnPhoto(photo);
    // A map card asked for a photo: this style, on it.
    setState(() => _card = ShareCardDesign(ShareBackground.photo,
        photo: photo, style: _card.style));
  }

  /// Back to the bike's photo.
  void _useBikePhoto() {
    widget.design.value = widget.design.value.withOwnPhoto(null);
    setState(() => _card = _card.withOwnPhoto(null));
  }

  void _setMapStyle(MapStyle style) =>
      setState(() => _card = _card.withMapStyle(style));

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    widget.design.value = _card; // the one posted with the ride
    try {
      final image =
          await renderShareCard(context, _key, item: item, design: _card);
      final Uint8List png;
      try {
        png = await encodePng(image);
      } finally {
        image.dispose();
      }

      if (!mounted) return;
      final bike = item.bikeText == null ? '' : ' on my ${item.bikeText}';
      await shareRideImage(png,
          text: '${context.units.shortText(item.ride.distanceKm)} ride$bike '
              '— recorded with Throttle',
          origin: _key.currentContext ?? context);
    } catch (e) {
      debugPrint('Couldn\'t share the ride card: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t share it. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// Above and below the card: its name, the buttons, the bike-photo link.
  static const _chrome = 48.0 + 12 + 20 + 56 + 44;

  /// The map colours picker, on a map card.
  static const _mapPicker = 40.0 + 12;

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final canUseBikePhoto =
        card.background == ShareBackground.photo && item.bikePhotoUrl != null;
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    final onMap = showsMap(item, card);
    final chrome = _chrome + (onMap ? _mapPicker : 0);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: LayoutBuilder(builder: (context, constraints) {
            // As big as fits, the name and buttons lined up with it.
            final aspect = shareCardSize.aspectRatio;
            final height = (constraints.maxHeight - chrome)
                .clamp(0.0, constraints.maxWidth / aspect);
            final width = height * aspect;
            return Center(
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(card.style.label,
                                    style: displayStyle(
                                        size: 20, color: Colors.white)),
                                Text(card.background.label,
                                    style: monoStyle(
                                        size: 11,
                                        tracking: 0,
                                        color: Colors.white60)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                            style: IconButton.styleFrom(
                                backgroundColor: Colors.white12),
                            icon: const Icon(Icons.close,
                                color: Colors.white, size: 20),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: width,
                      height: height,
                      child: _CardBox(
                        radius: 18,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ShareCardFrame(
                                boundaryKey: _key, item: item, design: card),
                            if (_sharing)
                              const ColoredBox(
                                color: Colors.black45,
                                child: Center(
                                  child: CircularProgressIndicator(
                                      color: Colors.white),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (onMap) ...[
                      _MapStylePicker(
                        value: card.map,
                        onChanged: _sharing ? null : _setMapStyle,
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: FilledButton.icon(
                              onPressed: _sharing ? null : _choosePhoto,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.foreground,
                                shape: shape,
                              ),
                              icon: const Icon(Icons.image_outlined, size: 20),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                    card.onPhoto
                                        ? 'CHANGE IMAGE'
                                        : 'USE A PHOTO',
                                    maxLines: 1,
                                    style: displayStyle(size: 16)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: FilledButton.icon(
                              onPressed: _sharing ? null : _share,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                shape: shape,
                              ),
                              icon: const Icon(Icons.ios_share,
                                  size: 20, color: AppColors.primaryForeground),
                              label: Text('SHARE',
                                  style: displayStyle(
                                      size: 18,
                                      color: AppColors.primaryForeground)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Same height either way, so nothing moves.
                    SizedBox(
                      height: 44,
                      child: canUseBikePhoto
                          ? TextButton(
                              onPressed: _sharing ? null : _useBikePhoto,
                              style: TextButton.styleFrom(
                                  foregroundColor: Colors.white70),
                              child: const Text('Use the bike photo instead'),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// A card's rounded, shadowed frame; outlined when [highlight]ed.
class _CardBox extends StatelessWidget {
  const _CardBox({
    required this.child,
    this.highlight = false,
    this.radius = 14,
  });

  final Widget child;
  final bool highlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: highlight ? AppColors.primary : Colors.transparent,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Light or dark map behind a map card: two halves of one pill, the chosen
/// one filled.
class _MapStylePicker extends StatelessWidget {
  const _MapStylePicker({required this.value, required this.onChanged});

  final MapStyle value;
  final ValueChanged<MapStyle>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Icon(Icons.map_outlined, size: 18, color: Colors.white70),
          ),
          for (final style in MapStyle.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: style == value,
                label: '${style.label} map',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onChanged == null ? null : () => onChanged!(style),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: style == value ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Text(
                      style.label.toUpperCase(),
                      style: displayStyle(
                          size: 14,
                          color: style == value
                              ? AppColors.foreground
                              : Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Done, in the app bar: filled in the primary colour so it reads as the
/// way out, small enough that the title keeps the focus.
class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    return Semantics(
      button: true,
      label: 'Done',
      excludeSemantics: true,
      child: Material(
        color: AppColors.primary,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: const SizedBox(
            height: 34,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: Text('Done',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryForeground)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
