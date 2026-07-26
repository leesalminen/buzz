import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:buzz/shared/auth/auth.dart';
import 'package:buzz/shared/theme/theme.dart';

const _validPngIcon =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Future<void> _pump(
  WidgetTester tester, {
  required http.Client client,
  String? name = 'Tetra',
  String? relayUrl = 'https://tetra.example.com',
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedPrefsProvider.overrideWithValue(prefs),
        communityIconHttpClientProvider.overrideWithValue(client),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: CommunityAvatar(name: name, relayUrl: relayUrl),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('CommunityAvatar', () {
    testWidgets('renders the icon as an image once the fetch resolves', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        return http.Response(jsonEncode({'icon': _validPngIcon}), 200);
      });

      await _pump(tester, client: client);

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('T'), findsNothing);
    });

    testWidgets('renders the letter avatar when no relay URL is known', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        fail('should not fetch when relayUrl is null');
      });

      await _pump(tester, client: client, relayUrl: null, name: 'Tetra');

      expect(find.text('T'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('renders the letter avatar when the icon fetch fails', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        return http.Response('server error', 500);
      });

      await _pump(tester, client: client);

      expect(find.text('T'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders the letter avatar when the relay is unreachable', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        throw Exception('Connection refused');
      });

      await _pump(tester, client: client);

      expect(find.text('T'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders the letter avatar for an undecodable icon payload', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        return http.Response(
          jsonEncode({'icon': 'data:image/png;base64,%%%not-base64%%%'}),
          200,
        );
      });

      await _pump(tester, client: client);

      expect(find.text('T'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('falls back to "?" when the community has no name yet', (
      tester,
    ) async {
      final client = http_testing.MockClient((request) async {
        return http.Response('server error', 500);
      });

      await _pump(tester, client: client, name: null);

      expect(find.text('?'), findsOneWidget);
    });
  });
}
