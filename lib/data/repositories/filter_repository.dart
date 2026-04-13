import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:cheesemoment_wedding/data/models/filter_model.dart';

/// Repository that loads .cube LUT filters from assets/luts/.
///
/// In debug mode, also scans the project's assets/luts/ directory on disk
/// for runtime-saved filters that haven't been compiled into the asset bundle yet.
class FilterRepository {
  const FilterRepository();

  static const _projectLutsDir =
      '/Users/maeng_6/project/cheesemoment-wedding/assets/luts';

  /// Discovers and loads all .cube files from assets bundle + project directory.
  Future<List<FilterModel>> loadFilters() async {
    final filters = <FilterModel>[];
    final seenIds = <String>{};

    // 1. Load from compiled assets (AssetManifest)
    final assetPaths = await _discoverCubeAssets();
    debugPrint('FilterRepository: discovered ${assetPaths.length} .cube assets');
    for (final path in assetPaths) {
      try {
        final content = await rootBundle.loadString(path);
        final filter = _parseFilter(content, path);
        if (filter != null) {
          filters.add(filter);
          seenIds.add(filter.id);
        }
      } catch (e) {
        debugPrint('FilterRepository: failed to load $path: $e');
      }
    }

    // 2. In debug mode, also scan project's assets/luts/ directory on disk
    //    to pick up filters saved at runtime (not yet in asset bundle).
    if (kDebugMode) {
      try {
        final lutsDir = Directory(_projectLutsDir);
        if (lutsDir.existsSync()) {
          final diskFiles = lutsDir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.cube'));
          for (final file in diskFiles) {
            try {
              final content = await file.readAsString();
              final filter = _parseFilter(content, file.path);
              if (filter != null && !seenIds.contains(filter.id)) {
                filters.add(filter);
                seenIds.add(filter.id);
              }
            } catch (e) {
              debugPrint('FilterRepository: failed to load ${file.path}: $e');
            }
          }
        }
      } catch (e) {
        debugPrint('FilterRepository: disk scan error: $e');
      }
    }

    filters.sort(_compareFilters);
    return filters;
  }

  /// Parse filter metadata from a .cube file header.
  FilterModel? _parseFilter(String content, String assetPath) {
    String? title;
    FilterCategory category = FilterCategory.standard;
    double grainAmount = 0.0;
    double grainSize = 25.0;
    double grainFrequency = 50.0;
    double filmBlur = 0.0;
    double softFocus = 0.0;
    double defaultIntensity = 0.8;

    final lines = content.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      // Stop at first data line (three floats)
      if (RegExp(r'^\d').hasMatch(trimmed) &&
          !trimmed.startsWith('LUT') &&
          !trimmed.startsWith('DOMAIN')) {
        break;
      }

      if (trimmed.startsWith('TITLE')) {
        final match = RegExp(r'TITLE\s+"([^"]*)"').firstMatch(trimmed);
        title = match?.group(1);
      }

      if (trimmed.startsWith('# CATEGORY')) {
        final cat = trimmed.split(' ').last;
        category = FilterCategory.values.firstWhere(
          (c) => c.name.toLowerCase() == cat.toLowerCase(),
          orElse: () => FilterCategory.standard,
        );
      }

      if (trimmed.startsWith('# FILMBLUR')) {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 3) {
          filmBlur = (double.tryParse(parts[2]) ?? 0.0) / 100.0;
        }
      }

      if (trimmed.startsWith('# SOFTFOCUS')) {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 3) {
          softFocus = (double.tryParse(parts[2]) ?? 0.0) / 100.0;
        }
      }

      if (trimmed.startsWith('# INTENSITY')) {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 3) {
          defaultIntensity = (double.tryParse(parts[2]) ?? 80.0) / 100.0;
        }
      }

      if (trimmed.startsWith('# GRAIN')) {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 4) {
          grainAmount = double.tryParse(parts[2]) ?? 0.0;
          grainSize = double.tryParse(parts[3]) ?? 25.0;
          if (parts.length >= 5) {
            grainFrequency = double.tryParse(parts[4]) ?? 50.0;
          }
        }
      }
    }

    final fileName = assetPath.split('/').last.replaceAll('.cube', '');
    final name = title ?? fileName;
    final id = _generateId(name);

    return FilterModel(
      id: id,
      name: name,
      lutAssetPath: assetPath,
      category: category,
      grainAmount: grainAmount,
      grainSize: grainSize,
      grainFrequency: grainFrequency,
      filmBlur: filmBlur,
      softFocus: softFocus,
      defaultIntensity: defaultIntensity,
    );
  }

  /// Custom sort order for wedding filters, then by number.
  static const _sortOrder = [
    '봄', '여름', '가을', '겨울',
    '밝은 홀', '어두운 홀',
  ];

  static int _compareFilters(FilterModel a, FilterModel b) {
    final aGroup = _sortOrder.indexWhere((g) => a.name.startsWith(g));
    final bGroup = _sortOrder.indexWhere((g) => b.name.startsWith(g));
    final aIdx = aGroup == -1 ? _sortOrder.length : aGroup;
    final bIdx = bGroup == -1 ? _sortOrder.length : bGroup;
    if (aIdx != bIdx) return aIdx.compareTo(bIdx);
    return a.name.compareTo(b.name);
  }

  static String _generateId(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'[^\uAC00-\uD7A3\u3131-\u3163a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  Future<List<String>> _discoverCubeAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final allAssets = manifest.listAssets();
      final paths = allAssets
          .where((key) =>
              key.startsWith('assets/luts/') && key.endsWith('.cube'))
          .toList()
        ..sort();
      return paths;
    } catch (e) {
      debugPrint('FilterRepository: failed to load AssetManifest: $e');
      return [];
    }
  }
}
