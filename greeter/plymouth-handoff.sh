#!/usr/bin/env bash
# Keeps the Plymouth splash on screen until the greeter's compositor draws its first frame
# (the GDM handoff): greetd starts while Plymouth is still up, `plymouth deactivate` releases DRM
# master without clearing the screen, and Plymouth is told to quit with --retain-splash a few seconds
# later. The vendor unit orders greetd after plymouth-quit-wait (Plymouth must be gone first), and
# dependencies can't be removed in a drop-in, so this installs a full override of greetd.service.
# It also starts a render-node hold service to prevent the final close from triggering fbdev restore.
#
#   sudo ./plymouth-handoff.sh enable | disable | status
# Rescue if the screen stays frozen: Ctrl+Alt+F3, log in, `sudo <this script> disable`, reboot.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }

override=/etc/systemd/system/greetd.service
marker='# gaia-greeter: plymouth handoff override'
hold=/etc/systemd/system/gaia-drm-hold.service
hold_marker='# gaia-greeter: drm hold'

case "${1:-}" in
  enable)
    if [[ -f $override ]] && ! grep -qF "$marker" "$override"; then
      echo "$override exists and was not written by this script; refusing to overwrite." >&2
      exit 1
    fi
    if [[ -f $hold ]] && ! grep -qF "$hold_marker" "$hold"; then
      echo "$hold exists and was not written by this script; refusing to overwrite." >&2
      exit 1
    fi
    cat > "$hold" <<EOF
$hold_marker
[Unit]
Description=Keep the GPU open so a compositor exit doesn't trigger the console restore modeset
DefaultDependencies=no
After=systemd-udevd.service
Before=greetd.service
ConditionPathExists=/dev/dri/renderD128
# devtmpfs node: exists as soon as i915 loads; the by-path link would wait for udev.
# Opens the render node without taking DRM master.
# Keeping it open prevents the last-close fbdev restore modeset.

[Service]
Type=simple
ExecStart=/bin/sh -c 'exec /usr/bin/sleep infinity 3</dev/dri/renderD128'
EOF
    chmod 0644 "$hold"
    cat > "$override" <<EOF
$marker
# Based on /usr/lib/systemd/system/greetd.service (greetd 0.10.3); remove this file to go back to it.
[Unit]
Description=Greeter daemon
Wants=gaia-drm-hold.service
After=gaia-drm-hold.service
After=systemd-user-sessions.service plymouth-start.service
After=getty@tty1.service
Conflicts=getty@tty1.service
Conflicts=plymouth-quit.service
OnFailure=plymouth-quit.service

[Service]
Type=simple
# Stop drawing and hand DRM master over, but leave the last splash frame on screen.
ExecStartPre=-/usr/bin/plymouth display-message --text=gaia:handoff
ExecStartPre=-/usr/bin/sleep 0.3
ExecStartPre=-/usr/bin/plymouth deactivate
ExecStart=greetd
# After the greeter is up, set tty1's clear colour for greetd's next (user-session) repaint.
ExecStartPost=-/bin/sh -c '(sleep 5; /usr/bin/plymouth quit --retain-splash; printf "\\\\033]P0111111" >/dev/tty1) >/dev/null 2>&1 &'
IgnoreSIGPIPE=no
SendSIGHUP=yes
TimeoutStopSec=30s
KeyringMode=shared
Restart=always
RestartSec=1
StartLimitBurst=5
StartLimitInterval=30

[Install]
Alias=display-manager.service
EOF
    chmod 0644 "$override"
    systemctl daemon-reload
    # Point the display-manager alias at the override.
    if [[ $(systemctl is-enabled greetd.service 2>/dev/null || true) == enabled ]]; then
      systemctl reenable greetd.service
    fi
    ;;
  disable)
    systemctl stop gaia-drm-hold.service 2>/dev/null || true
    if [[ -f $hold ]]; then
      grep -qF "$hold_marker" "$hold" || { echo "$hold was not written by this script; leaving it." >&2; exit 1; }
      rm -f "$hold"
    fi
    if [[ -f $override ]]; then
      grep -qF "$marker" "$override" || { echo "$override was not written by this script; leaving it." >&2; exit 1; }
      rm -f "$override"
    fi
    systemctl daemon-reload
    if [[ ! -f $override ]]; then
      if [[ $(systemctl is-enabled greetd.service 2>/dev/null || true) == enabled ]]; then
        systemctl reenable greetd.service
      fi
    fi
    ;;
  status)
    ;;
  *) echo "Usage: $0 {enable|disable|status}" >&2; exit 2 ;;
esac

printf 'greetd unit: %s\n' "$(systemctl show -p FragmentPath --value greetd.service)"
printf 'gaia-drm-hold active: %s\n' "$(systemctl is-active gaia-drm-hold.service 2>/dev/null || true)"
printf 'display-manager -> %s\n' "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || echo none)"
cat <<'MSG'
If the screen stays frozen on the splash: Ctrl+Alt+F3, log in, run
`sudo ~/.config/quickshell/greeter/plymouth-handoff.sh disable`, then `reboot`.
MSG
