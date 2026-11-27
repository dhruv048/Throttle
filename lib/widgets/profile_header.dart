import 'package:flutter/material.dart';

import '../countries.dart';
import '../format.dart';
import '../models/models.dart';
import '../pro/upgrade.dart';
import '../theme.dart';
import 'country_flag.dart';
import 'rider_avatar.dart';
import 'skeleton.dart';

/// A rider's avatar, @username (with their country's flag) and "city ·
/// country"; placeholders while [profile] loads. The username stays on one
/// line, shrinking to fit.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.profile,
    required this.avatarSize,
    this.loading = false,
    this.followers,
    this.trailing,
  });

  final Profile? profile;
  final double avatarSize;
  final bool loading;

  /// Shown after the city and country, when given (the rider's own
  /// profile).
  final int? followers;

  /// Beside the name (e.g. Settings).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final profile = this.profile;
    final details = [
      if (profile?.city?.isNotEmpty == true) profile!.city!,
      if (countryName(profile?.country) != null) countryName(profile?.country)!,
      if (followers != null)
        '${formatNumber(followers!)} ${followers == 1 ? 'follower' : 'followers'}',
    ].join(' · ');
    return Row(
      children: [
        if (loading)
          Expanded(
            child: Shimmer(
              child: Row(
                children: [
                  SkeletonBox.circle(size: avatarSize),
                  const SizedBox(width: 16),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 170, height: 30),
                      SizedBox(height: 8),
                      SkeletonBox(width: 120, height: 11),
                    ],
                  ),
                ],
              ),
            ),
          )
        else ...[
          RiderAvatar(
              initials: profile?.initials ?? '',
              photoUrl: profile?.avatarUrl,
              size: avatarSize),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      NameWithFlag(profile?.shownName ?? 'Rider',
                          country: profile?.country,
                          style: displayStyle(size: 30)),
                      // Throttle Pro.
                      if (profile?.isPro ?? false) ...[
                        const SizedBox(width: 10),
                        const ProBadge(size: 13),
                      ],
                    ],
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(details, style: monoStyle(size: 11, tracking: 0)),
                ],
              ],
            ),
          ),
        ],
        if (trailing != null) trailing!,
      ],
    );
  }
}
