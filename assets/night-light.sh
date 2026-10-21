#!/usr/bin/env bash
# Night light via hyprsunset (hyprland-ctm-control): the colour matrix is
# applied at scanout, so screen shares and screenshots keep the original
# colours. Usage: night-light.sh on|off
# Ramps the temperature in small steps; a newer call takes over from wherever
# the previous ramp had got to (position is kept in $state).
set -u
neutral=6500 warm=4000 steps=${NIGHT_LIGHT_STEPS:-1} step_s=0.05
run=${XDG_RUNTIME_DIR:-/tmp}
state=$run/quickshell-nightlight-temp
pidfile=$run/quickshell-nightlight.pid

if [ -f "$pidfile" ]; then
    old=$(<"$pidfile")
    [ "$old" != "$$" ] && kill "$old" 2>/dev/null
fi
echo $$ >"$pidfile"

if ! pgrep -x hyprsunset >/dev/null; then
    [ "$1" = off ] && exit 0
    setsid hyprsunset -i >/dev/null 2>&1 &
    for _ in $(seq 40); do
        hyprctl hyprsunset temperature >/dev/null 2>&1 && break
        sleep 0.05
    done
    echo $neutral >"$state"
fi

from=$(<"$state" 2>/dev/null) || from=$neutral
case $from in '' | *[!0-9]*) from=$neutral ;; esac
[ "$1" = on ] && to=$warm || to=$neutral

# An idle desktop presents no frames (debug:vfr), and the display CTM is only
# committed with a frame - so without this the new matrix, and Hyprland's own
# fade towards it, waits for the next repaint (a cursor move). VFR is off for
# the length of the fade and restored to its default (on) afterwards.
# Damage tracking goes off too: a CTM-only commit carries no plane damage, and
# on this Intel eDP panel (PSR) the regions that were not repainted kept the old
# colours until something drew over them. Full-output frames repaint everything.
# Restored to its default, 2.
vfr() { hyprctl eval "hl.config({ debug = { vfr = $1, damage_tracking = $2 } })" >/dev/null 2>&1; }
vfr false 0

for i in $(seq $steps); do
    t=$(awk -v f="$from" -v t="$to" -v i="$i" -v n="$steps" \
        'BEGIN { x = i / n; s = x * x * (3 - 2 * x); printf "%d", f + (t - f) * s }')
    hyprctl hyprsunset temperature "$t" >/dev/null 2>&1
    echo "$t" >"$state"
    sleep $step_s
done

sleep "${NIGHT_LIGHT_SETTLE:-1.2}"

if [ "$1" = off ]; then
    hyprctl hyprsunset identity >/dev/null 2>&1
    echo $neutral >"$state"
fi
sleep 0.3
vfr true 2
