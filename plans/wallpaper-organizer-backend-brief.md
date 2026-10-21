# Brief — `scripts/wallpaper-organize.py` (backend only, no QML)

Read `plans/wallpaper-organizer.md` first; this brief implements its "Backend" + "Rules" sections. Do not touch
any `.qml` file and do not reload the shell. Never run anything that locks the session.

## Hard safety rules
- **Never modify `/usr/share/wallpapers`.** You may run `scan` / `report` against it (read-only, cache goes to
  `~/.cache/quickshell/wallpaper-organizer/`). `apply` / `undo` may only ever run against fixture trees under
  `$TMPDIR` (tests). Before any real run, re-read this rule.
- Deleting = `gio trash <path>` only. No `os.remove`, `shutil.rmtree`, `rm`.
- Python: stdlib only (no PIL/numpy installed); images via the `magick` CLI. Run tests with `python3 -I`.
- Style: readable, normal names, one statement per line, short functions, English comments only where a
  constraint isn't obvious. Match `scripts/bluetooth-presence.py` / `scripts/galaxy-buds-battery.py` style.

## CLI
`wallpaper-organize.py [--root DIR] [--cache FILE] [--state-dir DIR] <command>`
Defaults: root `/usr/share/wallpapers`, cache `~/.cache/quickshell/wallpaper-organizer/index.json`,
state dir `~/.local/state/quickshell/wallpaper-organizer/`.

### `scan [--jobs 8]`
- Walk root **recursively** (no depth limit). Images = suffix in .jpg .jpeg .png .webp (case-insensitive).
- Reuse a cache entry when `size` and `mtime_ns` match; otherwise analyse. Drop entries whose file is gone.
- Analysis per file, with a `concurrent.futures.ThreadPoolExecutor` running `magick` subprocesses:
  1. md5 of the file bytes (hashlib, chunked).
  2. One `magick` call: `magick <file>[0] -define jpeg:size=256x256 -auto-orient -thumbnail 256x256! ...`
     producing both a 9x8 gray raw (`-colorspace gray -resize 9x8! -depth 8 gray:`) for dHash and a 32x32
     sRGB raw (`-resize 32x32! -depth 8 rgb:`) for colour. Two calls are fine if one is awkward; measure.
     Width/height from `magick identify -format '%w %h' <file>[0]` (or `-ping`).
  3. dHash: 64-bit, bit = pixel[y][x] > pixel[y][x+1] for x in 0..7, row-major, as a 16-hex-char string.
  4. Colour from the 1024 RGB pixels, converted to HSL in Python (`colorsys.rgb_to_hls`):
     `lightness` = mean L, `saturation` = mean S, `hueHist` = 8 floats summing to 1 = saturation-weighted
     histogram over families red [345,15) orange [15,45) yellow [45,70) green [70,165) cyan [165,200)
     blue [200,255) purple [255,290) pink [290,345) degrees. All-grey image → all zeros.
  5. If magick fails or the file isn't an image (e.g. an HTML page named .jpg): `broken: true`, other fields null.
- Output, line-buffered: `progress <done> <total>` at most every 20 files and at the end, then `done <count>`.
  Write the cache atomically (temp file + `os.replace`). Exit 0 unless root is missing.

### `report`
One JSON object on stdout (requires a cache; run scan first or fail with exit 2 and a message on stderr):
```
{ "root": ..., "screen": [1920,1080], "count": N,
  "images": [ {path, name, folder, w, h, size, md5, dhash, lightness, saturation, hueHist,
               broken, protected, autoTags: [...], proposedFolder: "..."} ],
  "exactDupes": [ {"keep": path, "others": [paths]} ],
  "nearDupes":  [ {"a": path, "b": path, "distance": d} ],   # d <= 6, excluding pairs already exact dupes
  "lowRes": [paths], "broken": [paths] }
```
- `folder` = parent dir relative to root ("" for root itself).
- `protected` = true for KDE package files (any path containing `/contents/images/`), anything under
  `Dynamic-Wallpapers/`, and non-image files are not listed at all.
- Exact-dupe keeper: non-protected beats protected (prefer keeping the protected copy if there's one —
  protected files are never trashed, so `others` must never contain a protected path; if all copies are
  protected, omit the group); then shortest path; then alphabetical.
- Near dupes: O(n²) over ~1k images is fine (popcount via `int.bit_count()`).
- `lowRes`: w < 1920 or h < 1080 (not broken).
- Thresholds as named constants at the top of the file (they will be tuned):
  `DARK_L = 0.22, LIGHT_L = 0.55, MONO_S = 0.12, VIVID_S = 0.55, PASTEL_L = 0.50, PASTEL_S = (0.12, 0.40),
  HUE_DOMINANT = 0.35, NEAR_DUPE_MAX = 6`.
- `autoTags` (order: tone, saturation, hue, aspect, res): tone `dark` / `light` / `mid`; `mono` | `vivid` |
  `pastel` (at most one, checked in that order); dominant hue family name if its share ≥ HUE_DOMINANT;
  aspect `portrait` (<1) / `16:10` (1.55–1.65) / `16:9` (1.73–1.82) / `ultrawide` (>1.9) / none otherwise;
  res `4k` (w ≥ 3840) / `qhd` (≥ 2560) / `fhd` (≥ 1920) / `low`.
- `proposedFolder` — first match wins: `Mono` (mono) → `Night` (dark) → `Pastel` (pastel) →
  `Warm` (dominant red/orange/yellow) → `Green` → `Cool` (cyan/blue) → `Violet` (purple/pink) → `Mixed`.
  Protected and broken images get `null`.

### `apply PLAN.json`
PLAN: `{"ops": [{"op": "trash"|"move"|"rename", "from": abs path, "to": abs path (move/rename only)}]}`.
`move` = into another dir (creating it, inside root), `rename` = same dir new basename. Treat both the same
mechanically (`os.rename`; same filesystem).
- **Validate all ops first, touch nothing if any fails**; print `error <index> <reason>` lines and exit 3.
  Reasons: `missing` (from doesn't exist), `outside-root` (from or to not under root after
  `os.path.realpath`), `protected`, `exists` (to exists, or two ops target the same `to`), `chain` (an op's
  `from` is another op's `to`, or same `from` twice), `bad-name` (basename empty, contains `/`, starts
  with `.`, or changes the extension case-insensitively).
- Execute in order. Trash via `gio trash`; record the trash URI: after trashing, find the matching entry in
  `~/.local/share/Trash/info/*.trashinfo` (`Path=` url-decoded equals original, newest `DeletionDate`) —
  store the info file's basename. If an op fails mid-way, stop, write the journal of what was done, print
  `error <index> <reason>`, exit 4.
- Journal `<state-dir>/journal-<YYYYmmdd-HHMMSS>.json`:
  `{"root": ..., "created": iso, "ops": [{op, from, to, trashInfo?}]}` (only executed ops).
- stdout: `map <from>\t<to>` per move/rename, `trashed <from>` per trash, then `journal <path>`.
- Update the cache for moved/renamed paths (rekey entries; mtime is preserved by rename) and drop trashed ones.

### `undo [JOURNAL]` (default: newest journal in state dir that has no `.undone` sibling)
- Reverse ops in reverse order: rename `to` → `from` (refuse that op if `from` now exists); trashed files
  restored by moving `~/.local/share/Trash/files/<name>` back to `from` and removing the `.trashinfo`
  (`gio trash --restore` needs the trash:// URI; either way is fine as long as the test proves it).
- stdout: `map <to>\t<from>` / `restored <from>`, then `undone <journal>`. Touch `<journal>.undone`.
- Trash in tests: set `XDG_DATA_HOME` to a temp dir so the test trash is isolated, and make the trash lookup
  honour `XDG_DATA_HOME` (`$XDG_DATA_HOME/Trash`, default `~/.local/share/Trash`). Check that `gio trash`
  actually uses `$XDG_DATA_HOME/Trash` for a file under `$TMPDIR`; if it uses `$topdir/.Trash-$uid`
  instead (different filesystem), handle both locations in lookup and say which one the test hit.

## Tests — `scripts/test_wallpaper_organize.py` (unittest, run `python3 -I -m unittest` style)
Fixture tree built with `magick` in a `tempfile.TemporaryDirectory()`:
- a 1920x1080 gradient + an exact byte copy in another folder (exact dupe);
- the same gradient with `-modulate 100,100,140` (hue-shifted recolour → near dupe, distance ≤ 6);
- a 640x360 image (lowRes); a 3840x1600 image (ultrawide, 4k);
- a near-black image (Night), a grey image (Mono), a light low-saturation image (Pastel), a saturated red
  (Warm), blue (Cool);
- a text file named `fake.jpg` with HTML content (broken);
- `Pkg/contents/images/1920x1080.png` + `Pkg/metadata.json` (protected), and an exact copy of it outside the
  package (the outside copy must be listed in `others`, the package file is `keep`).
Cases: scan counts + incremental reuse (second scan re-analyses 0 files — expose that count in `done` line
or progress); report fields above; apply happy path (trash + move + rename, journal, map lines, cache
rekeyed); apply validation (each reason) leaves the tree byte-identical; undo restores the exact tree
(compare a sorted list of (relpath, md5) before/after).

## Verify and report
- `python3 -I -m unittest scripts/test_wallpaper_organize.py -v` passes.
- Then, read-only on the real library: `scripts/wallpaper-organize.py scan` (report wall time; previous
  shell prototype: 53 s cold for 1,011 files) and a second `scan` (should take ~1 s), then `report` and give:
  count, exactDupes groups, nearDupes pair count, lowRes, broken (expect `ddg_1774782672860867551.jpg`),
  and the proposedFolder histogram. Do not run apply/undo on the real library.
- Write a short result note to `plans/wallpaper-organizer-backend-result.md`: what was built, test output
  summary, the real-library numbers, anything you deviated from and why.
