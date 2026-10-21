#!/usr/bin/env bash
# Selects the hypridle timeout without restarting hypridle.
#
# hypridle has one listener for every timeout offered by Settings. This small
# broker lets only the listener matching the persistent shell choice lock the
# session. Invalid or unavailable choices fall back to 300s so idle locking
# stays enabled even when the state file or a listener is missing.
#
# Usage: idle-lock.sh fire <seconds>    hypridle's on-timeout for that listener
#        idle-lock.sh set <seconds|off>  record the wanted timeout
#        idle-lock.sh get                print the effective timeout

set -u

STATE_FILE="${IDLE_LOCK_STATE_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/idle-lock}"
HYPRIDLE_CONF="${IDLE_LOCK_HYPRIDLE_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf}"
BROKER="${IDLE_LOCK_BROKER:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/session-lock.sh}"
DEFAULT_TIMEOUT=300

usage() {
    printf 'Usage: idle-lock.sh fire <seconds> | set <seconds|off> | get\n' >&2
}

has_listener() {
    local seconds="$1"
    [[ -r "$HYPRIDLE_CONF" ]] || return 1
    grep -Eq "^[[:space:]]*timeout[[:space:]]*=[[:space:]]*${seconds}[[:space:]]*$" "$HYPRIDLE_CONF"
}

effective() {
    local value=""
    if [[ -r "$STATE_FILE" ]]; then
        IFS= read -r value < "$STATE_FILE" || true
    fi
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    if [[ "$value" == off ]]; then
        printf 'off\n'
    elif [[ "$value" =~ ^[1-9][0-9]{0,5}$ ]] && has_listener "$value"; then
        printf '%s\n' "$value"
    else
        printf '%s\n' "$DEFAULT_TIMEOUT"
    fi
}

set_value() {
    local value="$1" directory temp
    if [[ "$value" != off && ! "$value" =~ ^[1-9][0-9]{0,5}$ ]]; then
        usage
        return 2
    fi
    directory="$(dirname "$STATE_FILE")"
    temp="$STATE_FILE.tmp.$$"
    if ! mkdir -p "$directory" || ! printf '%s\n' "$value" > "$temp" || ! mv -f "$temp" "$STATE_FILE"; then
        rm -f "$temp"
        return 1
    fi
}

case "${1:-}" in
    fire)
        if [[ $# -ne 2 || ! "$2" =~ ^[1-9][0-9]{0,5}$ ]]; then
            usage
            exit 2
        fi
        [[ "$(effective)" == "$2" ]] || exit 0
        exec "$BROKER" idle
        ;;
    set)
        if [[ $# -ne 2 ]]; then
            usage
            exit 2
        fi
        set_value "$2"
        ;;
    get)
        if [[ $# -ne 1 ]]; then
            usage
            exit 2
        fi
        effective
        ;;
    *)
        usage
        exit 2
        ;;
esac
