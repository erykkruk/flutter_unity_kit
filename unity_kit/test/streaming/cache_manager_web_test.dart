// Runs only in a browser: `flutter test --platform chrome test/streaming/`.
// It proves the public barrel resolves the in-memory cache on web, so
// StreamingController no longer fails on the missing path_provider plugin.
@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:mocktail/mocktail.dart';
import 'package:unity_kit/unity_kit.dart';

class _MockUnityBridge extends Mock implements UnityBridge {}

const String _kManifestUrl = 'https://cdn.example.com/manifest.json';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(const UnityMessage(type: 'fallback'));
  });

  test('default CacheManager initializes without path_provider', () async {
    final cache = CacheManager();

    await cache.initialize();
    await cache.cacheBundle('scene', [1, 2, 3]);

    expect(cache.cachePath, 'unity_kit_cache');
    expect(cache.isCached('scene'), isTrue);
  });

  test('StreamingController reaches ready with the default cache', () async {
    final bridge = _MockUnityBridge();
    when(() => bridge.sendWhenReady(any())).thenAnswer((_) async {});
    final client = http_testing.MockClient((request) async {
      return http.Response(
        jsonEncode({
          'version': '1.0.0',
          'baseUrl': 'https://cdn.example.com/bundles',
          'bundles': <Map<String, dynamic>>[],
        }),
        200,
      );
    });
    final controller = StreamingController(
      bridge: bridge,
      manifestUrl: _kManifestUrl,
      httpClient: client,
    );

    await controller.initialize();

    expect(controller.state, StreamingState.ready);
    await controller.dispose();
  });
}
