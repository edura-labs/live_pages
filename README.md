# live_pages

Paged lists that refresh in place. New and changed items are merged in, so a refresh keeps every page already loaded and
the item someone is reading. No dependencies, and no state management to adopt.

[![CI](https://github.com/edura-labs/live_pages/actions/workflows/ci.yml/badge.svg)](https://github.com/edura-labs/live_pages/actions/workflows/ci.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](https://github.com/edura-labs/live_pages/blob/main/LICENSE)

```dart
final pages = LivePages(
  fetch: (String? cursor) async {
    final reply = await api.payments(after: cursor);
    return LivePage(reply.payments, next: reply.nextCursor); // null on the last page
  },
  id: (payment) => payment.id,
);

CustomScrollView(
  slivers: [
    SliverLivePages(pages: pages, itemBuilder: (context, payment) => PaymentRow(payment)),
  ],
)
```

The first page loads by itself, and the next one before the end is reached. Call `pages.dispose()` when done.

## Why another one?

Refreshing a paged list usually means starting over: the pages go, and the person is back at the top. `live_pages` is
for lists that change while someone reads them, such as payments, messages or orders.

- **`refresh` merges.** It loads the first page again, as a rule just that one, and works in what is new, changed or
  moved. If more than a page is new, it loads on until it meets an item it knows, so there is no gap.
- **The list does not jump.** Flutter pushes everything down when items are added above. Here the item on the screen
  stays where it is. At the very top, new items show at once.
- **Late answers are dropped.** Change the filter while a page is loading, and the old page never shows up in the new
  list.

## Use

**Refresh** on a pull, a timer, or when the app returns:

```dart
RefreshIndicator.adaptive(onRefresh: pages.refresh, child: ...)
```

**Start over**, such as after a search or filter changed. `fetch` reads the new filter itself:

```dart
pages.reload(clear: true);
```

Without `clear`, the old items stay until the new ones are in.

**Change one item** yourself:

```dart
pages.update(payment.copyWith(note: 'Rent'));
pages.remove(payment.id);
```

**Failures.** The list shows a button to try again. Pass `errorBuilder` for your own words or language, and
`loadingBuilder` and `empty` for the rest. When a refresh fails the items stay, and `pages.refreshError` says why.

**Your own layout.** `LivePages` is a `ChangeNotifier`. Listen to it, build `pages.items` as a grid or anything else, and
call `pages.loadMore()` near the end. Only `SliverLivePages` keeps the place of what is on the screen.

## Good to know

- **Deleted items** stay after a `refresh`, unless the whole list fits on one page. A page can't tell a deleted item from
  one that moved. Call `remove` when you know, or `reload`.
- **The newest must come first**, or whatever changes most. `refresh` only looks at the start of the list.
- **If many old items move to the start at once**, more than a page of them, `refresh` can miss some until `reload`.
- **Pages by cursor only.** With page numbers, a new item shifts every page after it.
- **More than 200 items added above at once** do move the list.
- Nothing is stored on the device.

Works on Android, iOS, web, macOS, Windows and Linux, with Flutter 3.27 and later.
