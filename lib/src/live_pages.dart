import 'dart:collection';

import 'package:flutter/foundation.dart';

/// One page of a list, as the server returned it.
@immutable
class LivePage<T, C extends Object> {
  /// Creates a page of [items]. [next] is null on the last page.
  const LivePage(this.items, {this.next});

  /// The items, in the order they are shown.
  final List<T> items;

  /// What the server needs to return the page after this one, or null when there is none.
  final C? next;
}

/// A list that is loaded page by page and refreshed in place.
///
/// ```dart
/// final pages = LivePages(
///   fetch: (String? cursor) async {
///     final reply = await api.payments(after: cursor);
///     return LivePage(reply.payments, next: reply.nextCursor);
///   },
///   id: (payment) => payment.id,
/// );
/// ```
///
/// Show it with `SliverLivePages`, or listen to it and build [items] yourself. Call [dispose] when done.
class LivePages<T, C extends Object> extends ChangeNotifier {
  /// Creates an empty list. Nothing is loaded until [loadMore] is called, which `SliverLivePages` does.
  LivePages({required this.fetch, required this.id});

  /// Loads the page at a cursor, or the first page when it is null. May throw.
  final Future<LivePage<T, C>> Function(C? cursor) fetch;

  /// What tells one item from another, such as its id on the server.
  final Object Function(T item) id;

  var _items = <Object, T>{};
  List<T>? _view;
  C? _next;
  bool _hasMore = true;
  Object? _error;
  Object? _refreshError;

  /// Changes when the pages are replaced, so a late answer about the old ones is dropped.
  var _list = Object();
  Future<void>? _loading;
  Future<void>? _refreshing;

  /// Items removed while a request is out, whose answer may still hold them.
  final _removed = <Object>{};

  /// Every item loaded so far. It cannot be changed, and is a new list after each change.
  List<T> get items => _view ??= UnmodifiableListView(_items.values.toList(growable: false));

  /// Whether there is another page to load. True until the first page is in.
  bool get hasMore => _hasMore;

  /// Whether a next page, or the first one, is being loaded.
  bool get loading => _loading != null;

  /// Whether the items are being refreshed or replaced while the old ones still show.
  bool get refreshing => _refreshing != null;

  /// Why the last [loadMore] failed, or null. Call [loadMore] to try again.
  Object? get error => _error;

  /// Why the last [refresh] or [reload] failed while the old items still show, or null.
  Object? get refreshError => _refreshError;

  /// Loads the next page. Does nothing at the end of the list, and never loads the same page twice at once.
  ///
  /// The future completes when it is done, also when it failed. See [error].
  Future<void> loadMore() {
    if (_loading case final loading?) return loading;
    if (!_hasMore) return Future.value();
    final list = _list;
    _error = null;
    final done = _loading = _loadMore(list);
    notifyListeners();
    return done;
  }

  Future<void> _loadMore(Object list) async {
    LivePage<T, C>? page;
    Object? error;
    try {
      page = await fetch(_next);
    } catch (e) {
      error = e;
    }
    if (list != _list) return;
    _loading = null;
    _error = error;
    if (page != null) {
      _items.addAll(_byId(page.items));
      _end(page.next);
    }
    _changed();
  }

  /// Merges what is new and changed at the start of the list into the items, and keeps every page already loaded.
  ///
  /// It loads pages from the start until it meets an item that was already there, which is one page as a rule. An item
  /// that was deleted on the server stays until [reload], since a page cannot tell it from one that moved. Use [remove]
  /// when you know.
  ///
  /// The future completes when it is done, also when it failed. See [refreshError].
  Future<void> refresh() => _refreshing ?? (_items.isEmpty && _hasMore ? loadMore() : _start(_refresh));

  /// Loads the first page again and drops all others.
  ///
  /// The old items stay until it is in. Pass [clear] to drop them at once, when they are no longer right, such as after
  /// a search or filter changed.
  Future<void> reload({bool clear = false}) {
    if (!clear && (_items.isNotEmpty || !_hasMore)) return _start(_reload);
    _replace({}, null);
    _hasMore = true;
    _refreshing = null;
    _refreshError = null;
    return loadMore();
  }

  Future<void> _start(Future<void Function()> Function() load) {
    late final Future<void> done;
    Future<void> run() async {
      final list = _list;
      void Function()? apply;
      Object? error;
      try {
        apply = await load();
      } catch (e) {
        error = e;
      }
      // A newer reload took over, or the list was cleared.
      if (list != _list || !identical(_refreshing, done)) return;
      _refreshing = null;
      _refreshError = error;
      apply?.call();
      _changed();
    }

    _refreshing = done = Future.microtask(run);
    notifyListeners();
    return done;
  }

  Future<void Function()> _reload() async {
    final page = await fetch(null);
    return () => _replace(_byId(page.items), page.next);
  }

  Future<void Function()> _refresh() async {
    final fresh = <Object, T>{};
    C? cursor;
    while (true) {
      final page = await fetch(cursor);
      final items = _byId(page.items);
      fresh.addAll(items);
      cursor = page.next;
      if (cursor == null) return () => _replace(fresh, null);
      // The last one, because an old item near the start may have moved up past others that are new.
      if (items.isNotEmpty && _items.containsKey(items.keys.last)) {
        return () => _items = {
              ...fresh,
              for (final MapEntry(:key, :value) in _items.entries)
                if (!fresh.containsKey(key)) key: value,
            };
      }
      // Nothing it knows in as much as was loaded before, so start over from here.
      if (fresh.length >= _items.length) return () => _replace(fresh, cursor);
    }
  }

  /// Puts [item] in the place of the one with the same id, such as after it was edited here. Does nothing without one.
  void update(T item) {
    final key = id(item);
    if (!_items.containsKey(key)) return;
    _items[key] = item;
    _changed();
  }

  /// Removes the item with this [id], such as after it was deleted here. A request that is still out can't bring it back.
  void remove(Object id) {
    if (loading || refreshing) _removed.add(id);
    if (!_items.containsKey(id)) return;
    _items.remove(id);
    _changed();
  }

  Map<Object, T> _byId(List<T> items) => {for (final item in items) id(item): item};

  void _replace(Map<Object, T> items, C? next) {
    _list = Object();
    _loading = null;
    _error = null;
    _items = items;
    _view = null;
    _end(next);
  }

  void _end(C? next) {
    _next = next;
    _hasMore = next != null;
  }

  void _changed() {
    _items.removeWhere((key, _) => _removed.contains(key));
    _view = null;
    if (!loading && !refreshing) _removed.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _list = Object();
    super.dispose();
  }
}
