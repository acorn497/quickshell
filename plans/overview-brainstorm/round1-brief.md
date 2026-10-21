# Divergent brainstorm: what should the workspace overview BE?

You are brainstorming, not coding. Do NOT edit any file. Do not run hyprctl/quickshell.
Context to skim (read-only): `DESIGN_PERSONA.md` (house design principles), `plans/workspace-view-ux.md`,
`components/WorkspaceManager.qml` (today: a popup with a 5×2 grid of workspace cards with live window
previews, drag-drop of windows between cards, type-any-letter opens an app launcher; Hyprland, 10 workspaces,
laptop 16:10 with touchpad, Quickshell QML shell with a top CenterBar that expands into a control center).

## What the user already decided
- REJECTED as "meh": anything that is just a re-arrangement of 10 workspace cards (grid, filmstrip,
  cover-flow, stage + piles, window list/ledger, app-grouped columns, radial dial, treemap). The user wants
  the *role* of the overview rethought, not its layout.
- REJECTED: recency timeline of windows; audio mixer-console metaphor; tiling-tree layout editor.
- KEPT (do not re-propose these as-is; you MAY propose twists, combinations, or features that extend them):
  A Zoom Out — no panel; the real screen zooms out in place, neighbouring workspaces appear beside it.
  B Contexts — workspaces are named task contexts that can be parked (closed with layout saved) and restored.
  D Verb Line — command-first: `move code 4`, `open spotify 6`, `swap 1 3`, board previews the result live.
  G Bar Drop — no overlay; the top bar grows down into a thin strip with workspaces as app-icon rows.
- Already on the table (also don't repeat as-is): hold-to-peek quasi-modal, 2D workspace plane,
  inbox/triage tray for homeless windows, multi-select gather into a new context, per-workspace color
  identity, status board (build progress / now playing / unread), touchpad gesture-driven zoom.

## Your job
Stay fully in the persona described below. Generate **100 distinct ideas**. Aim wide: new roles for the
overview, new triggers, new interaction models, new metaphors, ambient/peripheral forms, things that make
the overview unnecessary, automation, social/temporal/physical angles, odd ones. Include at least 15 wild
ones you'd be slightly embarrassed by. Avoid near-duplicates of each other.

## Output (your final message only, nothing else)
A markdown table in **Korean** (UI-string examples inside ideas may stay English), columns:
`| # | 제목 | 오버뷰의 역할 (한 문장) | 핵심 상호작용 (한 문장) | 킵 연결 | 대담함 |`
- 제목: 2–5 words, English or Korean.
- 킵 연결: one of A/B/D/G/new — which kept concept it extends, or `new`.
- 대담함: 1 (safe) – 5 (wild).
Then one line: `페르소나 TOP 5: #a, #b, #c, #d, #e` with the persona's own favorites.
