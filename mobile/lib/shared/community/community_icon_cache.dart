import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'buzz_community_icons';

/// Local cache of community icons keyed by relay URL, so a community's icon
/// renders instantly on later launches — and for an unreachable relay —
/// instead of blank-then-pop while the network fetch is in flight.
///
/// Not a secret, so `shared_preferences` (already a dependency) rather than
/// `flutter_secure_storage`. Keyed by relay URL, matching desktop's
/// `communityIconCache.ts` (`localStorage`, also keyed by relay URL) rather
/// than by community id, so re-pairing the same relay under a new community
/// entry still hits a warm cache.
class CommunityIconCache {
  final SharedPreferences _prefs;

  const CommunityIconCache(this._prefs);

  String? load(String relayUrl) => _loadAll()[relayUrl];

  Future<void> save(String relayUrl, String? icon) async {
    final cache = _loadAll();
    if (icon != null && icon.isNotEmpty) {
      cache[relayUrl] = icon;
    } else {
      cache.remove(relayUrl);
    }
    await _prefs.setString(_prefsKey, jsonEncode(cache));
  }

  Map<String, String> _loadAll() {
    final raw = _prefs.getString(_prefsKey);
    if (raw == null) return {};
    try {
      final parsed = jsonDecode(raw);
      if (parsed is! Map) return {};
      final result = <String, String>{};
      for (final entry in parsed.entries) {
        if (entry.key is String &&
            entry.value is String &&
            (entry.value as String).isNotEmpty) {
          result[entry.key as String] = entry.value as String;
        }
      }
      return result;
    } catch (_) {
      // Corrupt cache — fall through to empty so a bad blob can't crash the
      // app; the next successful fetch overwrites it.
      return {};
    }
  }
}
