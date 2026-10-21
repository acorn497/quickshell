# Run D — Sort, Triage, Name views (2026-10-19)

Files: `components/WallpaperOrganizerSortView.qml`, `WallpaperOrganizerTriageView.qml`, `WallpaperOrganizerNameView.qml`.
Each is a 1792x780 `Item` with `property var organizer` and `function handleKey(event) -> bool`. Coordinates are the
mockup's page coordinates minus the table origin (64,72). Each view sets `organizer.headerText` through a `Binding`.

## Behaviour
- **Sort**: rows = boxes that have members (target = `boxOf[path]` or `proposedFolder`), up to 10 mounts at 0.85, tape
  label `NIGHT · n`, `+N` chip, scrolls when more than 7 rows (the 8th box, Mixed, does not fit the table). Up/Down row,
  Right/Left enter/leave the row, Enter `acceptRow` + stagger-30 ms arc flight (<= 10 visible slides) to
  `boxCentre(name)`, 1-9 `setBox` on the focused slide (grease digit; slide stays in its new box's row until that row is
  accepted), N inline tape input (`englishInputRequested()` on open, Esc closes the field only, Enter `addBox`), Tab
  triage. With no rows, Enter goes to triage.
- **Triage**: queue snapshot at open (unboxed + unrejected inbox paths, else all). Filmstrip of 23 slides (Loader per
  queue entry, active within +-11), 620 px Loupe (single image, 1280x720 source), info card, bottom-right mount with
  marks and removable tag tapes. K clears reject/box and draws a circle, D rejects (clears box; refusal shows a notice),
  1-9 box (clears reject), T tag field + chips from `allTags()`, U undoes the last mark (pops exactly the undo entries
  that mark pushed) and returns to that slide, Left/Right move, Enter name. Marks advance after 250 ms; last slide -> name.
- **Name**: boxed slides in report order, 10 columns, 4 visible rows, Up/Down/PgUp/PgDn/Home/End/wheel scroll, only rows
  near the viewport hold live slides. `caption` = new name, `caption2` = old name. Template chips are tape (`on` = active),
  Tab / Shift+Tab / click cycle `organizer.nameTemplate` (`folder` / `tonehue` / `keep`). Enter -> confirm.

## Verification
- qmllint (Qt6): clean apart from singleton/unqualified noise and the intentional `organizer.planRevision;` dependency touches.
- Reload log: clean (the views are not instantiated until Run B's root loads them).
- Smoke test with a throwaway Quickshell config (scratchpad, stub organizer, real Slide/Loupe/Tape/Service): all three views
  construct, keys drive them, header text, accept/flight, mark, undo, template cycling, go() calls all behave. It caught a
  FINAL-property clash (`top` on an Item), fixed. No overlay was opened, no screenshots taken.

## Needs / assumptions on other runs
- Run B: `organizer.inboxPaths()` must include boxed slides (Sort/Name filter on `boxOf`); `undoStack` must be a JS array
  (length is used); `setRejected` must leave `rejected[path]` false when it refuses; `boxCentre` returns window coordinates
  (converted with `mapFromItem(null, ...)`); the Loader must give `organizer` before or after construction (both handled);
  root key handler must be an ancestor of the view so keys propagate when a field closes (previous focus item is restored).
- Each view draws its own key hint row (bottom-left of the table). If Run B also draws one, delete the `HintRow` here.
- Name view shows at most what `newNameFor` returns; it calls it once per slide per plan/template change.
