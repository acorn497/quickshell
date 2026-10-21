# Wallpaper Organizer — implementation spec (2026-10-19)

Approved mockup: `~/Documents/wallpaper-organizer-mockups/round1/` (`index.html?still=<name>`, `renders/*.png`,
`app.js`, `style.css`). It is the visual reference: copy its geometry, colours, sizes and motion. The screen is
1920×1080 at scale 1, so the mockup's page pixels are window pixels. Background: `plans/wallpaper-organizer.md`.
Backend (done, tested): `scripts/wallpaper-organize.py` — read its CLI in the file header / `parse_args`.

This file is the **contract** between parallel runs. Names below are fixed; do not rename them. Each file has
exactly one owner run. If you need something from a file you don't own, use what the contract promises; if the
contract lacks it, write the need into your result note instead of editing the other file.

## Decisions taken (not in the mockup)
- **Boxes** (= target folders under `/usr/share/wallpapers`): 8 fixed colour boxes, keys 1–8, in this order:
  `Night`, `Cool`, `Green`, `Mono`, `Warm`, `Pastel`, `Violet`, `Mixed`. Key 9 = the first user-made box
  (`N` creates one; at most one extra box in v1). Box folder = `<root>/<Box name>`.
- **What gets sorted** ("To sort"): non-protected, non-broken images whose folder (relative to root) is in
  `Preferences.wallpaperOrganizerInbox` (default `["", "hyprland_wallpapers", "New Folder"]`) and that are not
  rejected. Curated folders (Anime, Catppuccin, …) are never moved; Clean still covers the whole library.
- **Rename** applies only to slides that go into a box. Template `folder` → `<box lowercased>-<nnn>.<ext>`,
  `tonehue` → `<tone>-<hue or "mixed">-<nnn>.<ext>`, `keep` → original basename. `nnn` is 3-digit, per target
  folder, continuing after the highest existing `nnn` of files already in that folder with the same prefix;
  collisions with existing names or other planned names get `-2`, `-3`… Extension kept, lowercased.
- **Done state** stays inside the overlay (no desktop toast): lights off, a centred card on the dark desk —
  `Organized N wallpapers` + summary line + Undo button + Close. Esc closes.
- Nothing is written before Confirm. Closing earlier discards the plan (no prompt in v1).

## Files and ownership

### Run A — services and wiring (no visual work)
- **New `components/WallpaperOrganizerService.qml`** (`pragma Singleton`, like WallpaperService):
  ```
  property bool scanning; property int scanDone; property int scanTotal
  property var report: null          // parsed `report` JSON, or null
  property bool busy                  // apply/undo running
  property string lastJournal: ""     // journal path of the last successful apply ("" after its undo)
  property string lastError: ""
  property var tags: ({})             // md5 -> [tag strings], persisted
  signal scanFinished()
  signal applyFinished(bool ok, var pathMap, var trashed)   // pathMap: {old: new}; trashed: [paths]
  signal undoFinished(bool ok)
  function scan()                     // runs `scan` (streaming progress lines) then `report`
  function apply(ops)                 // ops = [{op, from, to?}] as the backend expects; writes a temp plan file
  function undo()                     // undo lastJournal
  function tagsFor(md5) / setTags(md5, list) / allTags()   // allTags: sorted unique list
  ```
  - Script path `Quickshell.shellDir + "/scripts/wallpaper-organize.py"`, run with `/usr/bin/python3 -I`.
    `Process.exec([...])` first element must be the executable path.
  - Scan: parse stdout line by line (`SplitParser`) for `progress <done> <total>`; then run `report` with a
    `StdioCollector { waitForEnd: true }` and `JSON.parse`. Exit code ≠ 0 → `lastError`.
  - Plan file: `Quickshell.cacheDir + "/wallpaper-organizer-plan.json"` written with a `FileView`
    (`setText`), then `apply <file>`. Parse `map <from>\t<to>`, `trashed <from>`, `journal <path>`, `error …`.
  - Tags: `FileView` on `~/.local/share/quickshell/wallpaper-tags.json` (create dir/file on first save; JSON
    object md5 → array). Reads are tolerant of a missing/corrupt file.
  - **After a successful apply (and after undo, with the reverse map) call `remapPaths(map, trashed)`**:
    rewrites through the map and drops trashed paths in `Preferences.lastWallpaperPath`,
    `dynamicAccentWallpaperPath`, `favoriteWallpapers`, `recentWallpapers`, `wallpaperCollections` (`paths`
    inside each), `wallpaperBoardPositions` (keys); `sidePanelWallpaperDir` falls back to the root if the
    dir no longer exists. Assign new objects/arrays (no in-place mutation). Then drop the remapped/trashed
    keys from `WallpaperService.thumbnailPaths`, `dimensions`, `imageInfoCache`, `paletteCache`, and call
    `WallpaperService.refreshIndex()` and `WallpaperService.loadDir(WallpaperService.dir)`.
  - The organizer UI refuses to reject the current wallpaper, but the service must also skip (not send) a
    trash op whose `from` equals `Preferences.lastWallpaperPath`, reporting it in `lastError`.
- `components/Preferences.qml`: key `wallpaperOrganizerInbox` (array of strings, default
  `["", "hyprland_wallpapers", "New Folder"]`) — defaults, schema with a normalizer, property line.
- `components/Settings.qml` + `components/SettingsWallpaperPage.qml`: signal `wallpaperOrganizerRequested()`;
  an "Organize Library" row/button on the Wallpaper page (follow the page's existing card/button idiom) and,
  when `WallpaperOrganizerService.lastJournal !== ""`, an "Undo Last Organize" button calling
  `WallpaperOrganizerService.undo()`.
- `shell.qml`:
  - `function toggleWallpaperOrganizer()` → `closeOverlaysExcept("wallpaper-organizer")` then
    `wallpaperOrganizer.toggle()`; in `closeOverlaysExcept`, `if (keep !== "wallpaper-organizer" &&
    wallpaperOrganizer.open) wallpaperOrganizer.closeImmediately();` (also close the organizer when keep is
    "wallpaper" and vice versa — they are separate overlays).
  - `GlobalShortcut { appid: "quickshell"; name: "wallpaper-organizer"; description: "Toggle wallpaper
    organizer"; onPressed: root.toggleWallpaperOrganizer() }`.
  - Settings: `onWallpaperOrganizerRequested: root.toggleWallpaperOrganizer()`.
  - Instantiate right after the `WallpaperBoard { … }` block (NOT after `SessionOutro`, which must stay last):
    ```
    WallpaperOrganizer {
        id: wallpaperOrganizer
        screen: center.screen
        currentPath: root.lastWallpaperPath
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        monoFamily: theme.monoFamily
        onEnglishInputRequested: root.ensureEnglishInput()
    }
    ```
- `~/.config/hypr/configuration/window-rules.lua`: a `no_anim` layer rule for namespace
  `^quickshell-wallpaper-organizer$` next to the board's rule (same comment idea: the overlay draws its own
  room fade). Then `hyprctl reload` + `hyprctl configerrors`.
- Run A must create a **stub** `components/WallpaperOrganizer.qml` only if Run B's file doesn't exist yet when
  A verifies — do NOT overwrite an existing one. (Run B owns that file.)

### Run B — overlay shell, plan model, desk, shared parts
- **`components/WallpaperOrganizer.qml`** — `PanelWindow`, fullscreen, `exclusionMode: ExclusionMode.Ignore`,
  `color: "transparent"`, `visible: open`, layer Overlay, namespace `quickshell-wallpaper-organizer`,
  keyboard Exclusive while open. Public API: `property bool open`, `property string currentPath`, the colour /
  font properties listed in Run A's instantiation, `signal englishInputRequested()`, `function toggle()`,
  `function show()`, `function close()` (animated: lights off 200 ms, room fade 180 ms, then unmap — drive the
  chain with explicit animations / a Timer bound to the same duration, never `Behavior` + `finished`),
  `function closeImmediately()`.
- State machine (string `orgState` + `go(next)`): `closed → opening → scan → summary → clean → sort → triage →
  name → confirm → applying → done → closing`. Esc steps back (`triage→sort`, `name→triage`, `sort→clean`,
  `clean→summary`, `confirm→name`); on scan/summary/done Esc closes. Clicking a step in the header rail jumps
  (only to steps whose data exists).
- Room + table + desk exactly as the mockup: desk `#0d0e10` with faint warm vignette; table rect x 64…1856,
  y 72…852, radius 18, lit radial gradient `#f6f4ee`→`#dedbd1`, 40 px hairline grid (`Shape` or a tiled
  `Canvas` painted once — not 900 Rectangles), inner rim shadow, 6 px `#1a1b1d` frame; unlit `#33332f`;
  flicker on open (two flickers then on, ~420 ms). Header rail y 20…60 (Scan · Clean · Sort · Triage · Name ·
  Apply), counters right, close button (icon `x`, use the shell's `SvgIcon` like other components).
- Slide boxes on the desk (y 876…1060, 168×128, 16 px apart, centred) and the reject bin at x ≈ 1720,
  using `WallpaperOrganizerBox.qml`. Key chip, tape label, count, peeking slide tops when count > 0, lid
  (`lidded` property) for the Apply animation. Boxes expose their centre point for fly-in animations via
  `function boxCentre(name)` on the root (returns a point in window coordinates; the bin is `"__reject"`).
- Step views are loaded with a `Loader` over the table rect (`sourceComponent` per state), each gets
  `property var organizer` (the root). Key routing: root `Keys.onPressed` first handles Esc/global keys, then
  calls `view.handleKey(event)` (each view implements `function handleKey(event) → bool`).
- **Plan model** (all on the root; maps are replaced, never mutated; bump `planRevision` on every change):
  ```
  property var report: WallpaperOrganizerService.report
  property int planRevision
  property var rejected: ({})        // path -> true
  property var boxOf: ({})           // path -> box name
  property var boxes: ["Night","Cool","Green","Mono","Warm","Pastel","Violet","Mixed"]   // + 1 user box
  property string nameTemplate: "folder"      // "folder" | "tonehue" | "keep"
  property var undoStack: []
  function imageFor(path)            // report image record
  function inboxPaths()              // "To sort" list in report order (see Decisions), excluding rejected
  function setRejected(path, on)     // refuses currentPath and protected; pushes undo
  function setBox(path, name)        // "" clears; pushes undo
  function acceptRow(boxName)        // boxOf for every inbox path whose proposedFolder == boxName and has no box
  function addBox(name)              // returns false if invalid/duplicate/limit
  function addTag(path, tag) / removeTag(path, tag)   // via WallpaperOrganizerService.setTags(md5, …)
  function undoLast()
  function boxCount(name) / rejectCount()
  function newNameFor(path)          // per nameTemplate and the Decisions rules
  function buildOps()                // trash ops for rejected, move ops for boxed (to root/Box/newName)
  function confirmApply()            // WallpaperOrganizerService.apply(buildOps()) → applying → done
  ```
  Clean-step defaults are seeded when the report arrives: for every exact group, `others` rejected; low-res
  and broken are NOT pre-rejected (they are shown X'd as a suggestion, the user confirms with Enter).
- Confirm strip (state `confirm`), lids + backlight fade during `applying` (wait for `applyFinished`, show
  `lastError` on failure and return to `name`), `done` card with Undo (→ `WallpaperOrganizerService.undo()`).
- **`components/WallpaperOrganizerSlide.qml`** — the 35 mm mount used by every view:
  ```
  property string path; property real slideScale: 1     // 1 = 156×116 outer, 128×72 window
  property string caption                // frame text; default "<name> · <w>×<h>"
  property string caption2: ""           // second line (Name view): old name struck 45 %
  property string mark: ""               // "" | "keep" | "reject" | "1".."9"
  property bool focused
  property bool broken
  property string tapeTag: ""            // small tape tag, e.g. "variant"
  property real seed                     // deterministic wobble/rotation
  ```
  Image: `WallpaperService.thumbFor(path)` with **`sourceSize: Qt.size(256, 144)` always** (thumbFor falls
  back to the full file; an unsized Image of a 4K PNG is a 33 MB decode). Request thumbs in batches via
  `WallpaperService.requestThumbs` from the views, not per slide. Grease marks drawn with `Shape`/`PathSvg`,
  `#d6332e`, 3.5 px, round caps, wobble from `seed`, stroke-in 220 ms. Focus ring 2 px `#2abdf2` 3 px out.
- **`components/WallpaperOrganizerBox.qml`** — box/bin visuals as above.
- Root also exposes `property string headerText` (views assign their counter text, e.g. `Pair 3 of 114`) and
  `function go(state)`.
- **`components/WallpaperOrganizerTape.qml`** — masking-tape label (`text`, `subtext`, `rotation` from
  seed, torn ends), used by every view.
- Tokens: put organizer sizes/durations into `Tokens.qml` under a `wallpaperOrganizer*` block (Run B owns
  these additions; views may hard-code view-local geometry from the mockup).

### Run C — Scan, Summary, Clean views
- **`components/WallpaperOrganizerScanView.qml`**: calls nothing itself — Run B's root calls
  `WallpaperOrganizerService.scan()` on entering `scan`. Shows the dense grid of small mounts (slideScale 0.5)
  filling row by row as `scanDone` grows (cap at what fits; use report/thumb data as it arrives — during a
  cold scan there are no paths yet, so show blank mounts developing, then thumbs once the report lands),
  the moving scan bar, header text via `organizer.headerText`. On `scanFinished` → `organizer.go("summary")`.
- **`components/WallpaperOrganizerSummaryView.qml`**: five piles with tape labels `Identical N`,
  `Look-alikes N`, `Too small N`, `Broken N`, `To sort N` (counts from report / `organizer.inboxPaths()`),
  pile members are real category members. Enter → clean; click a pile → that clean queue / sort.
- **`components/WallpaperOrganizerCleanView.qml`** + **`components/WallpaperOrganizerLoupe.qml`**:
  queue = identical groups, then look-alike pairs, then low-res, then broken. Identical: copies side by side,
  keeper circled / others X'd from `organizer.rejected`; ←/→ move keeper (calls `setRejected`), Enter
  confirm → X'd slides fly to `organizer.boxCentre("__reject")`, next item. Look-alike: split loupe 460 px
  (A left / B right halves of the two images, `sourceSize` 960×540, draggable divider, Space swaps), A/B
  metadata cards beside it; keys A keep left (reject B), B keep right, Enter keep both, V keep both + tag
  `variant` on both. Low-res/broken: single slide X'd as suggestion, Enter rejects, K keeps. S skips any item.
  When the queue ends → `organizer.go("sort")`. Header counter `Group i of N` / `Pair i of N`.
  Loupe API (Run D uses it too, single-image mode): `property string sourceA; property string sourceB: ""`
  (empty = single image), `property real diameter`, `property real split: 0.5`, `property bool swapped`,
  `property size imageSourceSize: Qt.size(960, 540)`.

### Run D — Sort, Triage, Name views
- **`components/WallpaperOrganizerSortView.qml`**: one row per box that has proposals (tape label
  `NIGHT · <count>`, up to 10 mounts at slideScale 0.85, `+N` chip). ↑/↓ row, Enter `acceptRow` → mounts fly
  into `boxCentre(name)` (staggered 30 ms, shrinking), → enters the row (←/→ slides), 1–9 `setBox` on the
  focused slide (grease digit appears), N new box (inline tape input; call `organizer.englishInputRequested`
  when it opens), Tab → triage.
- **`components/WallpaperOrganizerTriageView.qml`**: queue = inbox paths without a box and not rejected
  (then, if empty, all inbox paths). Loupe 620 px (`WallpaperOrganizerLoupe`, single-image mode, `imageSourceSize` 1280×720), filmstrip on
  top (23 slides, current raised), info card left (name, size, folder, suggested box), mount bottom-right with
  marks. Keys K (keep — clears reject, leaves it unsorted), D reject, 1–9 box, T tag strip under the loupe
  (chips from `WallpaperOrganizerService.allTags()`, Enter adds via `organizer.addTag`), ←/→, U
  `organizer.undoLast()`. Marking advances after 250 ms. Enter → name.
- **`components/WallpaperOrganizerNameView.qml`**: grid (10 columns, scroll with ↑/↓/PgUp/PgDn) of boxed
  slides with `caption2` old name struck and new name from `organizer.newNameFor(path)`; template chips on the
  table rim bottom-right (`{folder}-{nnn}` / `{tone}-{hue}-{nnn}` / `Keep names`), Tab cycles
  `organizer.nameTemplate`. Enter → `organizer.go("confirm")`.

## Rules for every run
- Read `CLAUDE.md` in `~/.config/quickshell` first (danger zones, verification). Never trigger the session
  lock. Before saving QML, check `quickshell ipc call lock status` prints `unlocked`; if locked, stop.
- English UI strings only. Tokens for spacing/durations where a token exists. Colours from the mockup.
- No `Behavior`-`finished` chaining; no `implicitHeight` animation on the window; `HoverHandler`s on
  full-cover items gated by `enabled`.
- Readable code, comments only for constraints. Read your new components fully after writing (qmllint misses
  runtime errors such as `parent.parent` in non-Items).
- Verify: `/usr/lib/qt6/bin/qmllint -I . -I /usr/lib/qt6/qml <your files>` (ignore Singleton "not found" and
  inline-component "Unqualified access" noise) and the reload log
  (`/run/user/1001/quickshell/by-id/*/log.log`: `Configuration Loaded`, no new WARN/ERROR from your files).
  Other runs edit concurrently: ignore transient errors from files you don't own.
- Don't open the overlay (it grabs the keyboard) — I do the integrated check.
- Write `plans/wallpaper-organizer-run-<A|B|C|D>.md`: what you built, deviations, open needs.
