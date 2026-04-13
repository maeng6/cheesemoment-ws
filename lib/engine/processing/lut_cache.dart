import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:cheesemoment_wedding/engine/processing/lut_parser.dart';
import 'package:cheesemoment_wedding/engine/processing/lut_texture_generator.dart';

/// Cached LUT data for both GPU (ui.Image texture) and CPU (raw float data).
class LutCacheEntry {
  const LutCacheEntry({
    required this.texture,
    required this.data,
    required this.size,
  });

  /// GPU texture (512x512 tiled 2D) for shader sampler.
  final ui.Image texture;

  /// Raw LUT data as `List<List<double>>` for CPU isolate processing.
  final List<List<double>> data;

  /// LUT cube dimension (e.g. 64).
  final int size;
}

/// Caches loaded LUT textures and data by asset path.
class LutCache {
  final Map<String, LutCacheEntry> _cache = {};

  /// Load and cache a .cube LUT from the given asset path.
  ///
  /// Returns cached entry if already loaded.
  /// [aliasPath] registers the same entry under an additional key
  /// (e.g. register both 'assets/luts/x.cube' and '/abs/path/assets/luts/x.cube').
  Future<LutCacheEntry> load(String assetPath, {String? aliasPath}) async {
    final cached = _cache[assetPath];
    if (cached != null) return cached;

    // Support both asset paths and absolute filesystem paths
    final String content;
    if (assetPath.startsWith('/')) {
      content = await File(assetPath).readAsString();
    } else {
      content = await rootBundle.loadString(assetPath);
    }
    final parseResult = LutParser.parse(content);

    final texture = await LutTextureGenerator.generate(
      lutData: parseResult.data,
      lutSize: parseResult.size,
    );

    final entry = LutCacheEntry(
      texture: texture,
      data: parseResult.data,
      size: parseResult.size,
    );

    _cache[assetPath] = entry;
    if (aliasPath != null) {
      _cache[aliasPath] = entry;
    }
    return entry;
  }

  /// Check if a LUT is already cached.
  bool has(String assetPath) => _cache.containsKey(assetPath);

  /// Get a cached entry (null if not loaded).
  LutCacheEntry? get(String assetPath) => _cache[assetPath];

  /// Clear all cached entries.
  void clear() {
    for (final entry in _cache.values) {
      entry.texture.dispose();
    }
    _cache.clear();
  }

  /// Remove a specific entry.
  void evict(String assetPath) {
    _cache.remove(assetPath)?.texture.dispose();
  }
}
