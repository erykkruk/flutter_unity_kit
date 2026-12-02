// Picks the bundle cache for the current platform. Native platforms keep the
// file cache backed by path_provider and dart:io; web and WASM builds get an
// in-memory cache with the same API, so the package barrel compiles there.
export 'cache_entry.dart';
export 'cache_manager_memory.dart' if (dart.library.io) 'cache_manager_io.dart';
