import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unity_kit/src/streaming/cache_manager_memory.dart';

void main() {
  group('CacheManager (in-memory, web)', () {
    late CacheManager cacheManager;

    setUp(() {
      cacheManager = CacheManager();
    });

    group('initialize()', () {
      test('marks the cache initialized', () async {
        await cacheManager.initialize();

        expect(cacheManager.isInitialized, isTrue);
      });

      test('is idempotent', () async {
        await cacheManager.initialize();
        await cacheManager.initialize();

        expect(cacheManager.isInitialized, isTrue);
      });

      test('ignores cacheDirectory kept for API parity', () async {
        final manager = CacheManager(cacheDirectory: Object());

        await manager.initialize();

        expect(manager.cachePath, 'unity_kit_cache');
      });
    });

    group('before initialize()', () {
      test('throws StateError from every accessor', () {
        expect(() => cacheManager.cachePath, throwsStateError);
        expect(() => cacheManager.isCached('a'), throwsStateError);
        expect(() => cacheManager.getCachedBundlePath('a'), throwsStateError);
        expect(() => cacheManager.getCacheSize(), throwsStateError);
        expect(() => cacheManager.getCachedBundleNames(), throwsStateError);
        expect(cacheManager.cacheBundle('a', [1]), throwsStateError);
        expect(cacheManager.clearCache(), throwsStateError);
      });
    });

    group('cachePath', () {
      test('defaults to the virtual unity_kit_cache path', () async {
        await cacheManager.initialize();

        expect(cacheManager.cachePath, 'unity_kit_cache');
      });

      test('uses cacheDirectoryName when given', () async {
        final manager = CacheManager(cacheDirectoryName: 'bundles');
        await manager.initialize();

        expect(manager.cachePath, 'bundles');
      });
    });

    group('cacheBundle()', () {
      test('stores the bundle with a computed hash and size', () async {
        await cacheManager.initialize();
        final data = utf8.encode('bundle content');

        await cacheManager.cacheBundle('scene', data);

        expect(cacheManager.isCached('scene'), isTrue);
        expect(cacheManager.getCacheSize(), data.length);
        expect(
          await cacheManager.isCachedWithHash(
            'scene',
            sha256.convert(data).toString(),
          ),
          isTrue,
        );
        expect(
            cacheManager.getCachedBundlePath('scene'), 'unity_kit_cache/scene');
      });

      test('stores a provided hash as-is', () async {
        await cacheManager.initialize();

        await cacheManager.cacheBundle('scene', [1, 2], sha256Hash: 'given');

        expect(await cacheManager.isCachedWithHash('scene', 'given'), isTrue);
      });

      test('copies the input so later mutation does not corrupt it', () async {
        await cacheManager.initialize();
        final data = [1, 2, 3];

        await cacheManager.cacheBundle('scene', data);
        data[0] = 9;

        expect(await cacheManager.verifyCache(), isEmpty);
      });

      test('overwrites an existing entry', () async {
        await cacheManager.initialize();
        await cacheManager.cacheBundle('scene', [1, 2, 3]);

        await cacheManager.cacheBundle('scene', [1]);

        expect(cacheManager.getCacheSize(), 1);
        expect(cacheManager.getCachedBundleNames(), ['scene']);
      });
    });

    group('cacheBundleFromStream()', () {
      test('stores the concatenated chunks and verifies the hash', () async {
        await cacheManager.initialize();
        final chunks = [
          utf8.encode('hello '),
          utf8.encode('world'),
        ];
        final hash = sha256.convert(utf8.encode('hello world')).toString();

        await cacheManager.cacheBundleFromStream(
          'stream',
          Stream.fromIterable(chunks),
          sha256Hash: hash,
        );

        expect(cacheManager.getCacheSize(), 11);
        expect(await cacheManager.isCachedWithHash('stream', hash), isTrue);
      });

      test('throws StateError and stores nothing on hash mismatch', () async {
        await cacheManager.initialize();

        await expectLater(
          cacheManager.cacheBundleFromStream(
            'stream',
            Stream.value([1, 2, 3]),
            sha256Hash: 'wrong',
          ),
          throwsStateError,
        );

        expect(cacheManager.isCached('stream'), isFalse);
      });

      test('rethrows stream errors and stores nothing', () async {
        await cacheManager.initialize();
        final controller = StreamController<List<int>>();

        final future = cacheManager.cacheBundleFromStream(
          'stream',
          controller.stream,
        );
        controller
          ..add([1, 2])
          ..addError(const FormatException('broken'));
        unawaited(controller.close());

        await expectLater(future, throwsFormatException);
        expect(cacheManager.isCached('stream'), isFalse);
      });
    });

    group('removeBundle() and clearCache()', () {
      test('removeBundle drops one bundle', () async {
        await cacheManager.initialize();
        await cacheManager.cacheBundle('a', [1]);
        await cacheManager.cacheBundle('b', [2, 3]);

        await cacheManager.removeBundle('a');

        expect(cacheManager.getCachedBundleNames(), ['b']);
        expect(cacheManager.getCachedBundlePath('a'), isNull);
      });

      test('removeBundle on a missing bundle is a no-op', () async {
        await cacheManager.initialize();

        await cacheManager.removeBundle('missing');

        expect(cacheManager.getCachedBundleNames(), isEmpty);
      });

      test('clearCache drops everything', () async {
        await cacheManager.initialize();
        await cacheManager.cacheBundle('a', [1]);
        await cacheManager.cacheBundle('b', [2]);

        await cacheManager.clearCache();

        expect(cacheManager.getCachedBundleNames(), isEmpty);
        expect(cacheManager.getCacheSize(), 0);
      });
    });

    group('verifyCache()', () {
      test('returns nothing when every hash matches', () async {
        await cacheManager.initialize();
        await cacheManager.cacheBundle('a', [1, 2, 3]);

        expect(await cacheManager.verifyCache(), isEmpty);
      });

      test('reports bundles stored with a hash that does not match', () async {
        await cacheManager.initialize();
        await cacheManager.cacheBundle('ok', [1]);
        await cacheManager.cacheBundle('bad', [2], sha256Hash: 'nope');

        expect(await cacheManager.verifyCache(), ['bad']);
      });
    });

    test('a new instance starts empty (memory is not persisted)', () async {
      await cacheManager.initialize();
      await cacheManager.cacheBundle('a', [1]);

      final second = CacheManager();
      await second.initialize();

      expect(second.isCached('a'), isFalse);
    });
  });
}
