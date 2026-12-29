// Its replacement, cupertino_ui, needs a newer Flutter than this package does, and so does material_ui.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'live_pages.dart';

/// Shows [LivePages] in a [CustomScrollView], and loads more when the end is reached or a button is tapped.
///
/// When items are added, moved or removed above the one someone is reading, it stays where it is on the screen. At the
/// very top, new items show at once.
class SliverLivePages<T> extends StatefulWidget {
  /// Creates a sliver that shows [pages].
  const SliverLivePages({
    super.key,
    required this.pages,
    required this.itemBuilder,
    this.separatorBuilder,
    this.loadOnTap = false,
    this.ahead = 0,
    this.loadMoreLabel = 'Load more',
    this.retryLabel = 'Could not load. Try again',
    this.loadingBuilder,
    this.loadMoreBuilder,
    this.errorBuilder,
    this.empty,
    this.end,
  });

  /// The items to show. The sliver loads its first page, but does not dispose it.
  final LivePages<T, Object> pages;

  /// Builds one item. Its state is kept when it moves.
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Builds what goes between the item at an index and the next one, such as a `Divider`. Nothing when null.
  final IndexedWidgetBuilder? separatorBuilder;

  /// Whether more is loaded by a button below the items, instead of by reaching the end. The first page always loads by
  /// itself.
  final bool loadOnTap;

  /// How many items before the end to load more, so that people see less of the spinner. Not used with [loadOnTap].
  final int ahead;

  /// The words on the button of [loadOnTap].
  final String loadMoreLabel;

  /// The words on the button shown when loading failed.
  final String retryLabel;

  /// Shown while a page is loading: below the items, or alone for the first page. The platform's own spinner when null.
  final WidgetBuilder? loadingBuilder;

  /// Shown below the items with [loadOnTap]. Call `loadMore` to load the next page. The platform's own button when null.
  final Widget Function(BuildContext context, VoidCallback loadMore)? loadMoreBuilder;

  /// Shown below the items when loading failed. Call `retry` to try again. The platform's own button when null.
  final Widget Function(BuildContext context, Object error, VoidCallback retry)? errorBuilder;

  /// Shown when the list has loaded and holds nothing.
  final Widget? empty;

  /// Shown below the items once all of them are loaded, such as "That is all". Nothing when null.
  final Widget? end;

  @override
  State<SliverLivePages<T>> createState() => _SliverLivePagesState<T>();
}

class _SliverLivePagesState<T> extends State<SliverLivePages<T>> {
  bool _asked = false;

  /// Asks for the next page after this frame, because a list can't change while it is being built.
  void _loadMore() {
    if (_asked || widget.pages.loading || widget.pages.error != null) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      if (mounted && widget.pages.error == null) widget.pages.loadMore();
    });
  }

  Widget _end(BuildContext context) {
    final LivePages(:items, :hasMore, :loading, :error, :loadMore) = widget.pages;
    if (!hasMore) return widget.end!;
    if (error != null) {
      return widget.errorBuilder?.call(context, error, loadMore) ??
          _Button(label: widget.retryLabel, onPressed: loadMore);
    }
    if (widget.loadOnTap && !loading && items.isNotEmpty) {
      return widget.loadMoreBuilder?.call(context, loadMore) ??
          _Button(label: widget.loadMoreLabel, onPressed: loadMore);
    }
    _loadMore();
    return widget.loadingBuilder?.call(context) ??
        const Center(
          child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator.adaptive()),
        );
  }

  Widget _item(BuildContext context, List<T> items, int i) {
    final item = widget.itemBuilder(context, items[i]);
    final separator = widget.separatorBuilder;
    if (separator == null) return item;
    final direction = Scrollable.of(context).axisDirection;
    // The last item is in a Flex too, or it would lose its state when another one follows it.
    return Flex(
      direction: axisDirectionToAxis(direction),
      verticalDirection: direction == AxisDirection.up ? VerticalDirection.up : VerticalDirection.down,
      textDirection: direction == AxisDirection.left ? TextDirection.rtl : TextDirection.ltr,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [item, if (i < items.length - 1) separator(context, i)],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.pages,
        builder: (context, _) {
          final LivePages(:items, :hasMore, :id) = widget.pages;
          if (items.isEmpty && !hasMore) return SliverToBoxAdapter(child: widget.empty);
          final ids = [for (final item in items) id(item)];
          final places = {for (final (i, id) in ids.indexed) id: i};
          return _KeepPlace(
            ids: ids,
            places: places,
            child: SliverList.builder(
              itemCount: items.length + (hasMore || widget.end != null ? 1 : 0),
              // Not for the end of the list: following it would build it far off the screen, and load a page too many.
              findChildIndexCallback: (key) => key is _ItemKey ? places[key.value] : null,
              itemBuilder: (context, i) {
                if (i == items.length) return KeyedSubtree(key: const ValueKey(_KeepPlace), child: _end(context));
                if (hasMore && !widget.loadOnTap && i >= items.length - widget.ahead) _loadMore();
                return KeyedSubtree(key: _ItemKey(ids[i]), child: _item(context, items, i));
              },
            ),
          );
        },
      );
}

class _ItemKey extends ValueKey<Object> {
  const _ItemKey(super.value);
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          // The same way that CircularProgressIndicator.adaptive decides.
          child: switch (Theme.of(context).platform) {
            TargetPlatform.iOS ||
            TargetPlatform.macOS =>
              CupertinoButton(onPressed: onPressed, child: Text(label, textAlign: TextAlign.center)),
            _ => Material(
                type: MaterialType.transparency,
                child: TextButton(onPressed: onPressed, child: Text(label, textAlign: TextAlign.center)),
              ),
          },
        ),
      );
}

/// Keeps the item someone is reading where it is on the screen when the items above it change.
class _KeepPlace extends SingleChildRenderObjectWidget {
  const _KeepPlace({required this.ids, required this.places, required SliverList super.child});

  final List<Object> ids;
  final Map<Object, int> places;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeepPlace(ids);

  @override
  void updateRenderObject(BuildContext context, _RenderKeepPlace renderObject) => renderObject.move(ids, places);
}

class _RenderKeepPlace extends RenderProxySliver {
  _RenderKeepPlace(this._ids);

  List<Object> _ids;

  /// The new place of the item to keep still, and how far down the list it was.
  (int, double)? _anchor;

  /// Called before the list rebuilds, so its children are still the old items at their old offsets.
  void move(List<Object> ids, Map<Object, int> places) {
    final old = _ids;
    _ids = ids;
    final list = child as RenderSliverMultiBoxAdaptor?;
    // At the very top, new items should show.
    if (list == null || list.geometry == null || constraints.scrollOffset <= 0) return;
    final top = constraints.scrollOffset + constraints.overlap;
    final seen = <(int, double, int)>[];
    for (var box = list.firstChild; box != null; box = list.childAfter(box)) {
      final index = list.indexOf(box);
      final offset = list.childScrollOffset(box);
      if (index >= old.length || offset == null) continue;
      final extent = constraints.axis == Axis.vertical ? box.size.height : box.size.width;
      if (offset + extent <= top) continue;
      if (offset >= constraints.scrollOffset + constraints.remainingPaintExtent) break;
      if (places[old[index]] case final place?) seen.add((place, offset, place - index));
    }
    if (seen.isEmpty) return;
    // An item that jumped to the start is no place to stay with. Most of what is on the screen moved the usual way.
    final moves = [for (final (_, _, move) in seen) move]..sort();
    final usual = moves[moves.length ~/ 2];
    // shortcut: finding the item means laying out all that came before it, so give up on more than 200.
    if (usual.abs() > 200) return;
    final (place, offset, _) = seen.firstWhere((item) => item.$3 == usual);
    _anchor = (place, offset);
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final list = child! as RenderSliverMultiBoxAdaptor;
    if (_anchor case (final place, final was)?) {
      // Look further and further around the screen, until the list has laid the item out.
      for (var around = constraints.viewportMainAxisExtent;; around *= 2) {
        final before = around.clamp(0.0, constraints.scrollOffset);
        list.layout(
          constraints.copyWith(
            cacheOrigin: -before,
            remainingCacheExtent: constraints.remainingCacheExtent + before + around,
          ),
          parentUsesSize: true,
        );
        if (list.geometry!.scrollOffsetCorrection case final correction?) {
          _anchor = (place, was + correction);
          geometry = list.geometry;
          return;
        }
        RenderBox? box = list.firstChild;
        while (box != null && list.indexOf(box) != place) {
          box = list.childAfter(box);
        }
        final found = box == null ? null : list.childScrollOffset(box);
        if (found == null && around < 200 * constraints.viewportMainAxisExtent) continue;
        _anchor = null;
        if (found == null || (found - was).abs() < precisionErrorTolerance) break;
        geometry = SliverGeometry(scrollOffsetCorrection: found - was);
        return;
      }
    }
    super.performLayout();
  }
}
