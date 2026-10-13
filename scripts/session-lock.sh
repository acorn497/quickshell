#!/usr/bin/env bash
# Locks the session: asks the running shell first, falls back to hyprlock.
#
# Every lock request that has to work without a live shell comes through here
# (the lock keybind, and later hypridle and the lid). The shell's own triggers
# lock directly and also start this, outside their cgroup, as a supervisor.
#
# With misc:allow_session_lock_restore on (needed so a locker that died can
# be replaced), Hyprland lets any client replace the lock, alive or not, and
# tells neither side. Keeping the shell and hyprlock apart is therefore done
# here: the shell is killed before hyprlock starts, and the fallback file
# keeps a restarted shell from locking on top of it.
#
# State shared with components/LockScreen.qml, under $XDG_RUNTIME_DIR:
#   intent    this compositor's instance signature while a lock is wanted or
#             held; emptied on an authenticated unlock
#   fallback  this script's pid while hyprlock is up
# Both are emptied, never removed: the shell reads them through FileView,
# which keeps returning the old contents of a file that was deleted.
#
# The shell cannot tell when its lock has been replaced by another client and
# released (hyprlock started by hand while the shell was locked): it goes on
# answering "secure" on an open session. hypridle therefore stamps the
# compositor's own lock notifications here, and a "secure" that they
# contradict gets the shell killed and locked again from the intent file.
#
# Usage: session-lock.sh [reason]    reason: shortcut | idle | sleep | lid | ...
#        session-lock.sh recover     run when the shell stops: restores the
#                                    lock if one was wanted
#        session-lock.sh compositor-locked | compositor-unlocked
#                                    hypridle's on_lock_cmd / on_unlock_cmd

set -u

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell-lock"
INTENT_FILE="$RUNTIME_DIR/intent"
FALLBACK_FILE="$RUNTIME_DIR/fallback"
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
# A stopped shell is back about 2s later (RestartSec plus loading the config).
RECOVER_BUDGET_MS=5000
# hypridle's stamp trails the lock by the time it takes to spawn a command.
STAMP_LAG_MS=1000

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

instance_signature() {
    printf '%s' "${HYPRLAND_INSTANCE_SIGNATURE:-unknown}"
}

# A lock was asked for under this compositor instance and not released.
intent_pending() {
    [[ -s "$INTENT_FILE" && "$(cat "$INTENT_FILE" 2>/dev/null)" == "$(instance_signature)" ]]
}

compositor_alive() {
    hyprctl -j version >/dev/null 2>&1
}

idle_daemon_running() {
    pgrep -x -u "$(id -u)" hypridle >/dev/null
}

# True when hypridle's record says the compositor's last word was "unlocked".
# No record, or no hypridle to keep it current, contradicts nothing.
compositor_unlocked() {
    idle_daemon_running || return 1
    local locked unlocked
    locked="$(cat "$RUNTIME_DIR/compositor-locked-at" 2>/dev/null)"
    unlocked="$(cat "$RUNTIME_DIR/compositor-unlocked-at" 2>/dev/null)"
    [[ "$locked" =~ ^[0-9]+$ && "$unlocked" =~ ^[0-9]+$ ]] && (( unlocked > locked ))
}

restore_enabled() {
    hyprctl -j getoption misc:allow_session_lock_restore 2>/dev/null | grep -q '"bool": true'
}

# Takes the shell and its forked PAM children down and gives the compositor a
# moment to drop their lock: hyprlock asking while a lock is still pending
# would be ignored without an answer. systemd restarts the shell, which then
# finds the fallback file and stays out of the way.
kill_shell() {
    pkill -KILL -x -u "$(id -u)" quickshell || return 0
    local i
    for (( i = 0; i < 10; i++ )); do
        pgrep -x -u "$(id -u)" quickshell >/dev/null || break
        sleep 0.05
    done
    sleep 0.2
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

    if [[ "$reason" == "compositor-locked" || "$reason" == "compositor-unlocked" ]]; then
        date +%s%N > "$RUNTIME_DIR/$reason-at"
        exit 0
    fi

    # One broker at a time. hyprlock inherits the descriptor, so the lock is
    # held for as long as the fallback is on screen.
    exec 9>"$RUNTIME_DIR/broker.lock"
    flock -n 9 || exit 0

    # Holding the broker lock means no other broker is alive: a fallback file
    # that still has a pid in it is left over, unless hyprlock was started by
    # hand, in which case the shell has to stay out of its way too.
    if fallback_running; then
        printf 'external\n' > "$FALLBACK_FILE"
        exit 0
    fi
    : > "$FALLBACK_FILE"

    local budget="$IMMEDIATE_BUDGET_MS"
    local grace="$UNREACHABLE_GRACE_MS"
    if [[ "$reason" == "shortcut" || "$reason" == "power-menu" ]]; then
        budget="$INTERACTIVE_BUDGET_MS"
    fi

    local recovering=0
    if [[ "$reason" == "recover" ]]; then
        # The shell stopped. That only matters while a lock is wanted, and
        # not at all when the compositor itself is going away.
        intent_pending || exit 0
        compositor_alive || exit 0
        recovering=1
        reason="restore"
        budget="$RECOVER_BUDGET_MS"
        grace="$RECOVER_BUDGET_MS"
    else
        instance_signature > "$INTENT_FILE"
    fi

    local deadline=$(( $(now_ms) + budget ))
    local unreachable_since=0
    local contradicted_since=0
    local state=""

    while :; do
        # Unlocked by another locker while this was waiting for the shell.
        if (( recovering )) && ! intent_pending; then
            exit 0
        fi
        state="$(shell_engage "$reason")"
        case "$state" in
            secure)
                # Only replacing a lock can leave the shell holding a dead one.
                if ! restore_enabled || ! compositor_unlocked; then
                    exit 0
                fi
                (( contradicted_since )) || contradicted_since="$(now_ms)"
                if (( $(now_ms) - contradicted_since >= STAMP_LAG_MS )); then
                    log "shell reports a lock the compositor has released; restarting it"
                    kill_shell
                    contradicted_since=0
                    grace="$RECOVER_BUDGET_MS"
                    deadline=$(( $(now_ms) + RECOVER_BUDGET_MS ))
                fi
                ;;
            unlocked|locking|unlocking)
                unreachable_since=0
                ;;
            *)
                (( unreachable_since )) || unreachable_since="$(now_ms)"
                (( $(now_ms) - unreachable_since >= grace )) && break
                ;;
        esac
        (( $(now_ms) >= deadline )) && break
        sleep 0.1
    done

    log "shell did not confirm the lock for '$reason' (last answer: ${state:-none}); starting hyprlock"

    printf '%s\n' "$$" > "$FALLBACK_FILE"
    trap ': > "$FALLBACK_FILE"' EXIT

    # Without lock restore the compositor itself refuses a second lock, and a
    # killed shell's lock could not be replaced by anything.
    if restore_enabled; then
        kill_shell
    fi

    local attempt
    for (( attempt = 1; attempt <= FALLBACK_ATTEMPTS; attempt++ )); do
        if run_fallback; then
            : > "$INTENT_FILE"
            exit 0
        fi
        # hyprlock is refused while the shell holds the lock after all.
        state="$(shell_engage "$reason")"
        [[ "$state" == "secure" ]] && exit 0
        log "hyprlock exited with an error (attempt $attempt of $FALLBACK_ATTEMPTS)"
        sleep 0.3
    done

    # hyprlock is no use. Let the shell lock again: one that is restarting
    # picks the intent up by itself, one that was refused only needs the
    # compositor's confirmation.
    : > "$FALLBACK_FILE"
    deadline=$(( $(now_ms) + LATE_CONFIRM_MS ))
    while (( $(now_ms) < deadline )); do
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
