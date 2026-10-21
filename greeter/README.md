# Gaia Greeter

Gaia Greeter is a Quickshell login screen launched by greetd inside a minimal Hyprland compositor. It reads a shared wallpaper and accent state produced by the desktop user's session.

## Install and switch

```sh
sudo pacman -S greetd
sudo ./install.sh
GAIA_GREETER_DEMO=1 quickshell -p ~/.config/quickshell/greeter
sudo ./switch.sh greetd
reboot
```

`install.sh` prepares the greeter and verifies its Hyprland configuration. It does not change the active display manager. Switching takes effect on the next boot.

If the login screen fails: press Ctrl+Alt+F3, log in, run `sudo ~/.config/quickshell/greeter/switch.sh sddm`, then `reboot`.

## Preview before install

Create a temporary state directory, fill it from your current desktop settings, then launch the greeter in demo mode:

```sh
state_dir=$(mktemp -d)
GAIA_GREETER_STATE_DIR="$state_dir" ~/.config/quickshell/greeter/sync-state.sh
GAIA_GREETER_DEMO=1 GAIA_GREETER_STATE_DIR="$state_dir" quickshell -p ~/.config/quickshell/greeter
```

Press Esc on the empty password field to quit. Enter `fail` to simulate a wrong password. The preview quits automatically after 90 seconds.

## Logs

Use `journalctl -u greetd` for greetd. The compositor writes `/run/user/<greeter uid>/gaia-greeter.log` (the greeter user's `$XDG_RUNTIME_DIR`).

## Keep-bpc shim

The optional `libkeepbpc.so` shim leaves the connector's `max bpc` property unchanged. Aquamarine's write can trigger a full display modeset; see [aquamarine issue #423](https://github.com/hyprwm/aquamarine/issues/423). To disable it from a TTY, run `sudo rm /usr/local/lib/gaia-greeter/libkeepbpc.so`. The next login or boot runs without the shim.

The Plymouth handoff script also installs `gaia-drm-hold.service`; `sudo ./plymouth-handoff.sh disable` removes both handoff units.

## Handoff plugin

The optional `gaia-handoff.so` plugin cancels Hyprland's startup zoom on greeter monitors and redirects `wall0.png` to the Plymouth logo handoff image. A pacman hook rebuilds it automatically after `hyprland`, `aquamarine`, `hyprutils`, `hyprgraphics`, or `hyprlang` updates; output appears in the pacman log. For a manual rebuild, run `sudo ./install.sh`. To disable it, run `sudo rm /usr/local/lib/gaia-greeter/gaia-handoff.so`; the greeter config then keeps the logo off.

## Uninstall

Run `sudo ./uninstall.sh`. It switches back to SDDM, restores the original greetd config and PAM file when backups exist, removes the user units, and deletes the installed greeter and shared state.
