import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:buzz/shared/auth/auth.dart';
import 'package:buzz/shared/theme/theme.dart';

Future<ProviderContainer> _container({
  required http.Client client,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final instance = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      savedPrefsProvider.overrideWithValue(instance),
      communityIconHttpClientProvider.overrideWithValue(client),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('communityIconProvider', () {
    test(
      'resolves Fetched with the icon and persists it to the cache',
      () async {
        final client = http_testing.MockClient((request) async {
          return http.Response(
            jsonEncode({'icon': 'data:image/png;base64,AAAA'}),
            200,
          );
        });
        final container = await _container(client: client);
        const relayUrl = 'https://tetra.example.com';

        final result = await container.read(
          communityIconProvider(relayUrl).future,
        );

        expect(result, isA<CommunityIconFetched>());
        expect(
          (result as CommunityIconFetched).icon,
          'data:image/png;base64,AAAA',
        );
        // The fetch also warms the disk cache for the next launch.
        expect(
          container.read(communityIconCacheEntryProvider(relayUrl)),
          'data:image/png;base64,AAAA',
        );
      },
    );

    test(
      'resolves Unavailable on a non-2xx response, without throwing',
      () async {
        final client = http_testing.MockClient((request) async {
          return http.Response('server error', 500);
        });
        final container = await _container(client: client);
        const relayUrl = 'https://down.example.com';

        final result = await container.read(
          communityIconProvider(relayUrl).future,
        );

        expect(result, isA<CommunityIconUnavailable>());
      },
    );

    test(
      'a transport failure does NOT clear a previously cached icon',
      () async {
        final client = http_testing.MockClient((request) async {
          throw Exception('unreachable');
        });
        final container = await _container(
          client: client,
          prefs: {
            'buzz_community_icons': jsonEncode({
              'https://tetra.example.com': 'stale-icon',
            }),
          },
        );
        const relayUrl = 'https://tetra.example.com';

        // Cached value is available synchronously before the fetch settles.
        expect(
          container.read(communityIconCacheEntryProvider(relayUrl)),
          'stale-icon',
        );

        final result = await container.read(
          communityIconProvider(relayUrl).future,
        );

        expect(result, isA<CommunityIconUnavailable>());
        // The stale-but-still-possibly-valid icon must survive an
        // unreachable relay — that's the whole point of caching one for
        // offline/flaky-connectivity use. Erasing it here would mean going
        // offline and relaunching shows the letter avatar instead.
        expect(
          container.read(communityIconCacheEntryProvider(relayUrl)),
          'stale-icon',
        );
      },
    );

    test(
      'a successful fetch reporting no icon DOES clear a previously cached one',
      () async {
        final client = http_testing.MockClient((request) async {
          return http.Response(jsonEncode({'name': 'Tetra'}), 200);
        });
        final container = await _container(
          client: client,
          prefs: {
            'buzz_community_icons': jsonEncode({
              'https://tetra.example.com': 'old-icon',
            }),
          },
        );
        const relayUrl = 'https://tetra.example.com';

        final result = await container.read(
          communityIconProvider(relayUrl).future,
        );

        expect(result, isA<CommunityIconFetched>());
        expect((result as CommunityIconFetched).icon, isNull);
        // The relay definitively answered "no icon" (e.g. an admin removed
        // it) — that must propagate to disk, not leave the old icon cached.
        expect(
          container.read(communityIconCacheEntryProvider(relayUrl)),
          isNull,
        );
      },
    );
  });

  group('resolvedCommunityIconProvider', () {
    test('prefers the settled fetch result once it resolves', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response(jsonEncode({'icon': 'fresh-icon'}), 200);
      });
      final container = await _container(
        client: client,
        prefs: {
          'buzz_community_icons': jsonEncode({
            'https://tetra.example.com': 'stale-icon',
          }),
        },
      );
      const relayUrl = 'https://tetra.example.com';

      await container.read(communityIconProvider(relayUrl).future);

      expect(
        container.read(resolvedCommunityIconProvider(relayUrl)),
        'fresh-icon',
      );
    });

    test(
      'an authoritative null fetch result overrides the stale cache entry',
      () async {
        // Regression coverage: `fetch.value ?? cacheEntry` cannot express
        // this — an admin removing the icon resolves the fetch to
        // `CommunityIconFetched(null)`, and a naive `??` would fall through
        // to the (now stale) cache entry and keep rendering the removed
        // icon for the rest of the session.
        final client = http_testing.MockClient((request) async {
          return http.Response(jsonEncode({'name': 'Tetra'}), 200);
        });
        final container = await _container(
          client: client,
          prefs: {
            'buzz_community_icons': jsonEncode({
              'https://tetra.example.com': 'removed-icon',
            }),
          },
        );
        const relayUrl = 'https://tetra.example.com';

        await container.read(communityIconProvider(relayUrl).future);

        expect(container.read(resolvedCommunityIconProvider(relayUrl)), isNull);
      },
    );

    test(
      'falls back to the cache while the fetch is still in flight',
      () async {
        final unblock = Completer<http.Response>();
        final client = http_testing.MockClient((request) => unblock.future);
        final container = await _container(
          client: client,
          prefs: {
            'buzz_community_icons': jsonEncode({
              'https://tetra.example.com': 'cached-icon',
            }),
          },
        );
        const relayUrl = 'https://tetra.example.com';

        // Start the fetch (don't await it) and read the resolved value while
        // it's still pending — this is exactly the moment a widget renders
        // right after mount, before the network round-trip completes.
        container.listen(communityIconProvider(relayUrl), (_, _) {});
        expect(
          container.read(resolvedCommunityIconProvider(relayUrl)),
          'cached-icon',
        );

        // Let the fetch settle before the test (and container.dispose) ends,
        // so there's no dangling continuation left running afterward.
        unblock.complete(http.Response('not json', 500));
        await container.read(communityIconProvider(relayUrl).future);
      },
    );

    test(
      'falls back to the cache when the fetch settles Unavailable',
      () async {
        final client = http_testing.MockClient((request) async {
          throw Exception('unreachable');
        });
        final container = await _container(
          client: client,
          prefs: {
            'buzz_community_icons': jsonEncode({
              'https://tetra.example.com': 'cached-icon',
            }),
          },
        );
        const relayUrl = 'https://tetra.example.com';

        await container.read(communityIconProvider(relayUrl).future);

        expect(
          container.read(resolvedCommunityIconProvider(relayUrl)),
          'cached-icon',
        );
      },
    );
  });
}
