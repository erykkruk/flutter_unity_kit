import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../utils/logger.dart';
import 'cache_entry.dart';

/// In-memory cache for downloaded content bundles, used on web and WASM.
///
/// Browsers give Flutter no file system that Unity WebGL can read, and
/// `path_provider` has no web implementation, so on web the cache keeps
/// bundle bytes in memory for the lifetime of this instance. The API matches
/// the native file cache: the same methods, the same manifest bookkeeping
/// and the same SHA256 verification, which keeps `StreamingController`
/// working unchanged.
///
/// [cachePath] is a virtual identifier (the cache directory name), not a
/// real directory. Unity's Addressables loader looks for a local file under
/// that path, finds none, and falls back to the remote URL, which the
/// browser HTTP cache then serves.
///
/// Native platforms (Android, iOS, desktop) use the file cache instead; the
/// choice is made at compile time by a conditional export.
///
/// Example:
/// ```dart
/// final cache = CacheManager();
/// await cache.initialize();
///
/// await cache.cacheBundle('scene_main', bundleBytes);
/// final cached = cache.isCached('scene_main'); // true until reload
/// ```
class CacheManager {
  /// Creates an in-memory [CacheManager].
  ///
  /// [cacheDirectoryName] becomes the virtual [cachePath]. Defaults to
  /// `unity_kit_cache`.
  ///
  /// [cacheDirectory] exists for API parity with the native file cache,
  /// where it takes a `Directory`. It is ignored on web.
  CacheManager({
    String? cacheDirectoryName,
    Object? cacheDirectory,
  }) : _cacheDirectoryName = cacheDirectoryName ?? _defaultCacheDirName;

  static const String _defaultCacheDirName = 'unity_kit_cache';

  final String _cacheDirectoryName;
  final Map<String, CacheEntry> _manifest = {};
  final Map<String, Uint8List> _bytes = {};
  bool _isInitialized = false;

  /// Whether the cache has been initialized.
  bool get isInitialized => _isInitialized;

  /// Initialize the cache.
  ///
  /// Safe to call multiple times; subsequent calls are no-ops.
  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;
    UnityKitLogger.instance.debug(
      'CacheManager initialized in memory ($_cacheDirectoryName)',
    );
  }

  /// The virtual cache path (the cache directory name).
  ///
  /// Throws [StateError] if not initialized.
  String get cachePath {
    _assertInitialized();
    return _cacheDirectoryName;
  }

  /// Whether a bundle with [bundleName] exists in the manifest.
  bool isCached(String bundleName) {
    _assertInitialized();
    return _manifest.containsKey(bundleName);
  }

  /// Whether a bundle is cached and its SHA256 hash matches [sha256Hash].
  Future<bool> isCachedWithHash(String bundleName, String sha256Hash) async {
    _assertInitialized();
    final entry = _manifest[bundleName];
    if (entry == null) return false;
    return entry.sha256 == sha256Hash;
  }

  /// The virtual path for a cached bundle, or `null` if not cached.
  String? getCachedBundlePath(String bundleName) {
    _assertInitialized();
    if (!_manifest.containsKey(bundleName)) return null;
    return '$_cacheDirectoryName/$bundleName';
  }

  /// Cache [data] in memory under [bundleName].
  ///
  /// If [sha256Hash] is provided it is stored as-is; otherwise the
  /// hash is computed from [data].
  Future<void> cacheBundle(
    String bundleName,
    List<int> data, {
    String? sha256Hash,
  }) async {
    _assertInitialized();
    final bytes = Uint8List.fromList(data);
    _store(
      bundleName,
      bytes,
      sha256Hash ?? sha256.convert(bytes).toString(),
    );

    UnityKitLogger.instance.debug(
      'Cached bundle "$bundleName" in memory (${bytes.length} bytes)',
    );
  }

  /// Cache bundle data arriving as a byte [stream].
  ///
  /// If [sha256Hash] is provided the computed hash is verified against
  /// it after the stream completes. On mismatch nothing is stored and a
  /// [StateError] is thrown. Errors from [stream] are rethrown and leave
  /// the cache unchanged.
  Future<void> cacheBundleFromStream(
    String bundleName,
    Stream<List<int>> stream, {
    int? expectedSize,
    String? sha256Hash,
  }) async {
    _assertInitialized();
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    final computedHash = sha256.convert(bytes).toString();

    if (sha256Hash != null && computedHash != sha256Hash) {
      throw StateError(
        'SHA256 mismatch: expected $sha256Hash, got $computedHash',
      );
    }

    _store(bundleName, bytes, sha256Hash ?? computedHash);

    UnityKitLogger.instance.debug(
      'Cached bundle "$bundleName" in memory from stream '
      '(${bytes.length} bytes)',
    );
  }

  /// Remove a single bundle from cache.
  Future<void> removeBundle(String bundleName) async {
    _assertInitialized();
    _bytes.remove(bundleName);
    _manifest.remove(bundleName);

    UnityKitLogger.instance.debug('Removed cached bundle "$bundleName"');
  }

  /// Delete all cached data and reset the manifest.
  Future<void> clearCache() async {
    _assertInitialized();
    _bytes.clear();
    _manifest.clear();

    UnityKitLogger.instance.debug('Cache cleared');
  }

  /// Total size of all cached bundles in bytes.
  int getCacheSize() {
    _assertInitialized();
    var total = 0;
    for (final entry in _manifest.values) {
      total += entry.sizeBytes;
    }
    return total;
  }

  /// List of all cached bundle names.
  List<String> getCachedBundleNames() {
    _assertInitialized();
    return _manifest.keys.toList();
  }

  /// Verify cache integrity by checking every cached bundle.
  ///
  /// Returns the names of bundles whose bytes are missing or whose
  /// SHA256 hash does not match the manifest entry.
  Future<List<String>> verifyCache() async {
    _assertInitialized();
    final invalid = <String>[];

    for (final entry in _manifest.entries) {
      final bytes = _bytes[entry.key];
      if (bytes == null ||
          sha256.convert(bytes).toString() != entry.value.sha256) {
        invalid.add(entry.key);
      }
    }

    if (invalid.isNotEmpty) {
      UnityKitLogger.instance.warning(
        'Cache verification found ${invalid.length} invalid bundle(s)',
      );
    }

    return invalid;
  }

  void _store(String bundleName, Uint8List bytes, String hash) {
    _bytes[bundleName] = bytes;
    _manifest[bundleName] = CacheEntry(
      sha256: hash,
      sizeBytes: bytes.length,
      cachedAt: DateTime.now(),
    );
  }

  void _assertInitialized() {
    if (!_isInitialized) {
      throw StateError(
        'CacheManager not initialized. Call initialize() first.',
      );
    }
  }
}
