import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/navigation.dart';
import '../providers/notifications.dart';
import '../theme.dart';

/// The bottom bar: Home, Discover, a raised orange Record button,
/// Notifications and Profile, in [AppTab] order. Full width, frosted, with a
/// hairline on top; it floats over the pages.
class ThrottleBottomNav extends ConsumerWidget {
  const ThrottleBottomNav({
    super.key,
    required this.tab,
    required this.onChanged,
  });

  final AppTab tab;
  final ValueChanged<AppTab> onChanged;

  /// The bar above the home indicator's inset.
  static const _height = 62.0;

  /// How far the Record button rises above the bar.
  static const _lift = 22.0;

  /// How much of the screen's bottom the bar covers (it floats over the
  /// pages, which scroll on under it): the bar, and the Record button's rise
  /// with a gap above it, so what's pinned to a page's foot stays clear.
  static double extent(BuildContext context) =>
      _height + MediaQuery.viewPaddingOf(context).bottom + _lift + 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationCountProvider).value ?? 0;
    final padding = MediaQuery.viewPaddingOf(context);
    // The Record button rises above the bar, so the box includes that
    // headroom: taps outside a Stack's bounds never reach its children.
    return SizedBox(
      height: _height + padding.bottom + _lift,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  height: _height + padding.bottom,
                  padding: EdgeInsets.fromLTRB(12 + padding.left, 10,
                      12 + padding.right, padding.bottom),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.92),
                    border: Border(
                        top: BorderSide(
                            color:
                                AppColors.foreground.withValues(alpha: 0.08))),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          child: _tab(AppTab.home, 'Home', Icons.home_outlined,
                              Icons.home_rounded)),
                      Expanded(
                          child: _tab(AppTab.discover, 'Discover',
                              Icons.explore_outlined, Icons.explore_rounded)),
                      const Expanded(child: SizedBox.shrink()),
                      Expanded(
                          child: _tab(
                              AppTab.notifications,
                              'Alerts',
                              Icons.notifications_outlined,
                              Icons.notifications_rounded,
                              badge: unread,
                              semantics: unread > 0
                                  ? 'Notifications, $unread new'
                                  : 'Notifications')),
                      Expanded(
                          child: _tab(AppTab.profile, 'Profile',
                              Icons.person_outline, Icons.person_rounded)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Center(child: _recordTab()),
          ),
        ],
      ),
    );
  }

  Widget _tab(AppTab tab, String label, IconData icon, IconData selectedIcon,
      {int badge = 0, String? semantics}) {
    final selected = tab == this.tab;
    final color = selected ? AppColors.foreground : AppColors.mutedForeground;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: semantics ?? label,
      child: GestureDetector(
        onTap: () => onChanged(tab),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(selected ? selectedIcon : icon, size: 24, color: color),
                if (badge > 0)
                  Positioned(
                    top: -3,
                    right: -7,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.card, width: 2),
                      ),
                      child: Text(badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(
                              fontSize: 9,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryForeground)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: color)),
          ],
        ),
      ),
    );
  }

  Widget _recordTab() {
    final selected = tab == AppTab.record;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: 'Record',
      child: GestureDetector(
        onTap: () => onChanged(AppTab.record),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 68,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                    // The gap of page colour around it.
                    BoxShadow(color: AppColors.background, spreadRadius: 5),
                  ],
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: AppColors.primaryForeground, width: 3),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text('Record',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? AppColors.foreground
                          : AppColors.mutedForeground)),
            ],
          ),
        ),
      ),
    );
  }
}
