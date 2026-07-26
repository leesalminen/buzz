import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:buzz/shared/community/community_icon_service.dart';

void main() {
  group('fetchCommunityIcon', () {
    test(
      'returns Fetched with the icon when the relay serves a valid NIP-11 document',
      () async {
        final client = http_testing.MockClient((request) async {
          expect(request.headers['Accept'], 'application/nostr+json');
          return http.Response(
            jsonEncode({'name': 'Tetra', 'icon': 'data:image/png;base64,AAAA'}),
            200,
          );
        });

        final result = await fetchCommunityIcon(
          client,
          'https://tetra.example.com',
        );

        expect(result, isA<CommunityIconFetched>());
        expect(
          (result as CommunityIconFetched).icon,
          'data:image/png;base64,AAAA',
        );
      },
    );

    test('returns Fetched(null) when the relay has no icon field', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response(jsonEncode({'name': 'Lee'}), 200);
      });

      final result = await fetchCommunityIcon(
        client,
        'https://lee.example.com',
      );

      expect(result, isA<CommunityIconFetched>());
      expect((result as CommunityIconFetched).icon, isNull);
    });

    test('returns Fetched(null) for an empty-string icon', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response(jsonEncode({'icon': ''}), 200);
      });

      final result = await fetchCommunityIcon(
        client,
        'https://empty.example.com',
      );

      expect(result, isA<CommunityIconFetched>());
      expect((result as CommunityIconFetched).icon, isNull);
    });

    test('returns Fetched(null) when icon is not a string', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response(jsonEncode({'icon': 42}), 200);
      });

      final result = await fetchCommunityIcon(
        client,
        'https://wrongtype.example.com',
      );

      expect(result, isA<CommunityIconFetched>());
      expect((result as CommunityIconFetched).icon, isNull);
    });

    test('returns Unavailable on a non-2xx response', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response('not found', 404);
      });

      final result = await fetchCommunityIcon(
        client,
        'https://down.example.com',
      );

      expect(result, isA<CommunityIconUnavailable>());
    });

    test('returns Unavailable on malformed JSON', () async {
      final client = http_testing.MockClient((request) async {
        return http.Response('{not json', 200);
      });

      final result = await fetchCommunityIcon(
        client,
        'https://malformed.example.com',
      );

      expect(result, isA<CommunityIconUnavailable>());
    });

    test(
      'returns Unavailable when the document is a JSON array, not an object',
      () async {
        final client = http_testing.MockClient((request) async {
          return http.Response('[1, 2, 3]', 200);
        });

        final result = await fetchCommunityIcon(
          client,
          'https://array.example.com',
        );

        expect(result, isA<CommunityIconUnavailable>());
      },
    );

    test('returns Unavailable when the relay is unreachable', () async {
      final client = http_testing.MockClient((request) async {
        throw Exception('Connection refused');
      });

      final result = await fetchCommunityIcon(
        client,
        'https://unreachable.example.com',
      );

      expect(result, isA<CommunityIconUnavailable>());
    });
  });
}
