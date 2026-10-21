# Supplementary brainstorm: deepen ONLY "A Zoom Out" and "G Bar Drop"

You are brainstorming, not coding. Do NOT edit any file. Do not run hyprctl/quickshell.
Skim (read-only): `DESIGN_PERSONA.md`, `components/CenterBar.qml` (the top bar that already expands into a
control center), `components/WorkspaceManager.qml` (today's overview popup).
Environment: Hyprland, 10 workspaces, 16:10 laptop with touchpad, Quickshell QML, blur behind translucent
glass, wallpaper-sampled accent colour.

## The two concepts to deepen
- **A Zoom Out**: there is no overview panel. The real screen zooms out in place (camera move); neighbouring
  workspaces appear beside it at true proportions; zooming back in lands you somewhere.
- **G Bar Drop**: there is no overlay. The top bar grows downward into a thin strip; workspaces become rows of
  app icons; quick glance and switch, same grammar as the bar's control center.

## Hard bans (a previous round drifted here — do not)
- Task contexts, sessions, saving/restoring/parking layouts, naming workspaces, archives, history (that is
  concept B; it is already covered).
- Productivity coaching, focus/attention scoring, mood, schedules, life advice, health, notifications policy.
- Re-arranging cards in a separate overview panel (grid, filmstrip, dial, treemap, list).
- Repeating as-is: hold-to-peek, 2D workspace plane, gesture-driven zoom. (Twists on them are fine.)

## Every idea must be a concrete thing ON SCREEN
Say what is drawn, where, how it's triggered, and what the hands do. Think: zoom levels and what appears at
each, transitions, what happens at the edges, how windows are grabbed/moved/thrown, how empty workspaces
look, how the bar strip shows identity/badges/urgency/audio, keyboard vs touchpad vs mouse, multi-monitor,
what happens when you type, how A and G could hand off to each other.

## Output (final message only), in Korean
Table 1 — 30 ideas, exactly 15 for A and 15 for G:
`| # | 대상(A/G) | 제목 | 화면에 무엇이 보이나 (한 문장) | 손이 하는 일 (한 문장) | 구현 난이도 S/M/L |`
Table 2 — 10 wild ideas, 5 for A and 5 for G, same columns (these may break conventions).
Then: `페르소나 TOP 3: #.., #.., #..`
