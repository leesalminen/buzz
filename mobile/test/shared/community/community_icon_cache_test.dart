import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:buzz/shared/community/community_icon_cache.dart';

Future<CommunityIconCache> _cache(Map<String, Object> initial) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  return CommunityIconCache(prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CommunityIconCache', () {
    test('load returns null when nothing is cached', () async {
      final cache = await _cache({});

      expect(cache.load('https://tetra.example.com'), isNull);
    });

    test('save then load round-trips the icon', () async {
      final cache = await _cache({});

      await cache.save(
        'https://tetra.example.com',
        'data:image/png;base64,AAAA',
      );

      expect(
        cache.load('https://tetra.example.com'),
        'data:image/png;base64,AAAA',
      );
    });

    test('keeps separate entries per relay URL', () async {
      final cache = await _cache({});

      await cache.save('https://tetra.example.com', 'icon-a');
      await cache.save('https://wellfred.example.com', 'icon-b');

      expect(cache.load('https://tetra.example.com'), 'icon-a');
      expect(cache.load('https://wellfred.example.com'), 'icon-b');
    });

    test('saving null removes an existing entry', () async {
      final cache = await _cache({});
      await cache.save('https://tetra.example.com', 'icon-a');

      await cache.save('https://tetra.example.com', null);

      expect(cache.load('https://tetra.example.com'), isNull);
    });

    test('saving an empty string removes an existing entry', () async {
      final cache = await _cache({});
      await cache.save('https://tetra.example.com', 'icon-a');

      await cache.save('https://tetra.example.com', '');

      expect(cache.load('https://tetra.example.com'), isNull);
    });

    test('a corrupt cache blob is treated as empty, not a crash', () async {
      final cache = await _cache({'buzz_community_icons': 'not-json{{{'});

      expect(cache.load('https://tetra.example.com'), isNull);

      // A fresh write on top of a corrupt blob still succeeds.
      await cache.save('https://tetra.example.com', 'icon-a');
      expect(cache.load('https://tetra.example.com'), 'icon-a');
    });

    test(
      'a cache blob that is a JSON array, not an object, is empty',
      () async {
        final cache = await _cache({'buzz_community_icons': '[1,2,3]'});

        expect(cache.load('https://tetra.example.com'), isNull);
      },
    );
  });
}
