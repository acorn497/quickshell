#!/usr/bin/env bash
# Exercises idle-lock.sh with a fake hypridle config and a recording broker.
# Run: scripts/test_idle_lock.sh

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

IDLE_LOCK_STATE_FILE="$work/state/idle-lock"
IDLE_LOCK_HYPRIDLE_CONF="$work/hypridle.conf"
IDLE_LOCK_BROKER="$work/broker.sh"
export IDLE_LOCK_STATE_FILE IDLE_LOCK_HYPRIDLE_CONF IDLE_LOCK_BROKER
if [[ -z "$IDLE_LOCK_STATE_FILE" || -z "$IDLE_LOCK_HYPRIDLE_CONF" || -z "$IDLE_LOCK_BROKER" ]]; then
    printf 'test_idle_lock: required throwaway path override is empty\n' >&2
    exit 1
fi

cat > "$IDLE_LOCK_BROKER" <<'BROKER'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$IDLE_LOCK_CALLS"
BROKER
chmod +x "$IDLE_LOCK_BROKER"
export IDLE_LOCK_CALLS="$work/calls"
: > "$IDLE_LOCK_CALLS"
write_conf() {
    cat > "$IDLE_LOCK_HYPRIDLE_CONF" <<'CONF'
listener {
    timeout = 60
    on-timeout = idle-lock.sh fire 60
}

listener {
    timeout = 300
    on-timeout = idle-lock.sh fire 300
}

listener {
    timeout = 600
    on-timeout = idle-lock.sh fire 600
}
CONF
}
write_conf

failures=0
ok() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }
clear_calls() { : > "$IDLE_LOCK_CALLS"; }
fire() { "$here/idle-lock.sh" fire "$@"; }
calls_are_one_idle() { [[ "$(cat "$IDLE_LOCK_CALLS")" == idle ]]; }
calls_are_empty() { [[ ! -s "$IDLE_LOCK_CALLS" ]]; }
get_is() { [[ "$("$here/idle-lock.sh" get)" == "$1" ]]; }

case1() {
    rm -f "$IDLE_LOCK_STATE_FILE"; clear_calls
    fire 300 && calls_are_one_idle || return 1
    clear_calls; fire 60 && calls_are_empty || return 1
    get_is 300
}
case2() {
    "$here/idle-lock.sh" set 600 || return 1; clear_calls
    fire 600 && calls_are_one_idle || return 1
    clear_calls; fire 300 && calls_are_empty || return 1
    fire 60 && calls_are_empty || return 1
    get_is 600
}
case3() {
    "$here/idle-lock.sh" set off || return 1; clear_calls
    fire 60 && calls_are_empty || return 1
    fire 300 && calls_are_empty || return 1
    fire 600 && calls_are_empty || return 1
    get_is off
}
case4() {
    "$here/idle-lock.sh" set 900 || return 1; clear_calls
    fire 300 && calls_are_one_idle || return 1
    clear_calls; fire 900 && calls_are_empty || return 1
    get_is 300
}
case5() {
    printf 'banana\n' > "$IDLE_LOCK_STATE_FILE"; clear_calls
    fire 300 && calls_are_one_idle || return 1
    get_is 300
}
case6() {
    : > "$IDLE_LOCK_STATE_FILE"; clear_calls
    fire 300 && calls_are_one_idle
}
case7() {
    printf '600   \n' > "$IDLE_LOCK_STATE_FILE"; clear_calls
    fire 600 && calls_are_one_idle
}
case8() {
    printf '600\n' > "$IDLE_LOCK_STATE_FILE"
    IDLE_LOCK_HYPRIDLE_CONF="$work/missing.conf"; export IDLE_LOCK_HYPRIDLE_CONF
    clear_calls; fire 300 && calls_are_one_idle || return 1
    clear_calls; fire 600 && calls_are_empty || return 1
    IDLE_LOCK_HYPRIDLE_CONF="$work/hypridle.conf"; export IDLE_LOCK_HYPRIDLE_CONF
}
case9() {
    local before value status
    printf '600\n' > "$IDLE_LOCK_STATE_FILE"
    before="$(cat "$IDLE_LOCK_STATE_FILE")"
    for value in 0 -5 5m '' OFF; do
        "$here/idle-lock.sh" set "$value" >/dev/null 2>&1
        status=$?
        [[ $status -eq 2 && "$(cat "$IDLE_LOCK_STATE_FILE")" == "$before" ]] || return 1
    done
}
case10() {
    clear_calls
    "$here/idle-lock.sh" fire abc >/dev/null 2>&1
    local status=$?
    [[ $status -eq 2 ]] || return 1
    "$here/idle-lock.sh" fire >/dev/null 2>&1
    status=$?
    [[ $status -eq 2 ]] && calls_are_empty
}
case11() {
    "$here/idle-lock.sh" set 60 || return 1
    printf '60\n' > "$work/expected-state"
    cmp -s "$IDLE_LOCK_STATE_FILE" "$work/expected-state" || return 1
    [[ -z "$(find "$(dirname "$IDLE_LOCK_STATE_FILE")" -maxdepth 1 -name '*.tmp.*' -print -quit)" ]]
}
run_case() {
    local name="$1" function="$2"
    if "$function"; then ok "$name"; else fail "$name" 'expectations did not match'; fi
}

run_case 'default state falls back to 300' case1
run_case 'selected 600 listener only' case2
run_case 'off disables all listeners' case3
run_case 'unsupported setting falls back to 300' case4
run_case 'garbled state falls back to 300' case5
run_case 'empty state falls back to 300' case6
run_case 'whitespace around state is stripped' case7
run_case 'missing config falls back to 300' case8
run_case 'invalid set values preserve state' case9
run_case 'invalid fire values do not call broker' case10
run_case 'set is atomic and leaves no temp file' case11

exit "$(( failures > 0 ))"
