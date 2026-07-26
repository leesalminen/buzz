import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../theme/theme.dart';
import '../widgets/avatar_image.dart';
import 'community_icon_provider.dart';

/// Community avatar that renders the community's relay-hosted icon (NIP-11
/// `icon` field, see `fetchCommunityIcon`) when one is available, falling
/// back to a letter avatar derived from [name] otherwise.
///
/// Every failure mode on the way to an icon — unreachable relay, non-2xx
/// response, malformed JSON, missing/empty `icon` field, or an undecodable
/// `data:image/*` payload — resolves to the letter avatar silently: the first
/// four are handled by [resolvedCommunityIconProvider] returning `null`, and
/// [AvatarImage] itself guards the last one (bad base64) via its own
/// `errorBuilder`. Callers never need to special-case any of them.
class CommunityAvatar extends ConsumerWidget {
  final String? name;
  final String? relayUrl;
  final double radius;

  const CommunityAvatar({
    super.key,
    required this.name,
    required this.relayUrl,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trimmedName = name?.trim();
    final initial = trimmedName != null && trimmedName.isNotEmpty
        ? trimmedName.substring(0, 1).toUpperCase()
        : '?';

    final relay = relayUrl;
    final icon = relay == null
        ? null
        : ref.watch(resolvedCommunityIconProvider(relay));

    return AvatarImage(
      imageUrl: icon,
      radius: radius,
      backgroundColor: context.colors.primaryContainer,
      fallback: Text(
        initial,
        style: context.textTheme.labelMedium?.copyWith(
          color: context.colors.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
