#!/usr/bin/env bash
# Branch tests for session-lock.sh with the shell and hyprlock replaced by
# stubs. Locks nothing. Run: scripts/test_session_lock.sh

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0

# run_case <name> <expected exit> <expected fallback runs> <expected engage reason> <setup...>
# An expected reason of "-" means the shell must not have been asked at all.
# The setup commands run inside the case's subshell after the broker is
# sourced, so they can redefine its functions.
run_case() {
    local name="$1" want_exit="$2" want_fallbacks="$3" want_reason="$4"
    shift 4
    local dir="$work/$name"
    mkdir -p "$dir"
    : > "$dir/engages"
    : > "$dir/fallbacks"

    (
        export XDG_RUNTIME_DIR="$dir"
        # shellcheck source=session-lock.sh
        source "$here/session-lock.sh"
        INTERACTIVE_BUDGET_MS=600
        IMMEDIATE_BUDGET_MS=400
        UNREACHABLE_GRACE_MS=200
        LATE_CONFIRM_MS=800
        log() { :; }
        notify() { :; }
        fallback_running() { return 1; }
        run_fallback() { echo x >> "$dir/fallbacks"; return 0; }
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
    if (( ok )); then
        echo "ok    $name"
    else
        echo "FAIL  $name: exit $got_exit (want $want_exit), fallbacks $got_fallbacks (want $want_fallbacks), reason '${got_reason}' (want '$want_reason')"
        failures=$(( failures + 1 ))
    fi
}

answers() { printf '%s\n' "$@" > "$dir/answers"; }

CASE_ARGS=(idle)
setup() { answers secure; }
run_case "secure at once" 0 0 idle setup

setup() { answers locking locking secure; }
run_case "secure after locking" 0 0 idle setup

setup() { answers unlocking unlocked locking secure; }
run_case "lock requested while unlocking" 0 0 idle setup

setup() { answers ""; }
run_case "shell does not answer" 0 1 idle setup

setup() { answers "Target not found."; }
run_case "handler missing" 0 1 idle setup

setup() { answers locking; }
run_case "never confirmed" 0 1 idle setup

setup() { answers ""; fallback_running() { return 0; }; }
run_case "hyprlock already up" 0 0 - setup

setup() { answers ""; run_fallback() { echo x >> "$dir/fallbacks"; return 1; }; }
run_case "hyprlock keeps failing" 1 3 idle setup

# hyprlock is refused because the shell got the lock in the meantime.
setup() { answers ""; run_fallback() { echo x >> "$dir/fallbacks"; answers secure; return 1; }; }
run_case "hyprlock refused, shell secure" 0 1 idle setup

# Display went off right after the request: hyprlock is refused, and the
# compositor confirms the shell's lock only after its own timeout.
setup() { answers locking; run_fallback() { echo x >> "$dir/fallbacks"; return 1; }; sleep_orig="$(command -v sleep)"; ( "$sleep_orig" 1.6; answers secure ) & }
run_case "shell confirms late" 0 3 idle setup

setup() { answers locking; run_fallback() { echo x >> "$dir/fallbacks"; return 1; }; }
run_case "shell never confirms, hyprlock fails" 1 3 idle setup

setup() { answers secure; mkdir -p "$dir/quickshell-lock"; exec 8>"$dir/quickshell-lock/broker.lock"; flock -n 8; }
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
