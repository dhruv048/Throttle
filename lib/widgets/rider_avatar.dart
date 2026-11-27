import 'package:flutter/material.dart';
import '../theme.dart';
import 'skeleton.dart';

/// Six muted, opaque fills, one per person (picked from their initials), so
/// a list reads as different people.
const _people = [
  Color(0xFFC98F6E),
  Color(0xFF6F9B7D),
  Color(0xFF7B86C7),
  Color(0xFFC47A9E),
  Color(0xFF8C9AB0),
  Color(0xFFC2A35A),
];

Color _personColor(String initials) {
  var h = 0;
  for (final c in initials.codeUnits) {
    h = (h * 31 + c) % 9973;
  }
  return _people[h % _people.length];
}

class RiderAvatar extends StatelessWidget {
  const RiderAvatar(
      {super.key, required this.initials, this.photoUrl, this.size = 36});

  final String initials;

  /// The rider's profile photo, if they've set one; their initials show
  /// while it loads, or if it can't.
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl;
    if (url == null || url.isEmpty) return _initials();
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _initials(),
            NetworkPhoto(url, fallback: const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }

  Widget _initials() {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: initials.isEmpty ? AppColors.secondary : _personColor(initials),
        shape: BoxShape.circle,
      ),
      child: initials.isEmpty
          ? Icon(Icons.person,
              size: size * 0.5, color: AppColors.mutedForeground)
          : Text(
              initials,
              style: TextStyle(
                  fontSize: (size * 0.36).clamp(11, 28),
                  fontWeight: FontWeight.w600,
                  height: 1,
                  color: Colors.white),
            ),
    );
  }
}
