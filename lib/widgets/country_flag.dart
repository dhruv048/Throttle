import 'package:flutter/material.dart';

import '../countries.dart';

/// A rider's country as its flag; nothing when they haven't one.
class CountryFlag extends StatelessWidget {
  const CountryFlag(this.code, {super.key, this.size = 22});

  final String? code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final flag = flagEmoji(code);
    if (flag.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: countryName(code),
      excludeSemantics: true,
      child: Text(flag, style: TextStyle(fontSize: size, height: 1.1)),
    );
  }
}

/// [name] with the rider's flag after it.
class NameWithFlag extends StatelessWidget {
  const NameWithFlag(this.name,
      {super.key, required this.country, required this.style, this.flagSize});

  final String name;
  final String? country;
  final TextStyle style;
  final double? flagSize;

  @override
  Widget build(BuildContext context) {
    final hasFlag = flagEmoji(country).isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
        if (hasFlag) ...[
          SizedBox(width: (style.fontSize ?? 14) * 0.4),
          CountryFlag(country, size: flagSize ?? (style.fontSize ?? 14) * 0.8),
        ],
      ],
    );
  }
}
