#!/usr/bin/env bash
# Branch tests for session-lock.sh with the shell, hyprlock and the compositor
# replaced by stubs. Locks nothing. Run: scripts/test_session_lock.sh

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0
CASE_ARGS=(idle)
# Name of a function run after the case, in this shell, with $dir and $rt (the
# broker's runtime directory) set. It fails the case by returning non-zero.
# $rt is not called "state": main() has a local of that name, which the stubs
# it calls would see instead.
CHECK=""

# run_case <name> <expected exit> <expected fallback runs> <expected engage reason> <setup...>
# An expected reason of "-" means the shell must not have been asked at all.
# The setup commands run inside the case's subshell after the broker is
# sourced, so they can redefine its functions.
run_case() {
    local name="$1" want_exit="$2" want_fallbacks="$3" want_reason="$4"
    shift 4
    local dir="$work/$name"
    local rt="$dir/quickshell-lock"
    mkdir -p "$rt"
    : > "$dir/engages"
    : > "$dir/fallbacks"
    : > "$dir/kills"

    (
        export XDG_RUNTIME_DIR="$dir"
        export HYPRLAND_INSTANCE_SIGNATURE="test-sig"
        # shellcheck source=session-lock.sh
        source "$here/session-lock.sh"
        INTERACTIVE_BUDGET_MS=600
        IMMEDIATE_BUDGET_MS=400
        UNREACHABLE_GRACE_MS=200
        LATE_CONFIRM_MS=800
        RECOVER_BUDGET_MS=500
        STAMP_LAG_MS=300
        log() { :; }
        notify() { :; }
        fallback_running() { return 1; }
        compositor_alive() { return 0; }
        idle_daemon_running() { return 0; }
        restore_enabled() { return 1; }
        kill_shell() { echo x >> "$dir/kills"; }
        run_fallback() { echo x >> "$dir/fallbacks"; cp "$rt/fallback" "$dir/marker-during-fallback"; return 0; }
        # Answers the lines of $dir/answers in turn, repeating the last one.
        shell_engage() {
            echo "$1" >> "$dir/engages"
            local n; n="$(wc -l < "$dir/engages")"
            local total; total="$(wc -l < "$dir/answers")"
            (( n > total )) && n="$total"
            sed -n "${n}p" "$dir/answers"
        }
        "$@"
        main "${CASE_ARGS[@]}"
    )
    local got_exit=$?
    local got_fallbacks; got_fallbacks="$(wc -l < "$dir/fallbacks")"
    local got_reason; got_reason="$(head -n 1 "$dir/engages")"

    local ok=1
    [[ "$got_exit" == "$want_exit" ]] || ok=0
    [[ "$got_fallbacks" == "$want_fallbacks" ]] || ok=0
    if [[ "$want_reason" == "-" ]]; then
        [[ -z "$got_reason" ]] || ok=0
    else
        [[ "$got_reason" == "$want_reason" ]] || ok=0
    fi
    local check_note=""
    if [[ -n "$CHECK" ]] && ! "$CHECK"; then
        ok=0
        check_note=", check $CHECK failed"
    fi
    if (( ok )); then
        echo "ok    $name"
    else
        echo "FAIL  $name: exit $got_exit (want $want_exit), fallbacks $got_fallbacks (want $want_fallbacks), reason '${got_reason}' (want '$want_reason')$check_note"
        failures=$(( failures + 1 ))
    fi
    CHECK=""
}

answers() { printf '%s\n' "$@" > "$dir/answers"; }
failing_fallback() { run_fallback() { echo x >> "$dir/fallbacks"; return 1; }; }

intent_is_set() { [[ "$(cat "$rt/intent")" == "test-sig" ]]; }
intent_is_empty() { [[ -e "$rt/intent" && ! -s "$rt/intent" ]]; }
marker_is_empty() { [[ -e "$rt/fallback" && ! -s "$rt/fallback" ]]; }
no_kill() { [[ ! -s "$dir/kills" ]]; }

# ---- asking the shell ----

setup() { answers secure; }
CHECK=intent_is_set
run_case "secure at once" 0 0 idle setup

setup() { answers locking locking secure; }
run_case "secure after locking" 0 0 idle setup

setup() { answers unlocking unlocked locking secure; }
run_case "lock requested while unlocking" 0 0 idle setup

# ---- falling back to hyprlock ----

fell_back_cleanly() { intent_is_empty && marker_is_empty && [[ -s "$dir/marker-during-fallback" ]] && no_kill; }

setup() { answers ""; }
CHECK=fell_back_cleanly
run_case "shell does not answer" 0 1 idle setup

setup() { answers "Target not found."; }
run_case "handler missing" 0 1 idle setup

setup() { answers locking; }
run_case "never confirmed" 0 1 idle setup

killed_before_fallback() { [[ "$(wc -l < "$dir/kills")" == 1 ]] && [[ -s "$dir/marker-during-kill" ]]; }
setup() { answers locking; restore_enabled() { return 0; }; kill_shell() { echo x >> "$dir/kills"; cp "$rt/fallback" "$dir/marker-during-kill"; }; }
CHECK=killed_before_fallback
run_case "lock restore on: shell killed first" 0 1 idle setup

external_marker() { [[ "$(cat "$rt/fallback")" == "external" ]]; }
setup() { answers ""; fallback_running() { return 0; }; }
CHECK=external_marker
run_case "hyprlock already up" 0 0 - setup

setup() { answers secure; printf '4242\n' > "$rt/fallback"; }
CHECK=marker_is_empty
run_case "leftover fallback file is emptied" 0 0 idle setup

kept_intent() { intent_is_set && marker_is_empty; }
setup() { answers ""; failing_fallback; }
CHECK=kept_intent
run_case "hyprlock keeps failing" 1 3 idle setup

# hyprlock is refused because the shell got the lock in the meantime.
setup() { answers ""; run_fallback() { echo x >> "$dir/fallbacks"; answers secure; return 1; }; }
run_case "hyprlock refused, shell secure" 0 1 idle setup

# Display went off right after the request: hyprlock is refused, and the
# compositor confirms the shell's lock only after its own timeout.
setup() { answers locking; failing_fallback; ( command sleep 1.6; answers secure ) & }
run_case "shell confirms late" 0 3 idle setup

# hyprlock is broken and the killed shell comes back and locks from the intent.
setup() { answers ""; failing_fallback; restore_enabled() { return 0; }; ( command sleep 1.4; answers secure ) & }
run_case "hyprlock broken, restarted shell locks" 0 3 idle setup

setup() { answers locking; failing_fallback; }
run_case "shell never confirms, hyprlock fails" 1 3 idle setup

# ---- a lock the compositor has already released ----

stamps() { printf '%s' "$1" > "$rt/compositor-locked-at"; printf '%s' "$2" > "$rt/compositor-unlocked-at"; }
killed_once() { [[ "$(wc -l < "$dir/kills")" == 1 ]]; }

# hyprlock replaced the shell's lock and was unlocked: the shell still says
# "secure". The restarted shell locks for real and the stamp follows.
setup() { answers secure; restore_enabled() { return 0; }; stamps 100 200; kill_shell() { echo x >> "$dir/kills"; stamps 300 200; }; }
CHECK=killed_once
run_case "dead lock: shell restarted" 0 0 idle setup

# The stamp of a lock that has just been taken is still on its way.
setup() { answers secure; restore_enabled() { return 0; }; stamps 100 200; ( command sleep 0.15; stamps 300 200 ) & }
CHECK=no_kill
run_case "stamp arrives late" 0 0 idle setup

setup() { answers secure; restore_enabled() { return 0; }; stamps 100 200; idle_daemon_running() { return 1; }; }
CHECK=no_kill
run_case "no hypridle: stamps ignored" 0 0 idle setup

setup() { answers secure; restore_enabled() { return 0; }; }
CHECK=no_kill
run_case "no stamps: shell trusted" 0 0 idle setup

setup() { answers secure; stamps 100 200; }
CHECK=no_kill
run_case "lock restore off: shell trusted" 0 0 idle setup

# The restarted shell never locks again: hyprlock does.
setup() { answers secure; restore_enabled() { return 0; }; stamps 100 200; kill_shell() { echo x >> "$dir/kills"; answers ""; }; }
run_case "dead lock: shell does not come back" 0 1 idle setup

CASE_ARGS=(compositor-locked)
stamp_written() { [[ "$(cat "$rt/compositor-locked-at")" =~ ^[0-9]+$ ]]; }
setup() { answers secure; }
CHECK=stamp_written
run_case "compositor-locked writes a stamp" 0 0 - setup

# ---- recover ----

CASE_ARGS=(recover)

setup() { answers secure; }
run_case "recover: no lock was wanted" 0 0 - setup

setup() { answers secure; printf 'another-compositor' > "$rt/intent"; }
run_case "recover: intent of another compositor" 0 0 - setup

setup() { answers secure; printf 'test-sig' > "$rt/intent"; compositor_alive() { return 1; }; }
run_case "recover: compositor gone" 0 0 - setup

# The shell is down for a while after a crash, then locks again by itself.
setup() { answers "" "" "" secure; printf 'test-sig' > "$rt/intent"; }
CHECK=intent_is_set
run_case "recover: shell comes back" 0 0 restore setup

setup() { answers ""; printf 'test-sig' > "$rt/intent"; }
CHECK=fell_back_cleanly
run_case "recover: shell stays down" 0 1 restore setup

# ---- arguments and concurrency ----

CASE_ARGS=(idle)
setup() { answers secure; exec 8>"$rt/broker.lock"; flock -n 8; }
run_case "second broker backs off" 0 0 - setup

CASE_ARGS=('bad reason; rm -rf')
setup() { answers secure; }
run_case "reason is sanitised" 0 0 external setup

CASE_ARGS=()
setup() { answers secure; }
run_case "default reason" 0 0 shortcut setup

if (( failures )); then
    echo "$failures case(s) failed"
    exit 1
fi
echo "all cases passed"
