import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../widgets/photo_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers/navigation.dart';
import '../providers/recorder.dart';
import '../providers/rider.dart';
import '../providers/settings.dart';
import '../theme.dart';
import '../widgets/back_to_home.dart';
import '../widgets/bike_chooser.dart';
import '../widgets/bike_form_sheet.dart';
import '../widgets/live_ride_map.dart';
import '../widgets/rolling_number.dart';
import '../widgets/ui.dart';
import 'post_ride_view.dart';
import '../units.dart';

/// Pick a bike and START; the live map and stats while riding; then the
/// finished ride, to save, share or delete ([PostRideView]). The ride itself is recorded by
/// [rideRecorderProvider] and [finishedRideProvider].
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key});

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  RideRecorder get _recorder => ref.read(rideRecorderProvider.notifier);

  bool _addingPhoto = false;

  /// A photo now, pinned where the rider is. Kept small (1280 px), so a
  /// ride's photos stay light to store and upload.
  Future<void> _addPhoto() async {
    if (_addingPhoto) return;
    setState(() => _addingPhoto = true);
    try {
      final photo = await pickPhoto(context,
          title: 'Add to your route', maxSide: 1280, quality: 72);
      if (photo == null || !mounted) return;
      final added = await _recorder.addPhoto(photo.file);
      if (!added && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Couldn\'t add that photo. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _addingPhoto = false);
    }
  }

  /// CANCEL: asks first if the ride has anything in it, then drops it and
  /// goes back to Home.
  Future<void> _cancelRide(Recording recording) async {
    final hasData =
        recording.secs > 0 || recording.km > 0 || recording.photos.isNotEmpty;
    if (hasData) {
      final ok = await confirm(context,
          title: 'Discard this ride?',
          message: 'Are you sure you want to discard this ride? Its route, '
              'time and photos will be deleted.',
          action: 'Discard');
      if (!ok || !mounted) return;
    }
    // It may have been finished meanwhile.
    if (ref.read(rideRecorderProvider).status == RideStatus.idle) return;
    _recorder.cancel();
    ref.read(currentTabProvider.notifier).show(AppTab.home);
  }

  @override
  void initState() {
    super.initState();
    // Asked before this page was built (from Home, say): ask now.
    ref.listenManual(backgroundLocationPromptProvider, (_, ask) {
      if (ask) _askForBackgroundLocation();
    }, fireImmediately: true);
  }

  /// Location only "While Using the App" can stop a ride recording once the
  /// screen is off: explain, and offer Settings (iPhone only; Android's
  /// foreground service keeps recording).
  Future<void> _askForBackgroundLocation() async {
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.location_on_outlined, color: AppColors.primary),
        title: const Text('Keep recording with the screen off'),
        content: const Text(
          'Throttle needs location set to "Always" to keep recording '
          'your ride when your phone is locked or you switch apps.\n\n'
          'With "While Using the App", recording can stop when the '
          'screen turns off.\n\n'
          'In Settings, tap Location and choose Always.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not now')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    ref.read(backgroundLocationPromptProvider.notifier).dismiss();
    if (allow == true) await allowBackgroundLocation();
  }

  @override
  Widget build(BuildContext context) {
    final recording = ref.watch(rideRecorderProvider);
    final finished = ref.watch(finishedRideProvider);
    // Each finished ride gets a fresh form (and ride card).
    if (finished != null) {
      return PostRideView(key: ValueKey(finished.ride.localId));
    }
    if (recording.status == RideStatus.idle) return _buildChooser(recording);
    return _buildLive(recording);
  }

  /// Before the ride: START up top, the motorcycle to credit below it. Who
  /// can see the ride is decided after it.
  Widget _buildChooser(Recording recording) {
    final bikesState = ref.watch(myBikesProvider);
    final bikes = bikesState.value;
    final loadingBikes = bikesState.isLoading && bikes == null;
    return ListView(
      // Clear of the floating tab bar.
      padding: EdgeInsets.fromLTRB(
          0, 5, 0, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const BackToHome(),
              Row(
                children: [
                  const BlinkDot(),
                  const SizedBox(width: 8),
                  Text(recording.gps, style: monoStyle(size: 11, tracking: 0)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('Choose your ride', style: displayStyle(size: 32)),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SheenButton(
            onTap: () => _recorder.ride(),
            child: Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.play_arrow_rounded,
                      size: 30, color: AppColors.primaryForeground),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Start Ride',
                        style: displayStyle(
                            size: 20,
                            weight: FontWeight.w600,
                            color: AppColors.primaryForeground)),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      size: 26, color: AppColors.primaryForeground),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        RiseIn(
          child: BikeChooser(
            loading: loadingBikes,
            bikes: bikes ?? const [],
            selectedId: ref.watch(selectedBikeProvider)?.id,
            onSelect: (b) => ref.read(pickedBikeIdProvider.notifier).pick(b.id),
            // Saving a bike reloads the bikes, and with them this list.
            onAdd: () => showBikeFormSheet(context,
                defaultPrimary: bikes?.isEmpty ?? true),
          ),
        ),
        if (!loadingBikes && (bikes?.isEmpty ?? true))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Text(
              bikes == null
                  ? 'Couldn\'t load your bikes — this ride will count toward your primary bike.'
                  : 'Add your bike to see its km grow with every ride.',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.mutedForeground),
            ),
          ),
      ],
    );
  }

  /// During the ride: light by default, or dark if the rider set it in
  /// Settings ([rideDarkProvider]). Back and Cancel up top, the live map in
  /// a card, the speed big in orange, distance, time and average, then
  /// Pause and Finish.
  Widget _buildLive(Recording recording) {
    final riding = recording.status == RideStatus.riding;
    final units = context.units;
    final bike = ref.watch(selectedBikeProvider);
    final dark = ref.watch(rideDarkProvider);
    final background = ref.watch(backgroundLocationAllowedProvider).value;
    final c = _RideColors(dark);
    // The Shell keeps the status bar's inset out of the pages' padding; the
    // screen's ground runs up under it and down under the tab bar.
    final topInset = MediaQueryData.fromView(View.of(context)).padding.top;
    final navExtent = MediaQuery.paddingOf(context).bottom;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -topInset,
          left: 0,
          right: 0,
          bottom: -navExtent,
          child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), color: c.ground),
        ),
        Positioned.fill(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: [
                    BackToHome(
                        background: c.raised,
                        foreground: c.ink,
                        border: c.line),
                    const SizedBox(width: 12),
                    // GPS, as on the bike chooser, and whether recording
                    // carries on with the screen off.
                    Expanded(
                      child: _LocationStatus(
                          gps: recording.gps,
                          background: background,
                          colors: c),
                    ),
                    const SizedBox(width: 8),
                    // Drop this ride altogether.
                    Semantics(
                      button: true,
                      label: 'Cancel ride',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => _cancelRide(recording),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: c.raised,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.line),
                          ),
                          child:
                              Icon(Icons.close_rounded, size: 20, color: c.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (recording.restored)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.raised,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Throttle was closed during this ride. Everything up '
                    'to then is kept: RESUME to carry on, or FINISH.',
                    style: _inter(12, FontWeight.w400, c.dim, height: 1.3),
                  ),
                ),
              const SizedBox(height: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: LiveRideMap(
                            trail: recording.trail,
                            here: recording.here,
                            accuracyM: recording.hereAccuracy,
                            recording: riding &&
                                !recording.autoPaused &&
                                !recording.waitingToMove,
                            photos: [
                              for (final p in recording.photos)
                                if (p.media.placed)
                                  MapPhoto(LatLng(p.media.lat!, p.media.lng!),
                                      p.bytes),
                            ],
                          ),
                        ),
                        // Not off yet, or stopped at lights or in traffic:
                        // the clock waits.
                        Positioned(
                          top: 12,
                          left: 12,
                          right: 12,
                          child: _ClockNotice(
                            notice: recording.waitingToMove
                                ? _Notice.waiting
                                : recording.autoPaused
                                    ? _Notice.paused
                                    : null,
                          ),
                        ),
                        // Clear of the map's attribution under it.
                        Positioned(
                          left: 12,
                          bottom: 26,
                          child: _PhotoButton(
                            count: recording.photos.length,
                            busy: _addingPhoto,
                            onTap: _addPhoto,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // The bike, quietly, over its speed.
              if (bike != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(bike.name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _inter(13, FontWeight.w600, c.dim)),
                ),
              // The one big number; its digits roll as the speed changes.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: RollingNumber(
                  '${units.speed(recording.speedKmh).round()}',
                  style: displayStyle(
                          size: 128,
                          weight: FontWeight.w800,
                          color: AppColors.primary)
                      .copyWith(
                          height: 1.05,
                          letterSpacing: -128 * 0.05,
                          fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              Text(units.speedUnit.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: _inter(15, FontWeight.w600, c.ink, tracking: 1.2)),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    _LiveStat(
                        colors: c,
                        value: units.fixed(recording.km,
                            units.distance(recording.km) < 10 ? 2 : 1),
                        label: units.distanceUnit),
                    _LiveStat(
                        colors: c, value: clock(recording.secs), label: 'time'),
                    _LiveStat(
                        colors: c,
                        value: '${units.speed(recording.avgKmh).round()}',
                        label: 'avg ${units.speedUnit}'),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    20, 0, 20, MediaQuery.paddingOf(context).bottom + 14),
                child: Row(
                  children: [
                    Expanded(
                      child: _RideButton(
                        label: riding ? 'Pause' : 'Resume',
                        icon: riding
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        background: c.raised,
                        foreground: c.ink,
                        border: c.line,
                        onTap: () =>
                            riding ? _recorder.pause() : _recorder.ride(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RideButton(
                        label: 'Finish',
                        background: AppColors.primary,
                        foreground: AppColors.primaryForeground,
                        onTap: () => _recorder.finish(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The live screen's text: Inter at a size, weight and colour.
TextStyle _inter(double size, FontWeight weight, Color color,
        {double tracking = 0, double? height}) =>
    TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: tracking,
        height: height);

/// The live screen's colours, dark or light.
class _RideColors {
  const _RideColors(this.dark);

  final bool dark;

  Color get ground => dark ? AppColors.night : AppColors.background;
  Color get raised => dark ? AppColors.night2 : AppColors.card;
  Color get ink => dark ? Colors.white : AppColors.foreground;
  Color get dim =>
      dark ? Colors.white.withValues(alpha: 0.55) : AppColors.mutedForeground;
  Color get line =>
      dark ? Colors.white.withValues(alpha: 0.1) : AppColors.border;
}

/// GPS status over whether location works in the background, top left of
/// the live ride. "Background off" is a button: it opens the setting.
class _LocationStatus extends StatelessWidget {
  const _LocationStatus(
      {required this.gps, required this.background, required this.colors});

  final String gps;
  final bool? background;
  final _RideColors colors;

  @override
  Widget build(BuildContext context) {
    final locked = gps.startsWith('GPS locked');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            locked
                ? Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle, color: Color(0xFF2FB344)),
                  )
                : const BlinkDot(size: 7),
            const SizedBox(width: 7),
            Flexible(
              child: Text(gps,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _inter(13, FontWeight.w600, colors.ink)),
            ),
          ],
        ),
        if (background != null) ...[
          const SizedBox(height: 2),
          GestureDetector(
            onTap: background! ? null : allowBackgroundLocation,
            behavior: HitTestBehavior.opaque,
            child: Text(
              background! ? 'Background on' : 'Background off · Turn on',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _inter(12, FontWeight.w500,
                  background! ? colors.dim : AppColors.primary),
            ),
          ),
        ],
      ],
    );
  }
}

/// Pause / Finish: tall, rounded, one word.
class _RideButton extends StatelessWidget {
  const _RideButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.icon,
    this.border,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final Color? border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: border == null ? BorderSide.none : BorderSide(color: border!),
      ),
      child: InkWell(
        customBorder:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: foreground),
                const SizedBox(width: 8),
              ],
              Text(label,
                  style:
                      _inter(17, FontWeight.w700, foreground, tracking: -0.17)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A big number over a small label, in an equal third of the row.
class _LiveStat extends StatelessWidget {
  const _LiveStat(
      {required this.colors, required this.value, required this.label});

  final _RideColors colors;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          // Shrinks rather than clips in a narrow cell (e.g. 1:02:45).
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                maxLines: 1,
                style: _inter(28, FontWeight.w700, colors.ink, tracking: -0.56)
                    .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          const SizedBox(height: 2),
          Text(label, style: _inter(12, FontWeight.w500, colors.dim)),
        ],
      ),
    );
  }
}

/// Why the clock isn't running, over the live map.
enum _Notice {
  /// START pressed, not moving yet.
  waiting(
      Icons.two_wheeler_rounded, "Start your ride and we'll start the counter"),

  /// Stopped mid-ride.
  paused(Icons.pause_circle_filled_rounded,
      "don't worry we've paused your recording for you");

  const _Notice(this.icon, this.text);

  final IconData icon;
  final String text;
}

/// Over the map while the clock waits: for the rider to set off, or while
/// they're stopped.
class _ClockNotice extends StatelessWidget {
  const _ClockNotice({required this.notice});

  final _Notice? notice;

  @override
  Widget build(BuildContext context) {
    final notice = this.notice;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.3), end: Offset.zero)
                .animate(animation),
            child: child,
          ),
        ),
        child: notice == null
            ? const SizedBox(key: ValueKey(null), width: double.infinity)
            : Center(
                key: ValueKey(notice),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.night.withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(notice.icon, size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          notice.text,
                          textAlign: TextAlign.center,
                          style: _inter(13, FontWeight.w600, Colors.white,
                              height: 1.25),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Bottom left of the live map: a photo now, with how many so far.
class _PhotoButton extends StatelessWidget {
  const _PhotoButton(
      {required this.count, required this.busy, required this.onTap});

  final int count;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Add a photo to your route',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 8,
                  offset: const Offset(0, 2)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.primary))
                  : const Icon(Icons.add_a_photo_rounded,
                      size: 18, color: AppColors.primary),
              if (count > 0) ...[
                const SizedBox(width: 7),
                Text('$count',
                    style: _inter(14, FontWeight.w700, AppColors.foreground)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
