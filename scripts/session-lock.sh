#!/usr/bin/env bash
# Locks the session: asks the running shell first, falls back to hyprlock.
#
# Every lock request that has to work without a live shell comes through here
# (the lock keybind, and later hypridle and the lid). The shell's own triggers
# lock directly and also start this, outside their cgroup, as a supervisor.
#
# Two lockers never hold the session together: Hyprland refuses a second lock
# while one is held (misc:allow_session_lock_restore is off), so whichever of
# the shell and hyprlock asks first wins and the other one backs out.
#
# Usage: session-lock.sh [reason]    reason: shortcut | idle | sleep | lid | ...

set -u

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell-lock"
# The shell's lock slide takes about a second before the compositor confirms.
INTERACTIVE_BUDGET_MS=3000
# Has to leave room for hyprlock inside logind's 5s InhibitDelayMaxSec.
IMMEDIATE_BUDGET_MS=2000
# How long a shell that cannot be reached at all is waited for. A config
# reload takes the IPC handler away for about half a second.
UNREACHABLE_GRACE_MS=1000
FALLBACK_ATTEMPTS=3
# Hyprland confirms an accepted lock within 5s even when no frame could be
# drawn (display already off).
LATE_CONFIRM_MS=6000

log() {
    printf 'session-lock: %s\n' "$*" >&2
    logger -t session-lock -- "$*" 2>/dev/null || true
}

# Compositor notification: the shell's own notification daemon may be down.
notify() {
    hyprctl notify 3 8000 0 "$1" >/dev/null 2>&1 || true
}

now_ms() {
    date +%s%3N
}

# Asks the shell to lock and prints its state: unlocked, locking, secure or
# unlocking. Anything else means it could not be reached. Only the output
# counts: `quickshell ipc call` exits 0 even when the target does not exist.
# A hung shell never answers, so the call is bounded.
shell_engage() {
    timeout 0.5 /usr/bin/quickshell ipc call lock engage "$1" 2>/dev/null
}

fallback_running() {
    pgrep -x -u "$(id -u)" hyprlock >/dev/null
}

# Returns once hyprlock exits: 0 after a successful unlock.
run_fallback() {
    /usr/bin/hyprlock --immediate-render --no-fade-in
}

main() {
    local reason="${1:-shortcut}"
    [[ "$reason" =~ ^[a-z-]{1,24}$ ]] || reason="external"

    mkdir -p "$RUNTIME_DIR" || exit 1
    chmod 700 "$RUNTIME_DIR"

    # One broker at a time. hyprlock inherits the descriptor, so the lock is
    # held for as long as the fallback is on screen.
    exec 9>"$RUNTIME_DIR/broker.lock"
    flock -n 9 || exit 0

    fallback_running && exit 0

    local budget="$IMMEDIATE_BUDGET_MS"
    if [[ "$reason" == "shortcut" || "$reason" == "power-menu" ]]; then
        budget="$INTERACTIVE_BUDGET_MS"
    fi

    local deadline=$(( $(now_ms) + budget ))
    local unreachable_since=0
    local state=""

    while :; do
        state="$(shell_engage "$reason")"
        case "$state" in
            secure)
                exit 0
                ;;
            unlocked|locking|unlocking)
                unreachable_since=0
                ;;
            *)
                (( unreachable_since )) || unreachable_since="$(now_ms)"
                (( $(now_ms) - unreachable_since >= UNREACHABLE_GRACE_MS )) && break
                ;;
        esac
        (( $(now_ms) >= deadline )) && break
        sleep 0.1
    done

    log "shell did not confirm the lock for '$reason' (last answer: ${state:-none}); starting hyprlock"

    local attempt
    for (( attempt = 1; attempt <= FALLBACK_ATTEMPTS; attempt++ )); do
        run_fallback && exit 0
        # hyprlock is refused while the shell holds the lock after all.
        state="$(shell_engage "$reason")"
        [[ "$state" == "secure" ]] && exit 0
        log "hyprlock exited with an error (attempt $attempt of $FALLBACK_ATTEMPTS)"
        sleep 0.3
    done

    # A shell still answering "locking" has most likely been granted the lock
    # (which is what refused hyprlock) and is only waiting for confirmation.
    deadline=$(( $(now_ms) + LATE_CONFIRM_MS ))
    while [[ "$state" == "locking" ]] && (( $(now_ms) < deadline )); do
        sleep 0.2
        state="$(shell_engage "$reason")"
        [[ "$state" == "secure" ]] && exit 0
    done

    log "neither the shell nor hyprlock locked the session"
    notify "Session lock failed: journalctl -t session-lock"
    exit 1
}

# Sourced by scripts/test_session_lock.sh, which replaces the functions above.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
