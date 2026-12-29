## 0.1.0

First release.

- `LivePages` loads a list page by page, by cursor. `refresh` merges what is new and changed at its start and keeps
  every page already loaded.
- Items that come twice show once, and late answers about an old list are dropped.
- `SliverLivePages` shows the list, loads the next page before the end is reached, and keeps the item someone is reading
  in place when items are added, moved or removed above it.
- The spinner and the button to try again follow the platform.
- Works on Android, iOS, web, macOS, Windows and Linux.
