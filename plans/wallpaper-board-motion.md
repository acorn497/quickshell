# Wallpaper Board — motion pass M1–M27 (2026-10-19)

The user approved all 27 ideas. Three agents implement them in parallel, split by file. The API below is the
contract between them — names are fixed. Tokens are already in `components/Tokens.qml` (block "Wallpaper Board
motion pass"): `wallpaperBoardAmbientMotion`, `wallpaperBoardDropStagger`, `wallpaperBoardDropDuration`,
`wallpaperBoardPinDuration`, `wallpaperBoardShutterDuration`, `wallpaperBoardDevelopDuration`,
`wallpaperBoardFocusPullDuration`, `wallpaperBoardHudStagger`, `wallpaperBoardSwayPeriod`,
`wallpaperBoardSwayAmount`, `wallpaperBoardLeanMax`, `wallpaperBoardLeanRadius`, `wallpaperBoardParallax`,
`wallpaperBoardCurtainOvershoot`, `wallpaperBoardDropHeight`. Existing: `durFast`, `durModalEnter`,
`wallpaperBoardFan*`, `wallpaperBoardLiftDuration`, `wallpaperBoardFlashDuration`, `wallpaperBoardCurtainDuration`.
Never hard-code a duration. Only growing surfaces overshoot. No `Behavior` on a value a chained step waits for
(Behaviors never emit `finished` — CLAUDE.md); chain with `SequentialAnimation`/`ScriptAction`.

## Agent 1 — WallpaperBoardPhoto.qml + WallpaperBoardStack.qml
Photo (new public API, everything else unchanged):
- `property real swayAmount: 0`, `property real swayPhase: 0` (0..1). When `swayAmount > 0` the photo rotates
  ±swayAmount around its pin (transform origin = pin) with period `Tokens.wallpaperBoardSwayPeriod`, phase-offset
  by `swayPhase`. A looping animation that runs only while `swayAmount > 0 && visible`. (M5)
- `property real lean: 0` — degrees added to the rotation (the board computes it from the cursor). (M6)
- Hover lift (M8): besides scale 1.04, the photo rises 4px and its shadow grows longer and softer
  (offset ~12 → 22, blur up), over `Tokens.durFast`.
- Pin glint (M10): when `focused` turns true, a thin white specular streak sweeps across the pin once
  (`Tokens.durModalEnter`).
- `property bool showFocusRing: true` — when false the photo draws no focus ring (the board draws a moving one).
- `function dropIn(delayMs)` (M1): after `delayMs`, the photo starts `Tokens.wallpaperBoardDropHeight` px higher,
  opacity 0, scale 1.06, pin hidden; it falls into place over `Tokens.wallpaperBoardDropDuration` (OutBack, small
  overshoot ≈ 4px), and at landing the pin pierces (same as `pinIn()`).
- `function popPin()` (M15): the pin jumps up 16px, scale 1.2, and fades out over `Tokens.wallpaperBoardPinDuration`.
- `function pinIn()` (M15): the pin drops from 16px above with scale 1.25 → 1, and the photo does one 1.02 → 1
  bounce, over `Tokens.wallpaperBoardPinDuration`.
- `property bool flipped: false` (M18): flips around the Y axis (180°, `Tokens.durModalEnter`) to show the paper
  back: `paperColor` slightly darker, a faint pencil-like file name (Tokens.textCaption, 35% dark ink, rotated -2°).
  The pin stays on top when flipped.
Stack:
- `function enter(delayMs)` (M2): after `delayMs` the stack slides up from 140px below with opacity 0 → 1 over
  `Tokens.wallpaperBoardDropDuration` (OutCubic).
- Band (M11): when `open` turns true the rubber band snaps off — it stretches (scaleX 1.08), then flies up 24px,
  rotates −12° and fades out over `Tokens.wallpaperBoardPinDuration * 1.5`; when `open` turns false it snaps back on
  (reverse, ending with a 1.04 → 1 tension wobble).
- Odometer (M14): the count badge and `pageText` roll to new values (old text slides up and out, new text slides
  in from below, `Tokens.durFast`), per changed string — not per digit is fine.
- `function absorb()` (M17): a quick 1.06 → 1 pulse of the whole pile (a photo just landed in it).

## Agent 2 — WallpaperBoardCurtain.qml + WallpaperViewfinder.qml
Curtain:
- M3: windows travel `Tokens.wallpaperBoardCurtainOvershoot` px past their final spine position and settle back.
  Map it from `progress` (the parent animates progress 0→1 with a Bezier): add an edge-ward offset
  `overshoot * bump(progress)` where `bump` rises from 0 at p=0.7 to 1 at p≈0.9 and returns to 0 at p=1 (e.g. a
  half sine over [0.7, 1]). It also plays (mirrored) when closing because it is a pure function of progress.
- M4: windows reach their edge in order of distance; each window's capture→spine cross-fade window is shifted
  later by its rank among windows on the same side (`fadeStart = 0.6 + 0.08 * rank`, clamped so it ends by 1).
Viewfinder:
- M21: bracket inset animates in from the outside: `inset = bracketInset - 32 * (1 - easedReveal)` (they tighten
  from near the screen edge to their place).
- M22: the three HUD groups enter one after another as `reveal` rises (left, centre, right offset by
  `Tokens.wallpaperBoardHudStagger`-equivalent fractions of reveal; each rises 8px and fades in). Palette swatches
  pop in one by one (scale 0.6 → 1, staggered by `Tokens.wallpaperBoardHudStagger`) when `wallpaperPalette`
  arrives or changes.
- M24: the tone-meter needle animates to a new luma with a small overshoot (OutBack, `Tokens.durModalEnter`).
- M25: `shutter()` keeps the bracket snap and the sound is the board's job; replace the white flash with an iris:
  six dark blades (near-black, 92% opacity) closing from the screen edges toward the centre and opening again
  over `Tokens.wallpaperBoardShutterDuration` (close 45% / hold 10% / open 45%). Implement with `Shape`/`ShapePath`
  or rotated rectangles; it must cover the whole screen when closed. Keep a function `shutter()` with the same name.
  Add `signal shutterClosed()` emitted at the moment the iris is fully closed (the board swaps images then).

## Agent 3 — WallpaperBoard.qml (uses the APIs above; do not edit the other files)
- M1: when the curtain is ~70% open, call `dropIn(i * Tokens.wallpaperBoardDropStagger)` on the pinned photos in
  board order (top-left first).
- M2: then `enter(...)` on the stacks, starting 120ms after the first drop, staggered by the drop stagger.
- M5: pinned photos get `swayAmount: Tokens.wallpaperBoardAmbientMotion ? Tokens.wallpaperBoardSwayAmount : 0`,
  `swayPhase: hash01(path, 13)`; never sway while hovered, focused, carried or flipped.
- M6 + M7: one `HoverHandler` on the common ancestor of the board content (NOT on an overlapping sibling — see
  CLAUDE.md: an overlay's HoverHandler blocks hover below) gives the pointer position. Each photo's `lean` =
  `LeanMax * clamp(dx / LeanRadius, -1, 1) * falloff(distance)` (0 beyond `LeanRadius`), smoothed. The backdrop
  translates by `-(pointer - centre) / centre * Tokens.wallpaperBoardParallax` and is scaled 1.02 so its edges never
  show. Both only when `Tokens.wallpaperBoardAmbientMotion`.
- M9: pass `showFocusRing: false` to photos; draw one focus ring item (2px accent, 3px gap) on the board that
  animates x/y/width/height/rotation from the previous focused photo to the next (`Tokens.durFast`, OutCubic).
- M12: fan cards fly out of the stack: start at the stack's photo centre with the stack's tilt and scale 0.82,
  end at their fan slot with a small landing overshoot (≈4px, the "착" moment). Keep the existing stagger.
- M13: page change = current cards sweep back into the stack (reverse deal, `Tokens.durFast` per card,
  stagger/2), then the new page deals.
- M15: carry start → `popPin()` on the carried photo; on drop that pins or keeps it pinned → `pinIn()`; returning
  from inspect → `pinIn()` on the source photo (this restores the pin pop skipped in the first build).
- M16: while carrying a fan card over the board area (would pin), show a drop ghost at the snapped landing
  rect: 20% photo + 1px dashed accent outline. While carrying a pinned photo over the tray (would unpin), the tray
  glows: a soft accent gradient line along the tray top (opacity 0 → 0.8, `Tokens.durFast`).
- M17: unpin drop → the photo flies to the stack it belongs to (its folder's stack, else Recent), rotating ~180°,
  scaling to 0.3 and fading over `Tokens.durModalEnter`; then call `absorb()` on that stack.
- M18: with a non-empty search query, pinned photos that do not match get `flipped: true`; matching ones scale
  1.03 and raise their z. (The search fan behaviour stays.)
- M19: the search chip shows the query as per-character items; a newly typed character pops in (scale 1.4 → 1,
  `Tokens.durFast`); a deleted one shrinks out.
- M20: after the lift settles, the full-screen photo pulls focus: blur from ~0.5 to 0 over
  `Tokens.wallpaperBoardFocusPullDuration` (MultiEffect on the lift image). Same on each browse.
- M23: browsing in inspect slides: the old photo moves 120px opposite to the step direction and fades, the new one
  enters from 120px on the step side (`Tokens.durModalEnter`, OutCubic).
- M25/M26: shutter sequence = sound + `viewfinder.shutter()`; on `viewfinder.shutterClosed` apply the wallpaper
  and swap the base image; after the iris opens, "develop" the lift photo: a white overlay 0 → 0.7 → 0 and
  saturation −1 → 0 over `Tokens.wallpaperBoardDevelopDuration`; then fade the viewfinder and close as today.
- M27: Esc-close from the board: during the first 60% of the closing curtain, pinned photos and fan cards fly
  toward the tray centre (scale 0.4, fade out), staggered in reverse board order.
- M3/M4/M21/M22/M24 need nothing from you beyond driving `curtainProgress` / `viewfinderReveal` as today.

## Rules (all agents)
Read CLAUDE.md and DESIGN_PERSONA.md first. This is the LIVE shell: before EVERY save run
`quickshell ipc call lock status`; save only on `unlocked` (if a reload is in progress it may briefly print
something else — wait 3s and retry once). Other agents save other files at the same time: if the reload log shows
`X is not a type` or errors in files you did not touch, ignore them; after your LAST save make sure your own files
load (if the log's last load failed because of you, fix it; if the reload didn't happen, change your file's content
again — `touch` does not reload). Never trigger the lock, never dispatch anything, never open the board, never
commit/stash/checkout. Lint your files with `/usr/lib/qt6/bin/qmllint -I components -I /usr/lib/qt6/qml <file>`
(ignore Tokens/singleton "not found", inline "Unqualified access", "PanelWindow not creatable", the intentional
`thumbRevision` expression statement). Re-read your files for runtime mistakes lint misses. Report per M-number
what you did, and anything you could not do.

## Changes after the user tried it (2026-10-19)
- M20: the blur now ramps up during the lift (0 → 0.4) and the focus pull is 520ms; a sharp→blurred pop at landing
  felt wrong.
- M25: the iris is slower (800ms). Behind the closed iris the windows return to place and the board is cleared,
  so the iris opens on the real arrangement; the board closes when the iris is open (no curtain close).
- M26 (develop) removed on request. M1/M2: photos and stacks are hidden from the first frame of opening; their
  drops are delayed to 70% of the curtain instead of being triggered there.
