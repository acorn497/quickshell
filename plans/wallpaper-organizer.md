# Wallpaper Organizer — plan (2026-10-19)

User request: "월페이퍼 정리기 만들자". Scope chosen by the user: **all four** — fast triage mode, automatic
folder sorting, duplicate / low-res filtering, renaming + tags. Form: **inside Quickshell**.

## Library as measured today (`/usr/share/wallpapers`, 3.7 GB)
- 1,011 images: `hyprland_wallpapers/` 982 (flat, plus `Dynamic-Wallpapers/{Dark,Light}`), `New Folder/` 8
  (wallhaven 3840x1600), `Catppuccin/` 7, `Next/` `Air/` `Horos/` = KDE packages (`contents/images/*` +
  `metadata.json`, depth 3 — `WallpaperService.refreshIndex()` uses `-maxdepth 2` and misses these 29 files).
- Exact duplicates (md5): 12 groups / 24 files.
- Perceptual (dHash 9x8, 64 bit) pairs: d=0 15, ≤2 27, ≤4 60, ≤6 127. **d≤4 is not "duplicate"**: the
  Catppuccin set are recolours of hyprland images at d=3, Horos images match hyprland ones at d=1–2.
  → exact dupes may be auto-proposed for trash; near-dupes are always a side-by-side human decision.
- Resolution: 32 below 1920x1080, 544 are ≥3840 wide, 64 ultrawide (>1.9), 10 narrow (<1.5).
- Broken: `hyprland_wallpapers/ddg_1774782672860867551.jpg` is an HTML page (5 KB) named .jpg.
- Tone spread (HSL of 64x64): lightness q10/25/50/75/90 = .16/.24/.34/.45/.58, saturation = .09/.17/.31/.49/.67.
- Permissions: dirs are 777 (root-owned files in `hyprland_wallpapers` can still be moved/renamed/trashed by the
  user); `/` and `/home` are the same filesystem → `gio trash` lands in `~/.local/share/Trash` (restorable).
- Full scan with ImageMagick (`-define jpeg:size=256x256 -thumbnail`), 8 parallel: **53 s** cold.
  Prototype: `scratchpad/org/probe.sh` + `analyze.py` of the 2026-10-19 session.

## Architecture
### Backend — `scripts/wallpaper-organize.py` (stdlib only + `magick`; no PIL/numpy installed)
- `scan [--root DIR]` → incremental cache `~/.cache/quickshell/wallpaper-organizer/index.json`, keyed by path,
  reused when (size, mtime) unchanged. Per image: `w h md5 dhash` + colour stats from a 32x32 RGB sample:
  mean lightness, mean saturation, saturation-weighted circular hue histogram (8 families: red orange yellow
  green cyan blue purple pink), `decodable`. Prints `progress <done> <total>` lines, then `done <n>`.
  Parallel workers (8), one `magick` call per image.
- `report` → one JSON on stdout: `exactDupes` (groups, keeper = shortest path / not in a package),
  `nearDupes` (pairs d≤6 not already exact, with d), `lowRes` (< screen 1920x1080), `broken`, and per image
  `autoTags` + `proposedFolder`.
- `apply PLAN.json` → ops `{op: trash|move|rename, from, to}`; validates every op before touching anything
  (target exists, collision, outside root, package file), trashes with `gio trash`, never `rm`. Writes a
  journal `~/.local/state/quickshell/wallpaper-organizer/journal-<ts>.json` and prints the old→new path map.
- `undo [JOURNAL]` → reverses moves/renames; trashed files restored via `gio trash --restore` (trash:// URIs
  recorded at apply time).
- Tests: `scripts/test_wallpaper_organize.py` on a generated fixture tree (magick-made images: dupes,
  recolour, tiny, fake HTML .jpg, KDE package) — never on the real library.

### Rules
- **Auto tags** (computed, not stored): tone `dark` (L<.22) / `light` (L>.55) / `mid`; `mono` (S<.12),
  `vivid` (S>.55), `pastel` (L>.5 and .12≤S≤.4); hue family if it holds ≥35 % of the weighted histogram;
  aspect `ultrawide` / `16:10` / `16:9` / `portrait`; res `4k` / `qhd` / `fhd` / `low`. Thresholds sit at the
  top of the script and get tuned against the real library before the UI ships.
- **Proposed folder** (default scheme "by colour mood"): Mono → Night (dark) → Pastel → Warm (red/orange/yellow)
  → Green → Cool (cyan/blue) → Violet (purple/pink) → Mixed. First matching rule wins. Content categories
  (anime, nature, city) need a vision model — out of scope; they are manual tags.
- **Manual tags**: `~/.local/share/quickshell/wallpaper-tags.json`, keyed by **md5** so they survive moves and
  renames. Owned by WallpaperService (FileView); search in Board/Classic matches name, path, auto + manual tags.
- **Rename** templates: `{folder}-{nnn}` (default), `{tone}-{hue}-{nnn}`, `keep`. Numbering per folder, stable
  order = current name. Wallhaven ids are kept as a suffix only when the user ticks "keep source id".
- **Never touched**: KDE package files (`*/contents/images/*`, `metadata.json`), `Dynamic-Wallpapers/{Dark,Light}`
  pairs, non-image files (`LICENSE`). They are read, tagged and may appear in dupe reports, but every op on
  them is refused; for a package the whole package dir is the only trashable unit.

### Path rewrite after apply (the trap)
Paths are persisted in `Preferences` (`stateDir/settings.json`): `lastWallpaperPath`,
`dynamicAccentWallpaperPath`, `sidePanelWallpaperDir`, `favoriteWallpapers`, `recentWallpapers`,
`wallpaperCollections`, `wallpaperBoardPositions` (keys). WallpaperService caches keyed by path:
`thumbnailPaths`, `dimensions`, `imageInfoCache`, `paletteCache`. After `apply` the service maps every one of
those through the old→new map (trashed → dropped; trashing the current wallpaper is refused unless the user
picks a replacement first). awww keeps the current image in memory, so no re-apply is needed.
The greeter reads its own copy in its state dir — unaffected.

### UI — one combined flow (form still to be chosen, see below)
Opened from Settings → Wallpaper ("Organize…") and the global shortcut `quickshell:wallpaper-organizer`.
1. **Scan** — progress, then a summary: N dupes, N near, N low-res, N broken, N unsorted.
2. **Clean** — exact dupes pre-marked for trash (keeper highlighted, swap with a key); near pairs side by side
   (keep left / keep right / keep both / "variant" tag); low-res + broken list.
3. **Sort** — proposed folders as groups; bulk accept, drag or number-key individual images to another folder,
   new folder by typing.
4. **Triage** — one image at a time, full screen: `K` keep, `D` trash, `1-9` move to folder, `T` tag, `←/→`,
   `U` undo last. Covers the "unsorted" remainder or any folder the user points it at.
5. **Name** — old → new preview for the chosen template.
6. **Apply** — single journal; a toast with **Undo** stays until the overlay closes.
Nothing touches disk before step 6; steps 2–5 only edit an in-memory plan.

## Order of work
1. Backend script + tests (UI-independent) — can start now.
2. Threshold tuning against the real library (my own measurement, not the agent's).
3. Form brainstorm → mockup (Haiku draft → Sonnet finish, per the mockup pipeline; Codex quota is out until
   2026-11-18) → spec with file ownership → implementation runs.
4. WallpaperService: index depth fix, tags FileView, apply/undo + path rewrite.

## Safety
- Never trigger the session lock; don't reload the shell while it can lock ([[reload-while-locked-kills-lock]]).
- Tests run only on fixture dirs in the scratchpad; the real library is only read until the user presses Apply.
