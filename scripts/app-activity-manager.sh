#!/usr/bin/env bash

set -Eeuo pipefail
export LC_ALL=C

readonly RUNTIME_BASE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
readonly STATE_DIR="${RUNTIME_BASE}/quickshell-app-pauses"

fail() {
    printf '%s\n' "$1" >&2
    exit "${2:-1}"
}

ensure_dependencies() {
    local command_name
    for command_name in awk flock hyprctl jq ps python3 stat timeout; do
        command -v "$command_name" >/dev/null 2>&1 ||
            fail "Required activity tool is unavailable: $command_name"
    done
}

ensure_state_dir() {
    mkdir -p -- "$STATE_DIR" || fail "Could not create the activity state directory."
    chmod 700 -- "$STATE_DIR" || fail "Could not secure the activity state directory."
}

valid_pid_value() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] && (( 10#$1 > 1 ))
}

valid_starttime() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 ))
}

state_file_for() {
    printf '%s/%s.state\n' "$STATE_DIR" "$1"
}

lock_file_for() {
    printf '%s/%s.lock\n' "$STATE_DIR" "$1"
}

acquire_target_lock() {
    local pid="$1"
    local lock_file

    valid_pid_value "$pid" || fail "The selected application identity is invalid." 2
    lock_file="$(lock_file_for "$pid")"
    exec {TARGET_LOCK_FD}> "$lock_file" ||
        fail "Could not open the application activity lock."
    flock -x "$TARGET_LOCK_FD" ||
        fail "Could not lock the application activity state."
}

release_target_lock() {
    if [[ -n "${TARGET_LOCK_FD:-}" ]]; then
        flock -u "$TARGET_LOCK_FD" 2>/dev/null || true
        exec {TARGET_LOCK_FD}>&-
        TARGET_LOCK_FD=""
    fi
}

read_process_identity() {
    local pid="$1"
    local raw_stat rest owner

    valid_pid_value "$pid" || return 1
    [[ -r "/proc/$pid/stat" ]] || return 1
    owner="$(stat -c '%u' -- "/proc/$pid" 2>/dev/null)" || return 1
    [[ "$owner" == "$(id -u)" ]] || return 1
    IFS= read -r raw_stat < "/proc/$pid/stat" || return 1
    rest="${raw_stat##*) }"
    read -r -a PROCESS_STAT_FIELDS <<< "$rest"
    (( ${#PROCESS_STAT_FIELDS[@]} >= 20 )) || return 1
    PROCESS_STATE="${PROCESS_STAT_FIELDS[0]}"
    PROCESS_STARTTIME="${PROCESS_STAT_FIELDS[19]}"
    valid_starttime "$PROCESS_STARTTIME"
}

require_identity() {
    local pid="$1"
    local expected_starttime="$2"

    valid_starttime "$expected_starttime" ||
        fail "The selected application identity is invalid." 2
    read_process_identity "$pid" ||
        fail "The selected application is no longer available." 2
    [[ "$PROCESS_STARTTIME" == "$expected_starttime" ]] ||
        fail "The selected application has changed. Refresh and try again." 2
}

send_identity_signal() {
    local pid="$1"
    local expected_starttime="$2"
    local signal_name="$3"

    python3 - "$pid" "$expected_starttime" "$signal_name" <<'PY'
import os
import signal
import sys

def main() -> None:
    pid_text, expected_start, signal_name = sys.argv[1:4]
    if not pid_text.isdecimal() or not expected_start.isdecimal():
        raise RuntimeError("Invalid process identity.")

    pid = int(pid_text)
    if pid <= 1:
        raise RuntimeError("Invalid process identity.")

    def identity() -> tuple[str, str]:
        path = f"/proc/{pid}/stat"
        with open(path, "r", encoding="utf-8", errors="strict") as handle:
            raw = handle.read()
        fields = raw.rsplit(") ", 1)[1].split()
        if len(fields) < 20:
            raise RuntimeError("Incomplete process identity.")
        if os.stat(f"/proc/{pid}").st_uid != os.getuid():
            raise PermissionError("The application belongs to another user.")
        return fields[19], fields[0]

    current_start, current_state = identity()
    if current_start != expected_start:
        raise RuntimeError("The selected application has changed. Refresh and try again.")
    if signal_name == "STOP" and current_state in ("T", "t"):
        raise RuntimeError("The application is already paused outside this panel.")

    selected_signal = {
        "STOP": signal.SIGSTOP,
        "CONT": signal.SIGCONT,
    }.get(signal_name)
    if selected_signal is None:
        raise RuntimeError("Unsupported activity action.")
    if not hasattr(os, "pidfd_open") or not hasattr(signal, "pidfd_send_signal"):
        raise RuntimeError("Safe process controls are unavailable on this system.")

    pidfd = os.pidfd_open(pid, 0)
    try:
        current_start, current_state = identity()
        if current_start != expected_start:
            raise RuntimeError("The selected application has changed. Refresh and try again.")
        if signal_name == "STOP" and current_state in ("T", "t"):
            raise RuntimeError("The application is already paused outside this panel.")
        signal.pidfd_send_signal(pidfd, selected_signal)
    finally:
        os.close(pidfd)

try:
    main()
except Exception as error:
    message = str(error).strip() or "The activity action failed."
    print(message.replace("\n", " "), file=sys.stderr)
    raise SystemExit(1)
PY
}

emit_client_row() {
    local pid="$1"
    local app_class="$2"
    local title="$3"
    local stats cpu rss nice memory_mib
    local state_file stored_mode stored_starttime mode

    acquire_target_lock "$pid"
    if ! read_process_identity "$pid"; then
        release_target_lock
        return
    fi
    if ! stats="$(ps -p "$pid" -o %cpu=,rss=,ni= 2>/dev/null)"; then
        release_target_lock
        return
    fi
    read -r cpu rss nice <<< "$stats"
    [[ "${cpu:-}" =~ ^[0-9]+([.][0-9]+)?$ ]] || cpu="0"
    [[ "${rss:-}" =~ ^[0-9]+$ ]] || rss="0"
    [[ "${nice:-}" =~ ^-?[0-9]+$ ]] || nice="0"
    memory_mib="$(awk -v value="$rss" 'BEGIN { printf "%.0f", value / 1024 }')"

    mode="normal"
    state_file="$(state_file_for "$pid")"
    if [[ -f "$state_file" ]]; then
        stored_mode=""
        stored_starttime=""
        IFS=$'\t' read -r stored_mode stored_starttime < "$state_file" || true
        if [[ "$stored_mode" == "paused" &&
              "$stored_starttime" == "$PROCESS_STARTTIME" &&
              "$PROCESS_STATE" == *[Tt]* ]]; then
            mode="paused"
        else
            rm -f -- "$state_file"
        fi
    fi
    if [[ "$mode" == "normal" && "$PROCESS_STATE" == *[Tt]* ]]; then
        mode="external-paused"
    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$pid" "$app_class" "$title" "$cpu" "$memory_mib" "$nice" "$mode" "$PROCESS_STARTTIME"
    release_target_lock
}

list_clients() {
    local clients_json client_rows
    local pid app_class title

    ensure_dependencies
    ensure_state_dir
    clients_json="$(timeout 3s hyprctl -j clients 2>/dev/null)" ||
        fail "Could not read visible applications from Hyprland."
    jq -e 'type == "array"' >/dev/null 2>&1 <<< "$clients_json" ||
        fail "Hyprland returned invalid application data."
    client_rows="$(jq -r '
        def clean:
            tostring
            | gsub("[\u0000-\u001f\u007f]"; " ")
            | gsub("  +"; " ")
            | .[0:96];
        [ .[]
          | select(.mapped == true and ((.visible // true) == true) and (.pid | type == "number"))
          | { pid: .pid,
              class: ((.class // .initialClass // "Application") | clean),
              title: ((.title // "") | clean) }
        ]
        | unique_by(.pid)
        | .[]
        | [(.pid | tostring), .class, .title]
        | @tsv
    ' <<< "$clients_json")" || fail "Could not parse application activity."

    while IFS=$'\t' read -r pid app_class title; do
        [[ -n "${pid:-}" ]] || continue
        emit_client_row "$pid" "$app_class" "$title"
    done <<< "$client_rows"
}

pause_target() {
    local pid="$1"
    local expected_starttime="$2"
    local state_file temp_file stored_mode stored_starttime
    local confirmed=false
    local attempt

    ensure_dependencies
    ensure_state_dir
    acquire_target_lock "$pid"
    require_identity "$pid" "$expected_starttime"
    state_file="$(state_file_for "$pid")"
    if [[ -f "$state_file" ]]; then
        stored_mode=""
        stored_starttime=""
        IFS=$'\t' read -r stored_mode stored_starttime < "$state_file" || true
        if [[ "$stored_mode" == "paused" &&
              "$stored_starttime" == "$expected_starttime" &&
              "$PROCESS_STATE" == *[Tt]* ]]; then
            release_target_lock
            printf 'Application is already paused by this panel.\n'
            return
        fi
        rm -f -- "$state_file"
    fi
    [[ "$PROCESS_STATE" != *[Tt]* ]] ||
        fail "The application is already paused outside this panel." 2
    temp_file="${state_file}.tmp.$$"
    printf 'paused\t%s\n' "$expected_starttime" > "$temp_file" ||
        fail "Could not prepare the pause state."
    chmod 600 -- "$temp_file" || {
        rm -f -- "$temp_file"
        fail "Could not secure the pause state."
    }
    mv -f -- "$temp_file" "$state_file" || {
        rm -f -- "$temp_file"
        fail "Could not save the pause state."
    }
    if ! send_identity_signal "$pid" "$expected_starttime" STOP; then
        rm -f -- "$state_file"
        fail "The application could not be paused safely."
    fi
    for attempt in {1..20}; do
        if read_process_identity "$pid" &&
                [[ "$PROCESS_STARTTIME" == "$expected_starttime" &&
                   "$PROCESS_STATE" == *[Tt]* ]]; then
            confirmed=true
            break
        fi
        sleep 0.02
    done
    if [[ "$confirmed" != "true" ]]; then
        send_identity_signal "$pid" "$expected_starttime" CONT 2>/dev/null || true
        rm -f -- "$state_file"
        fail "Pause confirmation timed out; the application was restored."
    fi
    release_target_lock
    printf 'Application paused. Use Play here to resume it.\n'
}

resume_target() {
    local pid="$1"
    local expected_starttime="$2"
    local state_file stored_mode stored_starttime
    local confirmed=false
    local attempt

    ensure_dependencies
    ensure_state_dir
    acquire_target_lock "$pid"
    require_identity "$pid" "$expected_starttime"
    state_file="$(state_file_for "$pid")"
    [[ -f "$state_file" ]] ||
        fail "This panel did not pause the selected application." 2
    IFS=$'\t' read -r stored_mode stored_starttime < "$state_file" ||
        fail "The saved pause state is invalid." 2
    [[ "$stored_mode" == "paused" && "$stored_starttime" == "$expected_starttime" ]] ||
        fail "This panel cannot safely resume that application." 2
    send_identity_signal "$pid" "$expected_starttime" CONT ||
        fail "The application could not be resumed safely."
    for attempt in {1..20}; do
        if ! read_process_identity "$pid"; then
            confirmed=true
            break
        fi
        if [[ "$PROCESS_STARTTIME" == "$expected_starttime" &&
              "$PROCESS_STATE" != *[Tt]* ]]; then
            confirmed=true
            break
        fi
        sleep 0.02
    done
    [[ "$confirmed" == "true" ]] ||
        fail "The application did not resume yet. Try Play again."
    rm -f -- "$state_file" || fail "The application resumed, but its state could not be cleared."
    release_target_lock
    printf 'Application resumed.\n'
}

case "${1:-}" in
    list)
        (($# == 1)) || fail "List does not accept additional arguments." 64
        list_clients
        ;;
    pause)
        (($# == 3)) || fail "Pause requires a process identity." 64
        pause_target "$2" "$3"
        ;;
    resume)
        (($# == 3)) || fail "Resume requires a process identity." 64
        resume_target "$2" "$3"
        ;;
    *)
        fail "Usage: $0 {list|pause|resume} [pid starttime]" 64
        ;;
esac
