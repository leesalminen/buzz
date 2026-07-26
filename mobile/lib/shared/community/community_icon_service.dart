import 'dart:convert';

import 'package:http/http.dart' as http;

/// Result of trying to read a community's icon from its relay's NIP-11
/// document.
///
/// This is a sealed result rather than a plain `String?` because "no icon"
/// and "couldn't tell" are not the same outcome, and callers must not
/// conflate them: a relay that answers and says "no icon set" is a
/// definitive, cacheable fact, whereas a relay that's merely unreachable
/// (or answers with garbage) has told us nothing about whether an icon
/// exists — treating that as "no icon" would blow away a perfectly good
/// cached icon the moment the network hiccups, which defeats the whole
/// point of caching one for offline/flaky-connectivity use.
sealed class CommunityIconResult {
  const CommunityIconResult();
}

/// The NIP-11 document was read successfully. [icon] is the `icon` field's
/// value, or `null` when the field is missing/empty — that `null` is just as
/// authoritative as a real icon: the community currently has none, and any
/// previously cached icon should be cleared to match.
class CommunityIconFetched extends CommunityIconResult {
  final String? icon;
  const CommunityIconFetched(this.icon);
}

/// The document could not be read at all: unreachable relay, non-2xx
/// response, or malformed/non-object JSON. Callers should leave a
/// previously cached icon alone rather than clearing it.
class CommunityIconUnavailable extends CommunityIconResult {
  const CommunityIconUnavailable();
}

/// Fetches a community's icon from its relay's NIP-11 relay information
/// document.
///
/// Buzz extension to NIP-43 + standard NIP-11: an admin/owner publishes a
/// kind:9033 command carrying a `["icon", value]` tag; the relay validates
/// the sender's role and stores the icon per community, serving it back in
/// the standard `icon` field of the NIP-11 document. The value is a small
/// `data:image/*;base64,...` URL (downscaled client-side before publish), so
/// it renders straight from the document — even for an INACTIVE community,
/// with no cross-relay media fetch behind another relay's auth wall. See
/// `desktop/src/shared/api/communityProfile.ts` for the desktop mirror of
/// this mechanism.
///
/// A plain unauthenticated HTTP GET on the relay's HTTP base URL with
/// `Accept: application/nostr+json` is all that's needed — no WebSocket
/// session, so this works even while disconnected.
///
/// Unlike desktop's Tauri command, mobile's `Community.relayUrl` is already
/// an http/https base URL (`RelayConfig.wsUrl` derives ws/wss *from* it, not
/// the other way around), so no ws->http rewrite is needed here.
///
/// Never throws — every transport/parse failure resolves to
/// [CommunityIconUnavailable], and a document read without a usable `icon`
/// field resolves to `CommunityIconFetched(null)`. See [CommunityIconResult]
/// for why callers must treat those two differently.
Future<CommunityIconResult> fetchCommunityIcon(
  http.Client client,
  String relayUrl,
) async {
  final uri = Uri.tryParse(relayUrl);
  if (uri == null) return const CommunityIconUnavailable();

  final http.Response response;
  try {
    response = await client.get(
      uri,
      headers: const {'Accept': 'application/nostr+json'},
    );
  } catch (_) {
    // Unreachable relay, DNS failure, timeout, TLS error, etc.
    return const CommunityIconUnavailable();
  }

  if (response.statusCode < 200 || response.statusCode >= 300) {
    return const CommunityIconUnavailable();
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(response.body);
  } catch (_) {
    return const CommunityIconUnavailable();
  }
  if (decoded is! Map) return const CommunityIconUnavailable();

  final icon = decoded['icon'];
  if (icon is! String || icon.isEmpty) return const CommunityIconFetched(null);
  return CommunityIconFetched(icon);
}
