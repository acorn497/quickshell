#!/usr/bin/env bash
# Exercises quickshell-launch.sh with fake compositor, logind, and exec commands.
# Run: scripts/test_quickshell_launch.sh

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/proc/101" "$work/proc/102" "$work/runtime"
printf '3\n' > "$work/proc/101/sessionid"
printf '4\n' > "$work/proc/102/sessionid"

cat > "$work/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
[[ -f "$FIXTURE_JSON" ]] || exit 1
cat "$FIXTURE_JSON"
STUB
cat > "$work/bin/loginctl" <<'STUB'
#!/usr/bin/env bash
session="$2"; property="$4"
case "$session:$property" in
    3:Active) printf '%s\n' "${SESSION3_ACTIVE:-yes}" ;;
    3:Type) printf '%s\n' "${SESSION3_TYPE:-wayland}" ;;
    4:Active) printf '%s\n' "${SESSION4_ACTIVE:-no}" ;;
    4:Type) printf '%s\n' "${SESSION4_TYPE:-tty}" ;;
    *) exit 1 ;;
esac
STUB
cat > "$work/bin/ps" <<'STUB'
#!/usr/bin/env bash
case "${*: -1}" in
    101) printf '/usr/bin/Xwayland :0 -rootless\n' ;;
    102) printf '/usr/bin/Xwayland :1 -rootless\n' ;;
esac
STUB
cat > "$work/bin/update" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$UPDATE_LOG"
STUB
cat > "$work/bin/exec" <<'STUB'
#!/usr/bin/env bash
{
    printf 'WAYLAND_DISPLAY=%s\n' "${WAYLAND_DISPLAY-}"
    printf 'HYPRLAND_INSTANCE_SIGNATURE=%s\n' "${HYPRLAND_INSTANCE_SIGNATURE-}"
    printf 'DISPLAY=%s\n' "${DISPLAY-}"
    printf 'ARGS='
    printf '<%s>' "$@"
    printf '\n'
} > "$EXEC_OUTPUT"
STUB
chmod +x "$work/bin/"*
export QS_LAUNCH_HYPRCTL="$work/bin/hyprctl" QS_LAUNCH_LOGINCTL="$work/bin/loginctl"
export QS_LAUNCH_ENV_UPDATE="$work/bin/update" QS_LAUNCH_PS="$work/bin/ps"
export QS_LAUNCH_PROC_ROOT="$work/proc" QS_LAUNCH_EXEC="$work/bin/exec"
export XDG_RUNTIME_DIR="$work/runtime" FIXTURE_JSON="$work/instances.json"
export UPDATE_LOG="$work/update.log" EXEC_OUTPUT="$work/exec.out"
failures=0
ok() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }
clear_output() { : > "$UPDATE_LOG"; rm -f "$EXEC_OUTPUT"; }
run() { bash "$here/quickshell-launch.sh" "$@" >/dev/null 2>"$work/stderr"; }
make_socket() { [[ -e "$XDG_RUNTIME_DIR/$1" ]] || ln -s "${SOCKET_SOURCE:-/run/user/$(id -u)/wayland-1}" "$XDG_RUNTIME_DIR/$1"; }
one_instance() { printf '[{"instance":"sig-one","time":10,"pid":101,"wl_socket":"wayland-1"}]\n' > "$FIXTURE_JSON"; }

case1() {
    make_socket wayland-1; one_instance; clear_output
    WAYLAND_DISPLAY=wayland-2 HYPRLAND_INSTANCE_SIGNATURE= DISPLAY= run --no-duplicate || return 1
    grep -qx 'WAYLAND_DISPLAY=wayland-1' "$EXEC_OUTPUT" && grep -qx 'HYPRLAND_INSTANCE_SIGNATURE=sig-one' "$EXEC_OUTPUT" && grep -qx 'DISPLAY=:0' "$EXEC_OUTPUT" && grep -qx -- '--systemd WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DISPLAY' "$UPDATE_LOG"
}
case2() {
    clear_output
    WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=sig-one DISPLAY=:0 run || return 1
    [[ ! -s "$UPDATE_LOG" ]] && grep -qx 'DISPLAY=:0' "$EXEC_OUTPUT"
}
case3() {
    make_socket wayland-2
    printf '[{"instance":"sig-one","time":10,"pid":101,"wl_socket":"wayland-1"},{"instance":"sig-two","time":20,"pid":102,"wl_socket":"wayland-2"}]\n' > "$FIXTURE_JSON"
    SESSION3_ACTIVE=no SESSION4_ACTIVE=yes SESSION4_TYPE=wayland clear_output
    SESSION3_ACTIVE=no SESSION4_ACTIVE=yes SESSION4_TYPE=wayland WAYLAND_DISPLAY=old HYPRLAND_INSTANCE_SIGNATURE= DISPLAY= run || return 1
    grep -qx 'WAYLAND_DISPLAY=wayland-2' "$EXEC_OUTPUT" && grep -qx 'HYPRLAND_INSTANCE_SIGNATURE=sig-two' "$EXEC_OUTPUT"
}
case4() {
    printf '[]\n' > "$FIXTURE_JSON"; clear_output
    WAYLAND_DISPLAY=wayland-9 HYPRLAND_INSTANCE_SIGNATURE= DISPLAY=:9 run || return 1
    [[ ! -s "$UPDATE_LOG" ]] && grep -qx 'WAYLAND_DISPLAY=wayland-9' "$EXEC_OUTPUT" && grep -qx 'DISPLAY=:9' "$EXEC_OUTPUT"
}
case4b() {
    printf 'not json\n' > "$FIXTURE_JSON"
    # A failing hyprctl is also a safe fallthrough.
    cat > "$work/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
    chmod +x "$work/bin/hyprctl"; clear_output
    WAYLAND_DISPLAY=wayland-8 HYPRLAND_INSTANCE_SIGNATURE= DISPLAY=:8 run || return 1
    [[ ! -s "$UPDATE_LOG" ]] && grep -qx 'WAYLAND_DISPLAY=wayland-8' "$EXEC_OUTPUT"
    cat > "$work/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
cat "$FIXTURE_JSON"
STUB
    chmod +x "$work/bin/hyprctl"
}
case5() {
    rm -f "$XDG_RUNTIME_DIR/wayland-1"; one_instance; clear_output
    WAYLAND_DISPLAY=wayland-9 HYPRLAND_INSTANCE_SIGNATURE= DISPLAY=:9 run || return 1
    [[ ! -s "$UPDATE_LOG" ]] && grep -qx 'WAYLAND_DISPLAY=wayland-9' "$EXEC_OUTPUT"
}
case6() {
    make_socket wayland-1; one_instance; clear_output
    WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=sig-one DISPLAY=:0 run --no-duplicate || return 1
    grep -qx 'ARGS=<--no-duplicate>' "$EXEC_OUTPUT"
}
run_case() { if "$2"; then ok "$1"; else fail "$1" 'expectations did not match'; fi; }
run_case 'stale environment repaired and propagated' case1
run_case 'correct environment skips update' case2
run_case 'active instance selected' case3
run_case 'empty instance list falls through' case4
run_case 'hyprctl failure falls through' case4b
run_case 'missing socket falls through' case5
run_case 'arguments reach exec target' case6
exit "$(( failures > 0 ))"
