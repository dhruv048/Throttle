import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/kept_rows.dart';

/// A list loaded a page at a time: what's loaded so far.
@immutable
class Pages<T> {
  const Pages(this.items, {required this.hasMore, this.loadingMore = false});

  final List<T> items;
  final bool hasMore;
  final bool loadingMore;
}

/// Loads a list a page at a time. Each list says what it depends on
/// ([watchSources]: it starts over when they change) and how to load a page
/// ([fetch]).
abstract class PagedNotifier<T> extends AsyncNotifier<Pages<T>> {
  int get pageSize;

  /// However far the rider scrolls, no more than this many; null for no
  /// limit.
  int? get maxItems => null;

  /// Identifies an item, so one that shifts between pages (rankings change
  /// as they load) isn't listed twice.
  Object keyOf(T item);

  void watchSources();

  Future<List<T>> fetch({required int offset, required int limit});

  /// Identifies the first page kept on the phone ([keptFirstPage]); null if
  /// none is.
  String? get keptKey => null;

  /// The first page as last loaded, shown at once on the first load each
  /// app run (and offline) while the server is asked.
  Future<List<T>?> keptFirstPage() async => null;

  @override
  Future<Pages<T>> build() async {
    watchSources();
    Pages<T> toPages(List<T> page) =>
        Pages(page, hasMore: page.length == pageSize);
    final key = keptKey;
    if (key == null) return toPages(await fetch(offset: 0, limit: pageSize));
    return keptFirst(
      key: key,
      kept: () async {
        final page = await keptFirstPage();
        return page == null ? null : toPages(page);
      },
      fresh: () async => toPages(await fetch(offset: 0, limit: pageSize)),
      stillShowing: (copy) => ref.mounted && identical(state.value, copy),
      onFresh: (value) => state = AsyncData(value),
    );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (state.isLoading ||
        current == null ||
        !current.hasMore ||
        current.loadingMore) {
      return;
    }
    final loading = Pages(current.items, hasMore: true, loadingMore: true);
    state = AsyncData(loading);
    try {
      final page = await fetch(offset: current.items.length, limit: pageSize);
      // Reloaded meanwhile: this page belongs to the old list.
      if (!ref.mounted || !identical(state.value, loading)) return;
      final seen = {for (final item in current.items) keyOf(item)};
      final items = [
        ...current.items,
        ...page.where((item) => seen.add(keyOf(item))),
      ];
      final max = maxItems;
      state = AsyncData(Pages(items,
          hasMore:
              page.length == pageSize && (max == null || items.length < max)));
    } catch (_) {
      // Keep what's shown; scrolling again (or "Load more") retries.
      if (ref.mounted && identical(state.value, loading)) {
        state = AsyncData(current);
      }
    }
  }
}
