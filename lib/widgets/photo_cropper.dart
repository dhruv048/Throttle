import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../theme.dart';

/// Lets the rider frame [bytes] (a photo) to [aspect] (width / height):
/// pinch to zoom, drag to move, the frame stays put. [circle] shows the
/// frame round (a profile photo), though the result is still square.
///
/// Returns the cropped JPEG (≤[maxSide] px on its longer side, at
/// [quality]), or null if the rider backs out.
Future<Uint8List?> cropPhoto(
  BuildContext context,
  Uint8List bytes, {
  required double aspect,
  bool circle = false,
  String title = 'Crop photo',
  double maxSide = 1600,
  int quality = 85,
}) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PhotoCropper(
        bytes: bytes,
        aspect: aspect,
        circle: circle,
        title: title,
        maxSide: maxSide,
        quality: quality,
      ),
    ),
  );
}

/// The photo, turned upright, and its size.
typedef _Upright = ({Uint8List bytes, int width, int height});

/// Bakes the photo's EXIF orientation in, so what's shown and what's cut
/// are the same pixels.
_Upright _upright(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Not a photo');
  final orientation = decoded.exif.imageIfd.orientation ?? 1;
  if (orientation == 1) {
    return (bytes: bytes, width: decoded.width, height: decoded.height);
  }
  final upright = img.bakeOrientation(decoded);
  return (
    bytes: img.encodeJpg(upright, quality: 95),
    width: upright.width,
    height: upright.height,
  );
}

// Off the UI thread. Top-level, so the closures sent to the isolate carry
// only the bytes (a closure made inside the State would carry it too, and a
// State can't be sent).
Future<_Upright> _uprightInBackground(Uint8List bytes) =>
    Isolate.run(() => _upright(bytes));

Future<Uint8List> _cutInBackground((Uint8List, Rect, double, int) job) =>
    Isolate.run(() => _cut(job));

/// [rect] (in [bytes]' pixels) cut out, shrunk to fit [maxSide], as JPEG.
Uint8List _cut((Uint8List bytes, Rect rect, double maxSide, int quality) job) {
  final (bytes, rect, maxSide, quality) = job;
  final source = img.decodeImage(bytes)!;
  final x = rect.left.round().clamp(0, source.width - 1);
  final y = rect.top.round().clamp(0, source.height - 1);
  final w = rect.width.round().clamp(1, source.width - x);
  final h = rect.height.round().clamp(1, source.height - y);
  var out = img.copyCrop(source, x: x, y: y, width: w, height: h);
  final longest = math.max(out.width, out.height);
  if (longest > maxSide) {
    final k = maxSide / longest;
    out = img.copyResize(out,
        width: (out.width * k).round(),
        height: (out.height * k).round(),
        interpolation: img.Interpolation.average);
  }
  return img.encodeJpg(out, quality: quality);
}

class PhotoCropper extends StatefulWidget {
  const PhotoCropper({
    super.key,
    required this.bytes,
    required this.aspect,
    this.circle = false,
    this.title = 'Crop photo',
    this.maxSide = 1600,
    this.quality = 85,
  });

  final Uint8List bytes;
  final double aspect;
  final bool circle;
  final String title;
  final double maxSide;
  final int quality;

  @override
  State<PhotoCropper> createState() => _PhotoCropperState();
}

class _PhotoCropperState extends State<PhotoCropper> {
  _Upright? _photo;
  Object? _error;
  bool _cutting = false;

  /// Zoom over "just covers the frame" (1), and the photo's centre from
  /// the frame's, in screen points.
  double _zoom = 1;
  Offset _offset = Offset.zero;

  double _startZoom = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;

  /// Where the frame is, from the last layout.
  Rect _frame = Rect.zero;

  static const _maxZoom = 6.0;

  @override
  void initState() {
    super.initState();
    _uprightInBackground(widget.bytes).then((photo) {
      if (mounted) setState(() => _photo = photo);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
    });
  }

  /// Points per photo pixel at zoom 1: the photo just covers the frame.
  double _coverScale(_Upright p) =>
      math.max(_frame.width / p.width, _frame.height / p.height);

  /// Keeps the photo over the whole frame.
  Offset _clamp(Offset o, double zoom) {
    final p = _photo!;
    final s = _coverScale(p) * zoom;
    final dx = math.max(0.0, (p.width * s - _frame.width) / 2);
    final dy = math.max(0.0, (p.height * s - _frame.height) / 2);
    return Offset(o.dx.clamp(-dx, dx), o.dy.clamp(-dy, dy));
  }

  void _onStart(ScaleStartDetails d) {
    _startZoom = _zoom;
    _startOffset = _offset;
    _startFocal = d.localFocalPoint - _frame.center;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    if (_photo == null) return;
    final zoom = (_startZoom * d.scale).clamp(1.0, _maxZoom);
    final ratio = zoom / _startZoom;
    final focal = d.localFocalPoint - _frame.center;
    // The point under the fingers stays under them as it zooms.
    final offset = focal - (_startFocal - _startOffset) * ratio;
    setState(() {
      _zoom = zoom;
      _offset = _clamp(offset, zoom);
    });
  }

  /// Double tap: in to 2×, or back out.
  void _onDoubleTap() {
    if (_photo == null) return;
    setState(() {
      _zoom = _zoom > 1.01 ? 1 : 2;
      _offset = _clamp(_offset, _zoom);
    });
  }

  Future<void> _done() async {
    final p = _photo;
    if (p == null || _cutting) return;
    setState(() => _cutting = true);
    final s = _coverScale(p) * _zoom;
    // The frame, in the photo's pixels.
    final rect = Rect.fromCenter(
      center:
          Offset(p.width / 2 - _offset.dx / s, p.height / 2 - _offset.dy / s),
      width: _frame.width / s,
      height: _frame.height / s,
    );
    final job = (p.bytes, rect, widget.maxSide, widget.quality);
    try {
      final out = await _cutInBackground(job);
      if (mounted) Navigator.of(context).pop(out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cutting = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn\'t crop that photo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(widget.title,
            style: displayStyle(size: 18, color: Colors.white)),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _photo == null || _cutting ? null : _done,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.primaryForeground,
                visualDensity: VisualDensity.compact,
              ),
              child: _cutting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.primaryForeground))
                  : const Text('Use photo',
                      style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(child: _cropArea()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Text('Pinch to zoom · drag to move',
                  style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.6))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cropArea() {
    if (_error != null) {
      return Center(
        child: Text('Couldn\'t open that photo.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.7))),
      );
    }
    return LayoutBuilder(builder: (context, box) {
      const margin = 24.0;
      final maxW = box.maxWidth - margin * 2;
      final maxH = box.maxHeight - margin * 2;
      var w = maxW;
      var h = w / widget.aspect;
      if (h > maxH) {
        h = maxH;
        w = h * widget.aspect;
      }
      final frame = Rect.fromCenter(
          center: Offset(box.maxWidth / 2, box.maxHeight / 2),
          width: w,
          height: h);
      if (frame != _frame) {
        _frame = frame;
        if (_photo != null) _offset = _clamp(_offset, _zoom);
      }
      final p = _photo;
      if (p == null) {
        return const Center(
            child: CircularProgressIndicator(color: AppColors.primary));
      }
      final s = _coverScale(p) * _zoom;
      final shown = Rect.fromCenter(
          center: frame.center + _offset,
          width: p.width * s,
          height: p.height * s);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: _onStart,
        onScaleUpdate: _onUpdate,
        onDoubleTap: _onDoubleTap,
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: shown,
              child: Image.memory(p.bytes,
                  fit: BoxFit.fill, gaplessPlayback: true),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                    painter: _FramePainter(frame, circle: widget.circle)),
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// Dims everything outside the frame and outlines it, with thirds inside
/// a rectangular one.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, {required this.circle});

  final Rect frame;
  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = circle
        ? (Path()..addOval(frame))
        : (Path()
          ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(4))));
    canvas.drawPath(
      Path.combine(
          PathOperation.difference, Path()..addRect(Offset.zero & size), hole),
      Paint()..color = Colors.black.withValues(alpha: 0.72),
    );
    canvas.drawPath(
      hole,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    if (circle) return;
    final thirds = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = frame.left + frame.width * i / 3;
      final y = frame.top + frame.height * i / 3;
      canvas.drawLine(Offset(x, frame.top), Offset(x, frame.bottom), thirds);
      canvas.drawLine(Offset(frame.left, y), Offset(frame.right, y), thirds);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.frame != frame || old.circle != circle;
}
