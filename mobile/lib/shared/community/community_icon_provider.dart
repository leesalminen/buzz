import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;

import '../theme/theme_provider.dart';
import 'community_icon_cache.dart';
import 'community_icon_service.dart';

/// Dedicated HTTP client for NIP-11 icon fetches, kept separate from
/// `relayClientProvider` since it talks to arbitrary (not-yet-active)
/// relays by base URL, not the currently-active community's client.
final communityIconHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final communityIconCacheProvider = Provider<CommunityIconCache>((ref) {
  return CommunityIconCache(ref.watch(savedPrefsProvider));
});

/// Cached icon for [relayUrl], read synchronously so a community's avatar can
/// render it as a placeholder the instant a widget mounts — before the
/// network fetch in [communityIconProvider] has a chance to resolve. Mirrors
/// desktop's `placeholderData: loadCachedCommunityIcon(...)`
/// (`useCommunityIcons.ts`).
final communityIconCacheEntryProvider = Provider.family<String?, String>((
  ref,
  relayUrl,
) {
  return ref.watch(communityIconCacheProvider).load(relayUrl);
});

/// Fetches a community's icon from its relay's NIP-11 document.
///
/// Kept alive for the lifetime of the app (never auto-disposed) so switching
/// away from and back to a community screen reuses the already-fetched
/// result instead of re-hitting the relay on every rebuild.
///
/// Only a [CommunityIconFetched] result is written to
/// [communityIconCacheProvider] — including a `null` icon, so an admin
/// removing the icon propagates to disk instead of leaving the old one
/// cached forever. [CommunityIconUnavailable] deliberately leaves the cache
/// untouched: a transport/parse failure says nothing about whether the icon
/// still exists, so overwriting the cache on every network hiccup would
/// erase a perfectly good icon the moment the relay is briefly unreachable —
/// exactly the offline case the cache exists to cover. See
/// [CommunityIconResult] for the full reasoning.
final communityIconProvider =
    FutureProvider.family<CommunityIconResult, String>((ref, relayUrl) async {
      ref.keepAlive();

      final client = ref.watch(communityIconHttpClientProvider);
      final cache = ref.watch(communityIconCacheProvider);

      final result = await fetchCommunityIcon(client, relayUrl);
      if (result case CommunityIconFetched(:final icon)) {
        await cache.save(relayUrl, icon);
      }
      return result;
    });

/// The best icon available for [relayUrl] right now.
///
/// [communityIconProvider] resolving to [CommunityIconFetched] is
/// authoritative — including its `icon` being `null` (the community really
/// has none right now), which must override any stale cache entry rather
/// than defer to it. Only while the fetch is still loading, or once it
/// settles as [CommunityIconUnavailable], does this fall back to the
/// persisted cache entry.
///
/// This has to branch on the result type; `fetch.value?.icon ?? cached` would
/// silently reintroduce the bug the sealed type exists to prevent, because
/// `??` collapses "no icon set" and "no answer yet" into the same fallback —
/// so a removed icon would keep rendering from cache for the whole session.
final resolvedCommunityIconProvider = Provider.family<String?, String>((
  ref,
  relayUrl,
) {
  final fetch = ref.watch(communityIconProvider(relayUrl));
  final result = fetch.value;
  if (result case CommunityIconFetched(:final icon)) {
    return icon;
  }
  // Loading, or the fetch came back Unavailable — use whatever is cached
  // from a previous successful fetch.
  return ref.watch(communityIconCacheEntryProvider(relayUrl));
});
