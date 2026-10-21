# Wallpaper Board — implementation spec (2026-10-19)

The approved mockup is `~/Documents/wallpaper-picker-mockups/round2/` (index.html, style.css, app.js,
renders/*.png). It is the visual reference: copy its sizes, colours, timings and motion. This file is the
**contract** between the parallel implementation runs — names below are fixed; do not rename them.

The new picker ("Board") lives next to the existing one ("Classic", `components/WallpaperPicker.qml`, untouched).
A setting chooses which one the wallpaper shortcut opens.

## Flow
1. **Curtain (open)**: a full-screen opaque overlay maps showing exactly the current screen (wallpaper + the
   current workspace's windows, from per-window screencopy captures + a static capture of the top-bar strip).
   The windows part like curtains (left half of the screen → left edge, right half → right edge) and turn into
   40px **spines** (app icon + rotated title) at the screen edges.
2. **Board (browse)**: the bare desktop is the board — current wallpaper blurred and dimmed. Pinned photos
   (= favourites) hang on it; folder **stacks** sit in a tray along the bottom. Stacks fan open in pages.
3. **Viewfinder (inspect)**: a photo grows from its board rect to full screen (FLIP); brackets, HUD (real
   sampler palette/accent/contrast/tone) and a re-tinted top-bar preview appear. Shutter (Enter/Space) applies,
   flashes, and the curtain closes over the new wallpaper; the overlay unmaps on a frame identical to the screen.

## Data model (real data differs from the mockup)
- `/usr/share/wallpapers` has folders of 3 / 7 / 8 / 965 images. The board can't hold them all, so:
- **Pinned photos** on the board = `WallpaperService.favorites` (order kept). Up to `Tokens.wallpaperBoardSlots`
  (18) are on the board; any beyond that go into a "Pinned" stack in the tray.
- **Stacks** in the tray, left → right: `Recent` (band icon `rotate-ccw`), then every folder under
  `WallpaperService.rootDir` (and the root itself if it directly contains images) with ≥ 1 image, sorted by
  name (band icon `folder`), then `Pinned` overflow if any (band icon `star`). Max 7 stacks; extras are omitted.
- **Search**: typing letters opens a virtual `Search` stack whose items are all indexed images whose name or
  path contains the query (case-insensitive). The chip at top-left shows the query and match count.
- **Pin / unpin**: drag a photo out of a fan onto the board area → it becomes a favourite pinned at the drop
  point. Drag a pinned photo onto the tray → unpinned (favourite removed). `F` toggles pin on the focused photo
  (pinning from a fan places it in the first free slot).
- Dragging a pinned photo repositions it; positions persist in `Preferences.wallpaperBoardPositions`.

## Files and ownership (one run owns each file)

### Run A — services, settings, tokens
- `components/Tokens.qml`: add the token block below.
- `components/Preferences.qml`: keys `wallpaperPickerStyle` (string, `"board"` | `"classic"`, default `"board"`),
  `wallpaperBoardPositions` (object: path → `[x, y]` in board coordinates, default `{}`; normalize drops
  entries that are not 2 finite numbers).
- `components/Settings.qml` + `components/SettingsWallpaperPage.qml`: a `SettingsRow` titled `Picker Style`
  (icon `layout-grid`, reset key `wallpaperPickerStyle`) with `SettingsSegmented` options
  `Board` / `Classic`, placed as the first row of the Wallpaper page. Follow the existing
  `wallpaperTransition*` patterns (readonly mirror property, options array, `...Selected()` setter).
- `components/WallpaperService.qml`:
  - `parsePalette()` also keeps `tone` (`"light"`/`"dark"`), `luma` (number 0–255) and `contrast` (number) from
    the sampler output (currently only `#RRGGBB` values survive).
  - `apply(path, transitionType)` — optional second argument overrides the configured transition type
    (the board passes `"none"`). Existing callers unchanged.
  - Image index: `property var imageIndex: []` (entries `{ name, path, folder, size }`, `folder` = absolute dir),
    `property bool indexing`, `function refreshIndex()` (one `find "$rootDir" -mindepth 1 -maxdepth 2 -type f`
    for jpg/jpeg/png/webp, printing `%h\t%f\t%p\t%s`), `function folderGroups()` → array of
    `{ folder, name, items }` sorted by name, skipping empty folders.
  - Thumbnail cache: `function thumbFor(path)` → `"file://" + cached jpg` if known, else the original file URL;
    `function requestThumbs(paths)` queues missing ones; `property int thumbRevision` increments when new thumbs
    land (bindings re-evaluate on it). Backed by `scripts/wallpaper-thumbs.sh` (new): reads absolute paths on
    stdin, writes `~/.cache/quickshell/wallpaper-thumbs/<sha1 of "path\tmtime">.jpg` (480×270, cover crop,
    quality 82, `magick "$src[0]" -resize 480x270^ -gravity center -extent 480x270`), up to 4 in parallel,
    prints `path\tthumbpath` per finished file (existing files are printed without regenerating).
  - `function imageInfo(path)` / `property var imageInfoCache` + `function requestImageInfo(path)`: resolution via
    `magick identify -format '%w %h' "$path[0]"`, cached as `{ width, height }`.

Token block for `Tokens.qml` (follow the file's comment style: say why each value is what it is):
```
// Wallpaper Board — values measured from the approved mockup (round 2).
readonly property int wallpaperBoardSpineWidth: 40
readonly property int wallpaperBoardSpineInset: 8          // gap between spine and screen edge
readonly property int wallpaperBoardEdgeMargin: 72         // board content inset from left/right screen edges
readonly property int wallpaperBoardTopMargin: 96
readonly property int wallpaperBoardTrayHeight: 200        // stack tray along the bottom
readonly property int wallpaperBoardPhotoWidth: 236        // image area of a printed photo (16:9)
readonly property int wallpaperBoardPhotoHeight: 133
readonly property int wallpaperBoardPrintBorder: 6
readonly property int wallpaperBoardPinSize: 12
readonly property int wallpaperBoardSlots: 18              // 6 columns x 3 rows
readonly property int wallpaperBoardColumns: 6
readonly property int wallpaperBoardJitter: 18
readonly property real wallpaperBoardMaxTilt: 4
readonly property real wallpaperBoardFanTilt: 3
readonly property real wallpaperBoardCarryTilt: 5
readonly property int wallpaperBoardFanPage: 8
readonly property int wallpaperBoardDragThreshold: 6
readonly property int wallpaperBoardBackdropBlur: 12       // px, the dimmed wallpaper the board sits on
readonly property real wallpaperBoardBackdropDim: 0.30
readonly property int viewfinderBracketInset: 48
readonly property int viewfinderBracketArm: 56
readonly property int viewfinderScrimHeight: 240
property int wallpaperBoardCurtainDuration: motionLevel === "fast" ? 240 : motionLevel === "calm" ? 480 : 360
property int wallpaperBoardLiftDuration: motionLevel === "fast" ? 280 : motionLevel === "calm" ? 560 : 420
property int wallpaperBoardFanDuration: motionLevel === "fast" ? 190 : motionLevel === "calm" ? 370 : 280
property int wallpaperBoardFanStagger: motionLevel === "fast" ? 20 : motionLevel === "calm" ? 40 : 30
property int wallpaperBoardFlashDuration: motionLevel === "fast" ? 140 : motionLevel === "calm" ? 260 : 200
```
(Place the motion-dependent ones next to `durModalEnter`, which uses the same `motionLevel` pattern.)

### Run B — small visual components
- `components/KeycapHintRow.qml` — the mockup's hint row (`#hints`, `.keycap`, `.sep` in round2/style.css).
  API: `property var groups` (array of `{ keys: ["←", "→"], label: "Move" }`), `property color textColor`,
  `property color accentColor`, `property string fontFamily`, `function flash(key)` (keycap whose label equals
  `key` fills with `accentColor` for `Tokens.durFast`, foreground chosen by luminance). Keycap: height 20,
  min width 20, horizontal padding 6, 1px border `textColor` at 35%, radius 5, 11px text; action word 12px at
  70%; group separator `·` at 45%; soft dark shadow behind text (`MultiEffect` shadow on the row).
- `components/WallpaperBoardPhoto.qml` — one printed photo (mockup `.photo`): `property string source`,
  `property real tilt`, `property bool hovered`, `property bool focused`, `property bool favorite`,
  `property bool pinVisible: true`, `property real printBorder: Tokens.wallpaperBoardPrintBorder` (animated to 0
  during lift), `property bool dimmed`, `property color accentColor`, `property color paperColor: "#F4F1EA"`.
  Hover: scale 1.04, tilt → 0, bigger shadow. Focus: ONE 2px `accentColor` outline 3px outside the print.
  Pin: 12px `accentColor` circle + white specular dot + shadow, top-centre. Favourite: small filled star
  (`assets/icons/star-filled.svg` via `SvgIcon`) bottom-right on the border. Dimmed: opacity 0.35 + blur 2px
  + desaturate. Loading placeholder: blank paper with a faint grain until the image is ready.
  Pointer: `signal clicked()`, `signal carryStarted(real grabX, real grabY)`, `signal carryMoved(real sceneX,
  real sceneY)`, `signal carryEnded(real sceneX, real sceneY)`, `signal hoverChanged(bool on)`;
  press + move > `Tokens.wallpaperBoardDragThreshold` = carry, otherwise click.
- `components/WallpaperBoardStack.qml` — rubber-banded pile (mockup `.stack`): `property var thumbs` (up to 3
  sources, top first), `property int count`, `property string label`, `property string iconName`,
  `property bool open`, `property string pageText` (e.g. `"9–16 / 965"`, shown on the band when non-empty),
  `property color accentColor`, `property color bandColor: "#C9A227"`, text props. Shows 3 offset photos,
  a 6px band across the top photo with the icon, a count badge, and the label (12px, 70%) under the pile.
  `signal clicked()`. `open` lifts the pile slightly and brightens the band.

### Run C — curtain
- `components/WallpaperBoardCurtain.qml` — `Item` filling the overlay.
  Inputs: `property var windows` — array of `{ address, x, y, width, height, title, iconSource, focused,
  toplevel }` in screen coordinates; `property real progress` (0 = windows at real positions, 1 = gathered as
  spines; the parent animates it); `property real windowRounding`, `property int borderSize`,
  `property color activeBorderColor`, `property color inactiveBorderColor`, text/colour/font props.
  Output: `readonly property bool ready` — true when every window's `ScreencopyView` (`live: false`,
  `captureSource: toplevel`) `hasContent`, or after 150ms whichever first (windows without content then draw a
  plain tile with their icon).
  Geometry: a window whose centre x < screen centre goes left, else right. At `progress` p the capture
  translates towards its edge; its final spine rect is x = `Tokens.wallpaperBoardSpineInset` (left) or
  `width - inset - spineWidth` (right), y/height = the window's own. Over the last 40% of p the capture
  cross-fades into the spine (window fill colour at 85%, 1px `rgba(255,255,255,0.10)` border, radius =
  rounding, focused window keeps a 2px `activeBorderColor` border; app icon 20px at top, title rotated 90°
  reading top-to-bottom, 12px, 70%, elided to the spine height). Windows on the same side that would overlap
  as spines shift inward by spineWidth + 4 each.
  Captures are rounded with `OpacityMask` (radius = `windowRounding`) and drawn with a `borderSize` border
  (active/inactive colour) so frame 0 matches the real screen.

### Run D — viewfinder
- `components/WallpaperViewfinder.qml` — `Item` filling the overlay, drawn above the full-screen photo.
  Inputs: `property var entry` (`{ name, path, folder, size }`), `property var wallpaperPalette` (the
  `WallpaperService.paletteFor()` object: `accent`, `secondary`, `tertiary`, `neutral`, `surface`, `tone`,
  `luma`, `contrast`), `property var info` (`{ width, height }` or `{}`), `property bool favorite`,
  `property bool gridVisible`, `property string colorScheme` (`dark`/`dim`/`light`/`auto`),
  `property real reveal` (0..1, parent animates), text/font props, `property rect barRect` (the real top bar's
  collapsed rect). `signal favoriteToggled()`. `function shutter()` plays the bracket snap (10px in and back,
  120ms) and the white flash (0 → 0.85 → 0 over `Tokens.wallpaperBoardFlashDuration`).
  Contents (mockup `#viewfinder`, `#hud`, `#barPreview`): four L brackets (`viewfinderBracketArm`, 2px,
  white 85%, inset `viewfinderBracketInset`), centre crosshair 16px, thirds grid when `gridVisible` (each line
  1px white 45% + 1px `rgba(0,0,0,0.35)` companion; same for the crosshair), bottom scrim (eased gradient,
  `rgba(0,0,0,0.62)` → 0 over `viewfinderScrimHeight`), HUD on one baseline row inside the brackets:
  left = name (15px medium) + faint `W×H · size · folder`; centre = 5 swatches (accent, secondary, tertiary,
  neutral, surface) + `Accent` + accent chip + hex + faint `N.NN:1`; right = tone meter (160px track, 9 ticks,
  marker at luma/255, `Dark`/`Light` labels) with `Theme · <Mode>` under it (`Auto → Light|Dark` from `tone`
  when `colorScheme` is auto); far right a circular favourite button (`star`/`star-filled`). While the palette
  is missing show `Sampling…` in the centre group. Text levels 100/70/45% white, all with
  `0 1px 2px rgba(0,0,0,0.55)` shadow. Bar preview: a pill at `barRect` tinted from the palette (fill =
  `surface` at 0.58 over the image, 1px border + clock text in `accent`), clock text = current time `HH:mm`.

### Run E — integration (after A–D)
- `components/WallpaperBoard.qml` — `PanelWindow`, layer `WlrLayer.Overlay`, namespace
  `quickshell-wallpaper-board`, anchors all edges, exclusion ignore, keyboard Exclusive while open,
  `visible: open || closing`. State machine (`property string boardState`: `closed` → `capturing` → `opening` →
  `board` → `lifting` → `inspect` → `returning` → `board` …, `applying`, `closing`) with explicit transition
  functions, durations from the tokens above (never hard-coded). Owns: client snapshot (`hyprctl -j clients` +
  `activeworkspace` + `getoption decoration:rounding` + `general:border_size` at open, current workspace only,
  mapped and not hidden), the output capture used only for the top-bar strip, the base wallpaper image, the
  curtain, the backdrop (blur + dim), pinned layout (jittered 6×3 grid from a stable hash of the path, or saved
  position), the tray, fans (arc above the stack, inside the board, others dimmed, paging by 8 with
  PageUp/PageDown, wheel, or ←/→ past the ends), search, keyboard focus, carry (grab-point retention, inertia
  tilt, pick-up/drop tick sounds `/usr/share/sounds/ocean/stereo/button-pressed.oga`; play sounds the way
  `WorkspaceCamera.playCarrySound()` does, via `canberra-gtk-play` in `Quickshell.execDetached`), FLIP lift into the
  viewfinder and back, shutter (sound `/usr/share/sounds/freedesktop/stereo/camera-shutter.oga`,
  `WallpaperService.apply(path, "none")`, then the curtain closes over the new wallpaper), the hint row
  (`KeycapHintRow`), and `signal englishInputRequested()` on open (type-to-search must get Latin letters).
  Keys exactly as the mockup: board `←→↑↓` move · `↵` inspect · `F` pin · `Esc` (clear search → gather fan →
  close); inspect `←→` browse · `G` grid · `F` pin · `↵`/`Space` shutter · `Esc` back.
- `shell.qml`: instantiate `WallpaperBoard` next to `WallpaperPicker` (never above `LockScreen`; see CLAUDE.md
  rule 6), route `toggleWallpaperPicker()` by `Preferences.wallpaperPickerStyle`, extend `closeOverlaysExcept`
  to close the board, wire theme colours/fonts, `screen: center.screen`, `currentPath: root.lastWallpaperPath`,
  `colorScheme`, and `onEnglishInputRequested: root.ensureEnglishInput()`.
- Hyprland (done by me, not Codex): `window-rules.lua` layer rule `no_anim` for
  `^quickshell-wallpaper-board$` so map/unmap are instant (frame 0 and the last frame equal the screen).

## Rules for every run
- Read `CLAUDE.md` and `DESIGN_PERSONA.md` first. English UI strings only. Tokens instead of magic numbers.
  Icons via `SvgIcon` (Lucide set in `assets/icons/`), never font glyphs for buttons.
- Comments in English, only for constraints the code can't express.
- Never trigger the session lock, never dispatch `power-launchpad`, never run hyprctl dispatches.
- Other runs edit other files at the same time: lint only your own files
  (`/usr/lib/qt6/bin/qmllint -I . -I /usr/lib/qt6/qml <files>`; ignore Tokens/singleton "not found" and
  inline-component "Unqualified access" noise) and ignore transient reload errors in the quickshell log.
