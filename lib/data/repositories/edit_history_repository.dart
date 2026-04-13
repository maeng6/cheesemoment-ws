import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:cheesemoment_wedding/data/models/edit_history_entry.dart';

/// Persists edit history entries to disk using path_provider.
///
/// Storage layout:
///   `appDocDir/edit_history/`
///     `index.json`          — ordered list of entry metadata
///     `id/original.jpg`   — original image bytes
///     `id/thumb.jpg`      — thumbnail for home screen grid
class EditHistoryRepository {
  static const _dirName = 'edit_history';
  static const _indexFile = 'index.json';
  static const _thumbSize = 600;

  List<EditHistoryEntry>? _cache;

  Future<Directory> _historyDir() async {
    // Use Application Support instead of Documents to avoid iCloud offloading.
    // Documents is backed up to iCloud and files can be evicted when storage is low,
    // causing FileSystemException when trying to read them.
    final appDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(appDir.path, _dirName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _entryDir(String id) async {
    final root = await _historyDir();
    final dir = Directory(p.join(root.path, id));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Load all entries from disk, newest first.
  Future<List<EditHistoryEntry>> loadAll() async {
    if (_cache != null) return _cache!;
    try {
      final root = await _historyDir();
      final indexFile = File(p.join(root.path, _indexFile));
      if (!await indexFile.exists()) {
        _cache = [];
        return _cache!;
      }
      final jsonStr = await indexFile.readAsString();
      final list = jsonDecode(jsonStr) as List<dynamic>;
      _cache = list
          .map((e) => EditHistoryEntry.fromMap(e as Map<String, dynamic>))
          .toList();
      return _cache!;
    } catch (e) {
      debugPrint('EditHistoryRepository.loadAll error: $e');
      _cache = [];
      return _cache!;
    }
  }

  /// Save a new entry (image + thumbnail + metadata).
  ///
  /// [imageBytes] — original (unedited) image, kept for re-editing.
  /// [processedImageBytes] — fully rendered image (filter + adjustments + grain).
  ///   When provided, the thumbnail is generated from this so the home screen
  ///   grid shows exactly what the user exported.
  Future<EditHistoryEntry> save({
    required Uint8List imageBytes,
    required EditHistoryEntry entry,
    Uint8List? processedImageBytes,
  }) async {
    final dir = await _entryDir(entry.id);

    // Save original image (needed for re-editing)
    final originalFile = File(p.join(dir.path, 'original.jpg'));
    await originalFile.writeAsBytes(imageBytes);

    // Generate thumbnail from PROCESSED image (shows the edited result)
    // Falls back to original if processed bytes are not provided
    final thumbSource = processedImageBytes ?? imageBytes;
    final thumbBytes = await compute(_generateThumbnail, thumbSource);
    final thumbFile = File(p.join(dir.path, 'thumb.jpg'));
    await thumbFile.writeAsBytes(thumbBytes);

    // Create entry with actual file paths
    final savedEntry = EditHistoryEntry(
      id: entry.id,
      createdAt: entry.createdAt,
      originalImagePath: originalFile.path,
      thumbnailPath: thumbFile.path,
      filterLutAssetPath: entry.filterLutAssetPath,
      filterIntensity: entry.filterIntensity,
      grainAmount: entry.grainAmount,
      grainSize: entry.grainSize,
      grainRoughness: entry.grainRoughness,
      adjustments: entry.adjustments,
    );

    // Update index
    final entries = await loadAll();
    entries.insert(0, savedEntry);

    // Keep max 50 entries
    while (entries.length > 50) {
      final removed = entries.removeLast();
      await _deleteEntryFiles(removed.id);
    }

    _cache = entries;
    await _saveIndex(entries);
    return savedEntry;
  }

  /// Delete a single entry by ID.
  Future<void> delete(String id) async {
    final entries = await loadAll();
    entries.removeWhere((e) => e.id == id);
    _cache = entries;
    await _saveIndex(entries);
    await _deleteEntryFiles(id);
  }

  Future<void> _saveIndex(List<EditHistoryEntry> entries) async {
    final root = await _historyDir();
    final indexFile = File(p.join(root.path, _indexFile));
    final jsonStr = jsonEncode(entries.map((e) => e.toMap()).toList());
    await indexFile.writeAsString(jsonStr);
  }

  Future<void> _deleteEntryFiles(String id) async {
    try {
      final root = await _historyDir();
      final dir = Directory(p.join(root.path, id));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  void invalidateCache() => _cache = null;

  static Uint8List _generateThumbnail(Uint8List imageBytes) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) return imageBytes;
    final thumb = img.copyResize(decoded, width: _thumbSize);
    return Uint8List.fromList(img.encodeJpg(thumb, quality: 90));
  }
}
