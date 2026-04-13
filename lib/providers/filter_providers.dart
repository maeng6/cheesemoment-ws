import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/data/models/edit_history_entry.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';
import 'package:cheesemoment_wedding/data/repositories/edit_history_repository.dart';
import 'package:cheesemoment_wedding/data/repositories/filter_repository.dart';
import 'package:cheesemoment_wedding/engine/processing/lut_cache.dart';

/// Provides the FilterRepository instance.
final filterRepositoryProvider = Provider<FilterRepository>((ref) {
  return const FilterRepository();
});

/// Loads all LUT filters from assets/luts/ asynchronously.
final filtersProvider =
    AsyncNotifierProvider<FiltersNotifier, List<FilterModel>>(
  FiltersNotifier.new,
);

class FiltersNotifier extends AsyncNotifier<List<FilterModel>> {
  @override
  Future<List<FilterModel>> build() {
    return ref.watch(filterRepositoryProvider).loadFilters();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(await ref.read(filterRepositoryProvider).loadFilters());
  }

  /// Add a new filter directly to the current list (no re-scan needed).
  void addFilter(FilterModel filter) {
    final current = state.valueOrNull ?? [];
    if (current.any((f) => f.id == filter.id)) return;
    final updated = [...current, filter]..sort((a, b) => a.id.compareTo(b.id));
    state = AsyncData(updated);
  }
}

/// Provides the selected filter (null = Original / no filter).
final selectedFilterProvider = StateProvider<FilterModel?>((ref) => null);

/// Provides the filter intensity (0.0 - 1.0).
final filterIntensityProvider = StateProvider<double>((ref) => 1.0);

/// Provides a shared LUT cache instance.
final lutCacheProvider = Provider<LutCache>((ref) {
  return LutCache();
});

/// Provides a shared edit history repository instance.
final editHistoryRepositoryProvider = Provider<EditHistoryRepository>((ref) {
  return EditHistoryRepository();
});

/// Loads edit history entries from disk.
final editHistoryProvider =
    AsyncNotifierProvider<EditHistoryNotifier, List<EditHistoryEntry>>(
  EditHistoryNotifier.new,
);

class EditHistoryNotifier extends AsyncNotifier<List<EditHistoryEntry>> {
  @override
  Future<List<EditHistoryEntry>> build() {
    return ref.watch(editHistoryRepositoryProvider).loadAll();
  }

  Future<void> refresh() async {
    ref.read(editHistoryRepositoryProvider).invalidateCache();
    state = AsyncData(await ref.read(editHistoryRepositoryProvider).loadAll());
  }

  Future<void> delete(String id) async {
    await ref.read(editHistoryRepositoryProvider).delete(id);
    state = AsyncData(await ref.read(editHistoryRepositoryProvider).loadAll());
  }

  Future<void> deleteMultiple(Set<String> ids) async {
    final repo = ref.read(editHistoryRepositoryProvider);
    for (final id in ids) {
      await repo.delete(id);
    }
    state = AsyncData(await repo.loadAll());
  }
}
