# Wallpaper Organizer — Run A (services and wiring)

Contract: `plans/wallpaper-organizer-implementation.md`, section "Run A".

## Built

- `components/WallpaperOrganizerService.qml` (new singleton). Public surface as the contract:
  `scanning`, `scanDone`, `scanTotal`, `report`, `busy`, `lastJournal`, `lastError`, `tags`,
  `scanFinished()`, `applyFinished(ok, pathMap, trashed)`, `undoFinished(ok)`, `scan()`, `apply(ops)`,
  `undo()`, `tagsFor(md5)`, `setTags(md5, list)`, `allTags()`.
  - Backend calls use `/usr/bin/python3 -I scripts/wallpaper-organize.py` (`scan`, then `report`; `apply <plan>`; `undo <journal>`).
  - Plan file: `Quickshell.cacheDir/wallpaper-organizer-plan.json`, written with a FileView.
  - Tags: `~/.local/share/quickshell/wallpaper-tags.json` (directory made with `mkdir -p` at startup).
  - `remapPaths(map, trashed)` runs after successful apply, after partial apply, and after undo. It rewrites
    `lastWallpaperPath`, `dynamicAccentWallpaperPath`, favourites, recents, collections and board positions
    through `Preferences`, drops the matching `WallpaperService` caches, calls `refreshIndex()`, and reloads
    the browsed folder (falls back to the root when the folder is gone).
- `components/Preferences.qml`: key `wallpaperOrganizerInbox` (default `["", "hyprland_wallpapers", "New Folder"]`)
  with defaults, schema entry, property line and `normalizeOrganizerInbox` (strings only, slashes trimmed,
  `..` segments and duplicates dropped, `""` kept as the root).
- `components/Settings.qml`: signal `wallpaperOrganizerRequested()`.
- `components/SettingsWallpaperPage.qml`: "Organize Library  ↗" row under the existing "Open wallpaper deck"
  button, and "Undo Last Organize" shown only while `WallpaperOrganizerService.lastJournal !== ""` (disabled while busy).
- `shell.qml`:
  - `toggleWallpaperOrganizer()`; `closeOverlaysExcept` closes the organizer unless it is the kept overlay
    (this also covers "wallpaper" keeping it closed).
  - `GlobalShortcut { name: "wallpaper-organizer" }`.
  - `Settings.onWallpaperOrganizerRequested` wired to the toggle.
  - `WallpaperOrganizer { id: wallpaperOrganizer … }` instantiated right after the `WallpaperBoard` block, before `LockPreview`; `SessionOutro` stays last.
- `~/.config/hypr/configuration/window-rules.lua`: `no-anim-quickshell-wallpaper-organizer` layer rule for
  `^quickshell-wallpaper-organizer$`, next to the board rule. `hyprctl reload` and `hyprctl configerrors` are clean.
- `components/WallpaperOrganizer.qml`: **stub** (created because Run B's file did not exist at verify time).
  It is a `Scope` with the public API (`open`, `screen`, `currentPath`, colour/font props, `englishInputRequested`,
  `toggle()`, `closeImmediately()`) and no UI. Run B must overwrite it.

## Deviations and decisions

- **Apply waits for the plan file to be saved.** `FileView.setText` is asynchronous in this Quickshell (the
  type exposes `waitForJob`). `apply()` therefore runs the backend from `planFile.onSaved`, not directly after `setText`.
- **Trash of the current wallpaper** is dropped inside `apply()` (not sent), with the count in `lastError`.
  If nothing else is left, `applyFinished(false, {}, [])` is emitted without running the backend.
- **Partial apply (exit 4)** still sets `lastJournal` and remaps the executed ops, so Undo can revert them.
  `applyFinished` gets `ok = false`.
- **Undo exit 2** (journal missing or unreadable) clears `lastJournal`. Exit 3 and 4 keep it.
- **`scanFinished()` fires on failure too.** On failure `report` is set to `null` and `lastError` holds the reason.
- **`report` is stale after apply or undo.** The service does not refresh it; the UI should call `scan()` before the next organize.
- **Tag file safety:** if the file exists but does not parse, `tagsReadable` becomes false and `setTags` refuses to save, so a damaged file is not overwritten.
- `remapPaths` is also called on partial apply and on undo (reverse map), which the contract did not spell out.

## Open needs

- **`lastJournal` is not persisted.** A shell restart or live reload clears it, so "Undo Last Organize" disappears
  then. The contract did not ask for persistence. If it is wanted, the journal path needs a state file or a Preferences key.
- The Undo button is only as durable as `lastJournal` above.

## Verification

- `qmllint -I . -I /usr/lib/qt6/qml` exits 0 on `WallpaperOrganizerService.qml`, `Preferences.qml`, `Settings.qml`,
  `SettingsWallpaperPage.qml`, `shell.qml`. The only `shell.qml` warnings are the pre-existing singleton/binding noise.
- Reload log (`/run/user/1001/quickshell/by-id/m0348k5nt/log.log`): the first attempts failed with
  `WallpaperOrganizer is not a type` (before the stub existed), then `Scope is not a type` (missing `import Quickshell`
  in the stub). After the fixes, several reloads at 21:05–21:06 each logged `Configuration Loaded` with no ERROR/WARN lines.
- Node check of the extracted pure functions (`parseOutput`, `normalizeOrganizerInbox`, `lastLine`,
  `applyFailureText`): output as expected for map/trashed/journal/error lines, the inbox normalizer, and the error text helpers.
- `hyprctl reload` then `hyprctl configerrors`: clean.
- Lock status `unlocked` before and after each save batch.

Not exercised at runtime: scan, apply and undo (apply/undo deliberately not run against `/usr/share/wallpapers`),
the Settings row click, and the service's first instantiation (it is only referenced from the Settings page, which I did not open).
The integrated check of those is left to the user.
