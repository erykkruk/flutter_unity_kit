/// Entry in the cache manifest tracking a single cached bundle.
class CacheEntry {
  /// Creates a new [CacheEntry].
  const CacheEntry({
    required this.sha256,
    required this.sizeBytes,
    required this.cachedAt,
  });

  /// Creates a [CacheEntry] from a JSON map.
  factory CacheEntry.fromJson(Map<String, dynamic> json) {
    return CacheEntry(
      sha256: json['sha256'] as String,
      sizeBytes: json['sizeBytes'] as int,
      cachedAt: DateTime.parse(json['cachedAt'] as String),
    );
  }

  /// The SHA256 hash of the cached file.
  final String sha256;

  /// The file size in bytes.
  final int sizeBytes;

  /// When the bundle was cached.
  final DateTime cachedAt;

  /// Serializes this entry to a JSON map.
  Map<String, dynamic> toJson() => {
        'sha256': sha256,
        'sizeBytes': sizeBytes,
        'cachedAt': cachedAt.toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CacheEntry &&
          runtimeType == other.runtimeType &&
          sha256 == other.sha256 &&
          sizeBytes == other.sizeBytes;

  @override
  int get hashCode => sha256.hashCode ^ sizeBytes.hashCode;

  @override
  String toString() =>
      'CacheEntry(sha256: $sha256, sizeBytes: $sizeBytes, cachedAt: $cachedAt)';
}
