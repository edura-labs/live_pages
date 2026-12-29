import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:live_pages/live_pages.dart';

typedef Item = ({int id, String text});

/// A server that answers when told to.
class Server {
  List<Item> items = [for (var i = 100; i < 130; i++) (id: i, text: 'old')];
  final asked = <int?>[];
  final answers = <void Function([Object? error])>[];

  Future<LivePage<Item, int>> fetch(int? cursor) {
    asked.add(cursor);
    final answer = Completer<LivePage<Item, int>>();
    final from = cursor == null ? 0 : items.indexWhere((item) => item.id == cursor) + 1;
    final page = items.skip(from).take(10).toList();
    final last = from + page.length >= items.length;
    answers.add(([error]) {
      error == null ? answer.complete(LivePage(page, next: last ? null : page.last.id)) : answer.completeError(error);
    });
    return answer.future;
  }

  void insert(Iterable<int> ids) => items = [for (final id in ids) (id: id, text: 'new'), ...items];
}

void main() {
  late Server server;
  late LivePages<Item, int> pages;
  setUp(() {
    server = Server();
    pages = LivePages(fetch: server.fetch, id: (item) => item.id);
  });

  List<int> ids() => [for (final item in pages.items) item.id];
  List<int> range(int from, int to) => [for (var i = from; i < to; i++) i];
  Future<void> answer([Object? error]) async {
    await pumpEventQueue();
    server.answers.removeAt(0)(error);
    await pumpEventQueue();
  }

  Future<void> loadPages(int count) async {
    for (var i = 0; i < count; i++) {
      unawaited(pages.loadMore());
      await answer();
    }
  }

  test('loads page by page to the end, one at a time', () async {
    expect(pages.hasMore, isTrue);
    unawaited(pages.loadMore());
    unawaited(pages.loadMore());
    expect(pages.loading, isTrue);
    await answer();
    expect(pages.loading, isFalse);
    expect(ids(), range(100, 110));
    await loadPages(2);
    expect(ids(), range(100, 130));
    expect(pages.hasMore, isFalse);
    await pages.loadMore();
    expect(server.asked, [null, 109, 119]);
    expect(() => pages.items.clear(), throwsUnsupportedError);
  });

  test('an item that comes again is replaced, not repeated', () async {
    await loadPages(1);
    server.items = [...server.items.take(10), (id: 105, text: 'new'), ...server.items.skip(10)];
    await loadPages(1);
    expect(ids(), range(100, 119));
    expect(pages.items[5].text, 'new');
  });

  test('a failed page can be tried again', () async {
    unawaited(pages.loadMore());
    await answer('offline');
    expect((pages.error, pages.hasMore, pages.items.length), ('offline', true, 0));
    await loadPages(1);
    expect(pages.error, isNull);
    expect(ids(), range(100, 110));
  });

  test('refresh merges new, changed and moved items and keeps every page', () async {
    await loadPages(2);
    server.items = [
      (id: 1, text: 'new'),
      (id: 115, text: 'moved'),
      ...server.items.where((item) => item.id != 115),
    ];
    server.items[4] = (id: 102, text: 'changed');
    unawaited(pages.refresh());
    expect(pages.refreshing, isTrue);
    await answer();
    expect(pages.refreshing, isFalse);
    expect(ids(), [1, 115, ...range(100, 115), ...range(116, 120)]);
    expect(pages.items[1].text, 'moved');
    expect(pages.items[4].text, 'changed');
    await loadPages(1);
    expect(ids().last, 129);
    expect(server.asked.last, 119);
  });

  test('refresh loads on until it meets an item it knows, so there is no gap', () async {
    await loadPages(3);
    server.insert(range(1, 16));
    unawaited(pages.refresh());
    await answer();
    expect(pages.refreshing, isTrue);
    await answer();
    expect(ids(), [...range(1, 16), ...range(100, 130)]);
  });

  test('refresh starts over when there is more new than was loaded', () async {
    await loadPages(1);
    server.insert(range(1, 40));
    unawaited(pages.refresh());
    await answer();
    expect(ids(), range(1, 11));
    await loadPages(1);
    expect(ids(), range(1, 21));
  });

  test('refresh of a whole short list also drops what is gone, and fills an empty one', () async {
    server.items = [];
    await loadPages(1);
    expect((pages.items.length, pages.hasMore), (0, false));
    server.insert([1, 2, 3]);
    unawaited(pages.refresh());
    await answer();
    expect(ids(), [1, 2, 3]);
    server.items = server.items.sublist(1);
    unawaited(pages.refresh());
    await answer();
    expect(ids(), [2, 3]);
  });

  test('a failed refresh keeps the items and does not stop paging', () async {
    await loadPages(1);
    unawaited(pages.refresh());
    await answer('offline');
    expect((pages.refreshError, pages.error), ('offline', null));
    expect(ids(), range(100, 110));
    unawaited(pages.refresh());
    await answer();
    expect(pages.refreshError, isNull);
  });

  test('a page and a refresh can be out together', () async {
    await loadPages(1);
    server.insert([1]);
    unawaited(pages.loadMore());
    unawaited(pages.refresh());
    await pumpEventQueue();
    server.answers.removeAt(1)();
    await answer();
    expect(ids(), [1, ...range(100, 120)]);
  });

  test('reload keeps the old items until the new are in, and drops late pages', () async {
    await loadPages(2);
    unawaited(pages.loadMore());
    server.items = [for (final id in range(1, 6)) (id: id, text: 'new')];
    unawaited(pages.reload());
    await pumpEventQueue();
    expect(pages.items, hasLength(20));
    server.answers.removeAt(1)();
    await pumpEventQueue();
    expect(ids(), range(1, 6));
    expect(pages.loading, isFalse);
    await answer();
    expect(ids(), range(1, 6));
    expect(pages.hasMore, isFalse);
  });

  test('only the last of two reloads counts', () async {
    await loadPages(1);
    unawaited(pages.reload());
    await pumpEventQueue();
    server.items = [(id: 1, text: 'new')];
    unawaited(pages.reload());
    await pumpEventQueue();
    server.answers.removeAt(1)();
    await answer();
    expect(ids(), [1]);
  });

  test('reload with clear drops the old items at once, and every late answer', () async {
    await loadPages(1);
    unawaited(pages.loadMore());
    unawaited(pages.refresh());
    await pumpEventQueue();
    server.items = [(id: 1, text: 'new')];
    unawaited(pages.reload(clear: true));
    expect((pages.items.length, pages.loading, pages.refreshing), (0, true, false));
    await answer();
    await answer();
    expect(pages.items, isEmpty);
    await answer();
    expect(ids(), [1]);
  });

  test('update and remove change one item, and a late answer does not bring it back', () async {
    await loadPages(1);
    pages.update((id: 101, text: 'edited'));
    pages.update((id: 7, text: 'unknown'));
    expect(pages.items[1].text, 'edited');
    unawaited(pages.refresh());
    await pumpEventQueue();
    pages.remove(103);
    await answer();
    expect(ids(), [...range(100, 103), ...range(104, 110)]);
    // It can come back later, such as after an undo.
    unawaited(pages.refresh());
    await answer();
    expect(ids(), range(100, 110));
  });

  test('says nothing after dispose', () async {
    await loadPages(1);
    unawaited(pages.loadMore());
    unawaited(pages.refresh());
    await pumpEventQueue();
    pages.dispose();
    await answer();
    await answer();
  });

  test('a fetch that throws at once is a failure too', () async {
    final broken = LivePages<Item, int>(fetch: (_) => throw StateError('no'), id: (item) => item.id);
    await broken.loadMore();
    expect(broken.error, isStateError);
  });
}
