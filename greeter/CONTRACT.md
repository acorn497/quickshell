# gaia-greeter — shared contract (both implementation runs read this)

A greetd greeter for this machine, built in Quickshell, matching the boot splash and the desktop splash.
Boot chain after this ships: systemd-boot → Plymouth "gaia" → **greetd → Hyprland (greeter config) →
Quickshell greeter** → user's Hyprland session (`start-hyprland`) → Quickshell login splash.

Two runs work in parallel in `~/.config/quickshell/greeter/`, split by file ownership:
- **UI run** owns: `shell.qml`, `GreeterScreen.qml`, `GreeterBackend.qml`, `assets/` (icons, grain).
- **System run** owns: `hyprland-greeter.lua`, `sync-state.sh`, `systemd/` (user units), `install.sh`,
  `switch.sh`, `uninstall.sh`, `README.md`.
Neither run edits the other's files, nor anything outside `greeter/` (never the main shell, never
`~/.config/hypr`). Both may read anything.

## Paths (fixed — both sides depend on them)
- Installed greeter (copy of this dir, root-owned, world-readable): `/usr/share/gaia-greeter/`
- Greeter compositor config: `/usr/share/gaia-greeter/hyprland-greeter.lua`
- Greeter launch inside that compositor: `quickshell -p /usr/share/gaia-greeter`
- Shared state written by the user session, read by the greeter: `/var/lib/gaia-greeter/` (dir owned by the
  user, mode 0755) containing:
  - `state.json`: `{"user": "hyprhyunwoo", "accent": "#62d3f9", "wallpaper": "wallpaper.jpg",
    "source": "/usr/share/wallpapers/…png", "updated": 1792340000}` — `accent` always a `#rrggbb`;
    `wallpaper` is a file name in that dir, or `""` if none.
  - `wallpaper.jpg`: the user's current wallpaper, 1920x1080 cover crop, JPEG q85.
- Greeter log (written by the compositor wrapper): `$XDG_RUNTIME_DIR/gaia-greeter.log`
- Layer namespace of the greeter windows: `gaia-greeter`

## Behaviour contract
- Session command the greeter launches on success: the `Exec=` of the chosen
  `/usr/share/wayland-sessions/*.desktop` (default: the one named "Hyprland", Exec `/usr/bin/start-hyprland`),
  split on spaces, via `Greetd.launch(command, [], true)` — quickshell quits after launching; the compositor
  wrapper then exits Hyprland so greetd can start the session.
- Demo mode: env `GAIA_GREETER_DEMO=1` — fake auth (password "fail" = wrong, anything else = success),
  no power actions, Esc in idle quits, hard auto-quit after 90 s. Used to preview inside a normal session:
  `GAIA_GREETER_DEMO=1 quickshell -p ~/.config/quickshell/greeter`.
- faillock: 3 wrong attempts lock the account for 10 minutes (system-login → pam_faillock).
- UI text English only.
