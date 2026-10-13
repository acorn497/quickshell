#!/usr/bin/env bash
# Emergency restart of the quickshell daemon.
#
# Bound in ~/.config/hypr/configuration/emergency.lua, so Hyprland runs it and
# it works with the shell dead, hung or crash-looping. Launcher-started apps
# share the unit's cgroup and survive only because quickshell.service sets
# KillMode=process.

set -u

readonly UNIT="quickshell.service"

# Compositor notification: the shell's own notification daemon may be down.
notify() {
    hyprctl notify "$1" "$2" 0 "$3" >/dev/null 2>&1 || true
}

# A held key or a second press must not stack restarts.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/quickshell-emergency-restart.lock"
flock -n 9 || exit 0

notify 1 1500 "Restarting Quickshell..."

unit_cgroup="$(systemctl --user show "$UNIT" -p ControlGroup --value 2>/dev/null)"
main_pid="$(systemctl --user show "$UNIT" -p MainPID --value 2>/dev/null)"

# Process{} helpers are direct children of the shell; launcher apps are
# detached. Record the helpers now: a SIGKILLed shell cannot reap them and
# KillMode=process leaves them running.
helpers=()
if [[ "$main_pid" =~ ^[0-9]+$ ]] && (( main_pid > 1 )); then
    mapfile -t helpers < <(pgrep -P "$main_pid")
fi

# start-limit-hit from a crash loop would refuse the start below.
systemctl --user reset-failed "$UNIT" 2>/dev/null
# SIGTERM, then SIGKILL after the unit's TimeoutStopSec.
systemctl --user stop "$UNIT"

# The overview is drawn by the qscamera compositor plugin; with the shell gone
# nothing closes its camera and the screen stays in the zoomed-out view.
hyprctl eval 'if hl.plugin and hl.plugin.qscamera then hl.plugin.qscamera.close() end' >/dev/null 2>&1 || true

# The cgroup check guards against a recycled PID.
for pid in "${helpers[@]}"; do
    if [[ -n "$unit_cgroup" ]] && grep -qsF "$unit_cgroup" "/proc/$pid/cgroup"; then
        kill -KILL "$pid" 2>/dev/null
    fi
done

# The unit is stopped, so any quickshell left was started by hand outside it
# and would draw a second copy of every surface.
pkill -KILL -x -u "$(id -u)" quickshell

# Type=exec returns as soon as the binary runs; give a config that fails to
# load a moment to exit before reporting success.
if systemctl --user start "$UNIT" && sleep 1 && systemctl --user is-active --quiet "$UNIT"; then
    notify 5 2500 "Quickshell restarted"
else
    notify 3 8000 "Quickshell failed to start: journalctl --user -u $UNIT"
fi
