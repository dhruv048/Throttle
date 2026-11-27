import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/navigation.dart';
import '../theme.dart';

/// Back to Home from the Record tab (bike chooser, live ride, post-ride),
/// which has no tab bar. A ride being recorded carries on.
class BackToHome extends ConsumerWidget {
  const BackToHome({
    super.key,
    this.background = AppColors.card,
    this.foreground = AppColors.foreground,
    this.border = AppColors.border,
  });

  final Color background;
  final Color foreground;
  final Color border;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: 'Back',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => ref.read(currentTabProvider.notifier).show(AppTab.home),
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: border),
          ),
          // The chevron's point sits left of its box: nudge it to the
          // optical centre.
          padding: const EdgeInsets.only(right: 2),
          child: Icon(Icons.chevron_left_rounded, size: 24, color: foreground),
        ),
      ),
    );
  }
}
