import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../widgets/flags/flags_map.dart';

/// [flags] full screen, to pan and zoom around.
class FlagsMapScreen extends StatelessWidget {
  const FlagsMapScreen({super.key, required this.flags});

  final List<RideFlag> flags;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('Flags', style: displayStyle(size: 20))),
      body: FlagsMap(flags: flags, fullScreen: true),
    );
  }
}
