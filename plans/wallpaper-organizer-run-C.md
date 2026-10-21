# Run C — Scan, Summary, Clean views (2026-10-19)

Files: `components/WallpaperOrganizer{Scan,Summary,Clean}View.qml`, `components/WallpaperOrganizerLoupe.qml`.
Geometry is the mockup's, shifted by the table origin (page x-64, y-72). Hints row (bottom-left of the table)
is drawn by Summary and Clean themselves, since the contract gave it to nobody.

## Built
- **Scan**: 19x9 grid of 0.5-scale slides develop below the sweeping bar (`WallpaperOrganizerService.scanDone/Total`,
  smoothed). Before the first report there are no paths, so undeveloped mounts are drawn locally (no empty `Image`).
  Once `organizer.report` exists, cells show real thumbs (stride 7 through `report.images`, `requestThumbs` once).
  Leaves via `organizer.go("summary")` 400 ms after `scanFinished` (also on `scanning` true->false, and a 2.5 s
  fallback for a scan that finished before the view existed). `headerText` = `Scanning 412 / 1,011`.
- **Summary**: five piles (Identical / Look-alikes / Too small / Broken / To sort) of real members, tape `size: "big"`,
  staggered settle-in. Click a pile (only if count > 0) or Enter. `headerText` = `1,012 slides · 5 piles`.
- **Clean**: queue = identical groups, look-alike pairs, low-res, broken (static from the report; look-alike pairs are
  not filtered, so the counts match the Summary piles). Keys: identical ←/→ (calls `setRejected` for the whole group),
  Enter flies the X'd copies to `boxCentre("__reject")` then advances; look-alike A/B/Enter/V/Space; single K/Enter;
  S skips anything. End of queue -> `go("sort")`. Marks are derived from `organizer.rejected`, so re-entering an item
  shows what was decided. `headerText` = `Group i of N` / `Pair i of N` / `Too small i of N` / `Broken i of N`.
- **Loupe**: ring (conic gradient), circular lens (MultiEffect mask), 140 % zoom crop, split mode with draggable
  divider and handle, single mode when `sourceB` is empty. `sourceA/B` accept an absolute path or a URL; images load
  `asynchronous` at `imageSourceSize`. Extra property `split` is writable from outside.

## Needs from other runs
- **`property string cleanStart: ""` on the organizer root (Run B).** Summary sets it to the clicked pile's kind
  (`identical|near|lowres|broken`) before `go("clean")`; Clean reads it once and resets it to `""`. Both sides guard
  with `organizer.cleanStart !== undefined`, so without it a pile click just starts Clean from the beginning
  (the To sort pile still goes straight to Sort).
- The views can be given `organizer` after construction (`Loader.onLoaded`); Clean initialises from either hook.
- `headerText` is written with `Binding`s as plain text (no bold markup).

## Deviations
- Tape `on`/`size` and Slide fonts use Run B's real API. Pile tape rotation is set explicitly (overrides `seed` wobble).
- No `pragma ComponentBehavior: Bound` (the Qt5 `qmllint` in PATH rejects it with exit 255); delegates use the
  unbound outer-id access the rest of the codebase uses.
- Near-pair rejected side does not fly to the bin (the mockup doesn't either).

## Verification
- `/usr/bin/qmllint` exit 0 on all four; Qt6 `qmllint` shows only singleton "not found" noise.
- Views are Loader-lazy, so the shell reload log does not exercise them. A scratch config in the scratchpad
  (mock organizer fed from the real `report` JSON, 1 s steps) loaded Scan -> Summary -> Clean(near), pressed
  Enter on a pair, and produced no QML warnings; captures confirmed the Summary layout and the Loupe rendering.
- Session was found `secure` at the end of the run; no QML was saved after that point.
