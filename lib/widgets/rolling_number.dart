import 'package:flutter/material.dart';

/// A number whose digits roll like an odometer when it changes: each digit
/// that changes slides out and the new one slides in, up when the number
/// rises and down when it falls. Digits that stay the same hold still.
///
/// Digits are matched from the right, so 99 to 100 rolls the last two and
/// brings the new leading 1 in. Use a style with tabular figures so the
/// digits keep their width as they change.
class RollingNumber extends StatefulWidget {
  const RollingNumber(
    this.text, {
    super.key,
    required this.style,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
  });

  final String text;
  final TextStyle style;
  final Duration duration;
  final Curve curve;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  /// Whether the last change went up (digits roll upward) or down.
  bool _up = true;

  static num? _value(String s) =>
      num.tryParse(s.replaceAll(RegExp(r'[^0-9.\-]'), ''));

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    final from = _value(old.text);
    final to = _value(widget.text);
    if (from != null && to != null && from != to) _up = to > from;
  }

  @override
  Widget build(BuildContext context) {
    final chars = widget.text.characters.toList();
    final n = chars.length;
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < n; i++)
            _slot(chars[i], n - 1 - i), // position counted from the right
        ],
      ),
    );
  }

  Widget _slot(String char, int fromRight) {
    final key = ValueKey('$fromRight:$char');
    final dir = _up ? 1.0 : -1.0;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: widget.duration,
        switchInCurve: widget.curve,
        switchOutCurve: widget.curve,
        // Old and new digits share the slot; it sizes to the new one.
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.center,
          children: [...previous, if (current != null) current],
        ),
        transitionBuilder: (child, animation) {
          // The incoming digit rises from below (or drops from above); the
          // outgoing one leaves the other way, as an odometer turns.
          final incoming = child.key == key;
          final begin = Offset(0, incoming ? dir : -dir);
          return SlideTransition(
            position: Tween(begin: begin, end: Offset.zero).animate(animation),
            child: child,
          );
        },
        child: Text(char, key: key, style: widget.style),
      ),
    );
  }
}
