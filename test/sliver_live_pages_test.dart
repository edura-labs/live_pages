// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_pages/live_pages.dart';

void main() {
  late List<int> server;
  late LivePages<int, int> pages;
  late ScrollController scroll;
  late int asked;
  Object? failure;

  setUp(() {
    server = [for (var i = 100; i < 200; i++) i];
    asked = 0;
    failure = null;
    scroll = ScrollController();
    pages = LivePages(
      fetch: (cursor) async {
        asked++;
        if (failure case final failure?) throw failure;
        final from = cursor == null ? 0 : server.indexOf(cursor) + 1;
        final items = server.skip(from).take(20).toList();
        return LivePage(items, next: from + items.length < server.length ? items.last : null);
      },
      id: (item) => item,
    );
  });

  // Rows of three heights, so nothing can be worked out from an average.
  Widget row(int item) => SizedBox(height: 50 + item % 3 * 15, child: _Row(item));

  Widget app({bool reverse = false, List<Widget> above = const [], Widget? empty}) => MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            controller: scroll,
            reverse: reverse,
            slivers: [
              ...above,
              SliverLivePages<int>(pages: pages, empty: empty, itemBuilder: (_, item) => row(item)),
            ],
          ),
        ),
      );

  double topOf(WidgetTester tester, int item) => tester.getTopLeft(find.text('$item')).dy;

  /// The first item that is wholly on the screen.
  int reading(WidgetTester tester, [double below = 0]) => (find
          .byType(_Row)
          .evaluate()
          .map((e) => (e.widget as _Row).item)
          .where((item) => topOf(tester, item) >= below)
          .toList()
        ..sort((a, b) => topOf(tester, a).compareTo(topOf(tester, b))))
      .first;

  Future<void> staysPut(WidgetTester tester, Future<void> Function() change, [double below = 0]) async {
    final item = reading(tester, below), before = topOf(tester, item);
    await change();
    // The very next frame, so nobody sees it jump.
    await tester.pump();
    expect(topOf(tester, item), moreOrLessEquals(before, epsilon: 0.01));
    await tester.pump(const Duration(seconds: 1));
    expect(topOf(tester, item), moreOrLessEquals(before, epsilon: 0.01));
  }

  Future<void> open(WidgetTester tester, Widget app, double to) async {
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await pages.loadMore();
      await tester.pump();
    }
    scroll.jumpTo(to);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('loads the first page, and the next when the end is near', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(asked, 1);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(asked, 2);
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(find.text('199'), findsOneWidget);
    expect(asked, 5);
  });

  for (final reverse in [false, true]) {
    testWidgets('new items above do not move what is on the screen, reverse: $reverse', (tester) async {
      await open(tester, app(reverse: reverse), 1000);
      await staysPut(tester, () {
        server = [1, 2, 3, 4, 5, ...server];
        return pages.refresh();
      });
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
    });
  }

  testWidgets('nor when more than a screen of them arrive, or just below the top', (tester) async {
    await open(tester, app(), 30);
    await staysPut(tester, () {
      server = [for (var i = 1; i < 36; i++) i, ...server];
      return pages.refresh();
    });
  });

  testWidgets('nor when an item is removed above, or the one on the screen moves to the start', (tester) async {
    await open(tester, app(), 1500);
    await staysPut(tester, () async {
      pages.remove(100);
      pages.remove(101);
      pages.remove(103);
    });
    final moved = reading(tester);
    final next = moved + 1, before = topOf(tester, next);
    server = [moved, ...server.where((item) => item != moved)];
    await pages.refresh();
    await tester.pumpAndSettle();
    expect(find.text('$moved'), findsNothing);
    expect(topOf(tester, next), moreOrLessEquals(before, epsilon: 0.01));
  });

  testWidgets('nor under a pinned bar', (tester) async {
    await open(tester, app(above: [const SliverAppBar(pinned: true, title: Text('Feed'))]), 900);
    await staysPut(tester, () {
      server = [1, 2, 3, ...server];
      return pages.refresh();
    }, 56);
  });

  testWidgets('nor while the list is still moving', (tester) async {
    await open(tester, app(), 800);
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -200), 1500);
    await tester.pump(const Duration(milliseconds: 50));
    final item = reading(tester), before = topOf(tester, item);
    server = [1, 2, 3, ...server];
    await pages.refresh();
    await tester.pump();
    expect(topOf(tester, item), moreOrLessEquals(before, epsilon: 1));
    await tester.pump(const Duration(milliseconds: 50));
    expect(topOf(tester, item), lessThan(before));
    await tester.pumpAndSettle();
  });

  testWidgets('at the very top, new items show', (tester) async {
    await open(tester, app(), 0);
    server = [1, 2, ...server];
    await pages.refresh();
    await tester.pumpAndSettle();
    expect(topOf(tester, 1), 0);
  });

  testWidgets('an item keeps its state when it moves', (tester) async {
    await open(tester, app(), 0);
    final state = tester.state(find.ancestor(of: find.text('102'), matching: find.byType(_Row)));
    server = [1, ...server];
    await pages.refresh();
    await tester.pumpAndSettle();
    expect(tester.state(find.ancestor(of: find.text('102'), matching: find.byType(_Row))), same(state));
  });

  testWidgets('a failure stops loading until it is tried again', (tester) async {
    failure = 'offline';
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(asked, 1);
    failure = null;
    await tester.tap(find.text('Could not load. Try again'));
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('an empty list shows its own widget', (tester) async {
    server = [];
    await tester.pumpWidget(app(empty: const Text('Nothing yet')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing yet'), findsOneWidget);
    server = [1];
    await pages.refresh();
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('the spinner and the button follow the platform', (tester) async {
    await tester.pumpWidget(app());
    final apple = {TargetPlatform.iOS, TargetPlatform.macOS}.contains(defaultTargetPlatform);
    expect(find.byType(CupertinoActivityIndicator), apple ? findsOneWidget : findsNothing);
    await tester.pumpAndSettle();
    failure = 'offline';
    await pages.reload(clear: true);
    await tester.pump();
    expect(find.byType(CupertinoButton), apple ? findsOneWidget : findsNothing);
    expect(find.byType(TextButton), apple ? findsNothing : findsOneWidget);
  }, variant: TargetPlatformVariant.all());

  testWidgets('reaching the end shows the spinner there, then the next items', (tester) async {
    final page = Completer<LivePage<int, int>>();
    pages = LivePages(
      fetch: (cursor) async => cursor == null ? LivePage([for (var i = 0; i < 20; i++) i], next: 19) : page.future,
      id: (item) => item,
    );
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump();
    expect(pages.loading, isFalse);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w is CircularProgressIndicator), findsOneWidget);
    page.complete(const LivePage([20, 21]));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is CircularProgressIndicator), findsNothing);
    expect(find.text('20'), findsOneWidget);
  });

  testWidgets('with loadOnTap, the platform button loads more', (tester) async {
    Widget tapping({Widget? end}) => MaterialApp(
          home: CustomScrollView(
            controller: scroll,
            slivers: [
              SliverLivePages<int>(
                pages: pages,
                loadOnTap: true,
                loadMoreLabel: 'Older',
                end: end,
                itemBuilder: (_, item) => row(item),
              ),
            ],
          ),
        );
    server = server.take(30).toList();
    await tester.pumpWidget(tapping(end: const Text('That is all')));
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(asked, 1);
    final apple = {TargetPlatform.iOS, TargetPlatform.macOS}.contains(defaultTargetPlatform);
    expect(find.byType(CupertinoButton), apple ? findsOneWidget : findsNothing);
    await tester.tap(find.text('Older'));
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(find.text('Older'), findsNothing);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('That is all'), findsOneWidget);
  }, variant: TargetPlatformVariant.all());

  testWidgets('separators go between items, and the last item keeps its state when more follow', (tester) async {
    server = [1, 2];
    await tester.pumpWidget(
      MaterialApp(
        home: CustomScrollView(
          slivers: [
            SliverLivePages<int>(
              pages: pages,
              separatorBuilder: (_, i) => Text('after $i'),
              itemBuilder: (_, item) => _Row(item),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('after 0'), findsOneWidget);
    expect(find.text('after 1'), findsNothing);
    State stateOf2() => tester.state(find.ancestor(of: find.text('2'), matching: find.byType(_Row)));
    final state = stateOf2();
    server = [1, 2, 3];
    await pages.reload();
    await tester.pumpAndSettle();
    expect(find.text('after 1'), findsOneWidget);
    expect(stateOf2(), same(state));
  });

  for (final direction in AxisDirection.values) {
    testWidgets('a separator comes after its item in a list that goes ${direction.name}', (tester) async {
      server = [1, 2];
      await tester.pumpWidget(
        MaterialApp(
          home: CustomScrollView(
            scrollDirection: axisDirectionToAxis(direction),
            reverse: axisDirectionIsReversed(direction),
            slivers: [
              SliverLivePages<int>(
                pages: pages,
                separatorBuilder: (_, i) => const Text('|'),
                itemBuilder: (_, item) => _Row(item),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final places = [
        for (final text in ['1', '|', '2']) tester.getCenter(find.text(text))
      ];
      final along = [
        for (final Offset(:dx, :dy) in places)
          switch (direction) {
            AxisDirection.up => -dy,
            AxisDirection.down => dy,
            AxisDirection.left => -dx,
            AxisDirection.right => dx,
          },
      ];
      expect(along, [...along]..sort());
    });
  }
}

class _Row extends StatefulWidget {
  const _Row(this.item);

  final int item;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  @override
  Widget build(BuildContext context) => Text('${widget.item}');
}
