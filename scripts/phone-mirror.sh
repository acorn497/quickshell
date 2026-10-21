#!/usr/bin/env bash
set -uo pipefail

usage() {
  printf 'Usage: phone-mirror [start|stop|status|reconnect] [--serial <serial>] [--no-audio] [--screen-off|--screen-on]\n       phone-mirror config [screen-off [on|off]]\n' >&2
}

command_name=start
serial_arg=
audio=true
screen_off_arg=
screen_flag_seen=false
records=false
args=()
while (($#)); do
  case $1 in
    --records) records=true; shift ;;
    *) args+=("$1"); shift ;;
  esac
done
if ((${#args[@]})) && [[ ${args[0]} != --* ]]; then
  command_name=${args[0]}
  args=("${args[@]:1}")
fi
set -- "${args[@]}"
option_args=()
while (($#)); do
  case $1 in
    --serial)
      if (($# < 2)) || [[ -z $2 ]]; then usage; exit 2; fi
      serial_arg=$2
      shift 2
      ;;
    --audio) audio=true; shift ;;
    --no-audio) audio=false; shift ;;
    --screen-off) [[ $screen_off_arg == off ]] && { usage; exit 2; }; screen_off_arg=on; screen_flag_seen=true; shift ;;
    --screen-on) [[ $screen_off_arg == on ]] && { usage; exit 2; }; screen_off_arg=off; screen_flag_seen=true; shift ;;
    *) option_args+=("$1"); shift ;;
  esac
done
args=("${option_args[@]}")
if [[ $screen_flag_seen == true && ( $command_name != start || ${#args[@]} -gt 0 ) ]]; then usage; exit 2; fi
case $command_name in start|stop|status|reconnect|config|follow-window) ;; *) usage; exit 2 ;; esac

state_root=${XDG_STATE_HOME:-"${HOME}/.local/state"}
state_dir=$state_root/phone-mirror
pid_file=$state_dir/scrcpy.pid
serial_file=$state_dir/last-serial
log_file=$state_dir/scrcpy.log
screen_off_file=$state_dir/screen-off

read_screen_off() {
  local value=
  if [[ -r $screen_off_file ]]; then IFS= read -r value < "$screen_off_file" || true; fi
  # Keep the phone's physical display off for the lifetime of scrcpy. scrcpy
  # restores it when the mirror closes; `config screen-off off` opts out.
  [[ $value == on || $value == off ]] || value=on
  printf '%s' "$value"
}

if ! mkdir -p -- "$state_dir" || ! chmod 700 -- "$state_dir"; then
  printf 'Cannot create state directory: %s\n' "$state_dir" >&2
  exit 1
fi

if [[ $command_name == config ]]; then
  if ((${#args[@]})); then
    if ((${#args[@]} != 2)) || [[ ${args[0]} != screen-off || ( ${args[1]} != on && ${args[1]} != off ) ]]; then usage; exit 2; fi
    config_value=${args[1]}
    if ! (umask 077; printf '%s\n' "$config_value" > "$screen_off_file") || ! chmod 600 -- "$screen_off_file"; then
      printf 'Cannot write screen-off preference: %s\n' "$screen_off_file" >&2
      exit 1
    fi
    if [[ $records == true ]]; then printf 'OK\tScreen off: %s\n' "$config_value"; else printf 'Screen off: %s\n' "$config_value"; fi
    exit 0
  fi
  if [[ $records == true ]]; then printf 'CONFIG\tscreen-off\t%s\n' "$(read_screen_off)"; else printf 'Screen off: %s\n' "$(read_screen_off)"; fi
  exit 0
fi

# Internal: started by `start`. scrcpy asks for a new window size when the
# phone rotates, but Hyprland ignores that for this floating window and the
# landscape frame gets letterboxed into the portrait one. Follow the frame
# size scrcpy logs and resize from Hyprland; PhoneMirrorService then moves the
# resized window back to the bottom-right corner.
if [[ $command_name == follow-window ]]; then
  if ((${#args[@]} != 2)) || [[ ! ${args[0]} =~ ^[0-9]+$ || ! ${args[1]} =~ ^[0-9]+$ ]]; then usage; exit 2; fi
  watch_pid=${args[0]}
  long_side=780
  tail -n "+${args[1]}" --pid="$watch_pid" -F -- "$log_file" 2>/dev/null | while IFS= read -r line; do
    [[ $line =~ Texture.*:\ ([0-9]+)x([0-9]+) ]] || continue
    frame_w=${BASH_REMATCH[1]} frame_h=${BASH_REMATCH[2]}
    ((frame_w > 0 && frame_h > 0)) || continue
    if ((frame_w >= frame_h)); then
      width=$long_side height=$(((long_side * frame_h + frame_w / 2) / frame_w))
    else
      height=$long_side width=$(((long_side * frame_w + frame_h / 2) / frame_h))
    fi
    # The first frame can arrive before Hyprland has mapped the window.
    client=
    for _ in {1..20}; do
      client=$(hyprctl -j clients 2>/dev/null | jq -r --argjson pid "$watch_pid" \
        'first(.[] | select(.pid == $pid)) | "\(.address) \(.size[0]) \(.size[1])"' 2>/dev/null) || client=
      [[ -n $client ]] && break
      sleep 0.1
    done
    [[ -n $client ]] || continue
    read -r address size_w size_h <<< "$client"
    ((size_w == width && size_h == height)) && continue
    hyprctl dispatch "hl.dsp.window.resize({ x = $width, y = $height, window = \"address:$address\" })" >/dev/null 2>&1 || true
  done
  exit 0
fi

if [[ $command_name != config && ${#args[@]} -gt 0 ]]; then usage; exit 2; fi

read_pid() {
  local value
  [[ -f $pid_file ]] || return 1
  IFS= read -r value < "$pid_file" || true
  [[ $value =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$value"
}

is_scrcpy_pid() {
  local pid=$1 comm
  [[ $pid =~ ^[0-9]+$ && -r /proc/$pid/comm ]] || return 1
  IFS= read -r comm < "/proc/$pid/comm" || return 1
  [[ $comm == scrcpy ]]
}

get_running_pid() {
  local pid
  if ! pid=$(read_pid); then
    rm -f -- "$pid_file"
    return 1
  fi
  if is_scrcpy_pid "$pid" && kill -0 "$pid" 2>/dev/null; then
    printf '%s' "$pid"
    return 0
  fi
  rm -f -- "$pid_file"
  return 1
}

list_devices() {
  adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }'
}

scan_open_ports() {
  local host=$1
  if [[ ${PHONE_MIRROR_TEST:-0} == 1 && -n ${PHONE_MIRROR_SCAN_CMD:-} ]]; then
    "$PHONE_MIRROR_SCAN_CMD" "$host"
    return $?
  fi
  python3 -I - "$host" <<'PY'
import concurrent.futures
import socket
import sys

host = sys.argv[1]

def probe(port):
    try:
        with socket.create_connection((host, port), timeout=0.25):
            return (port, "open")
    except ConnectionRefusedError:
        return (port, "closed")
    except OSError:
        return (port, "silent")

with concurrent.futures.ThreadPoolExecutor(max_workers=400) as pool:
    first_chunk = list(pool.map(probe, range(30000, 30800)))
    if not any(result in ("open", "closed") for _, result in first_chunk):
        sys.exit(3)
    ports = [port for port, result in first_chunk if result == "open"]
    ports.extend(port for port, result in pool.map(probe, range(30800, 50000)) if result == "open")
ports.sort()
for port in ports:
    print(port)
PY
}

is_private_ipv4() {
  local host=$1 octet
  local -a octets
  [[ $host =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  IFS=. read -r -a octets <<< "$host"
  for octet in "${octets[@]}"; do
    ((10#$octet <= 255)) || return 1
  done
  ((10#${octets[0]} == 10)) && return 0
  ((10#${octets[0]} == 192 && 10#${octets[1]} == 168)) && return 0
  ((10#${octets[0]} == 172 && 10#${octets[1]} >= 16 && 10#${octets[1]} <= 31)) && return 0
  return 1
}

has_device_serial() {
  local expected=$1
  adb devices 2>/dev/null | awk -v expected="$expected" 'NR > 1 && $1 == expected && $2 == "device" { found=1 } END { exit !found }'
}

reconnect_message=
reconnect_serial=
reconnect_wireless() {
  local last_serial host listing entry state rest ping_status scan_output port tried=0 found_open=0
  local -a candidate_ports=()
  reconnect_message=
  reconnect_serial=
  if [[ ! -r $serial_file ]]; then reconnect_message='No saved phone'; return 1; fi
  last_serial=
  IFS= read -r last_serial < "$serial_file" || true
  if [[ -z $last_serial || $last_serial != *:* ]]; then reconnect_message='No saved phone'; return 1; fi
  host=${last_serial%:*}
  if ! is_private_ipv4 "$host"; then reconnect_message='Saved address is not private'; return 1; fi

  listing=$(adb devices 2>/dev/null) || listing=
  while read -r entry state rest; do
    [[ $entry == "$host:"* && $state == offline ]] || continue
    adb disconnect "$entry" >/dev/null 2>&1 || true
  done <<< "$listing"

  if command -v ping >/dev/null 2>&1; then
    # A phone that drops ICMP can still answer ADB; the neighbour table says
    # whether it is actually on the link.
    if ! ping -c1 -W1 "$host" >/dev/null 2>&1 \
        && ! ip neigh show "$host" 2>/dev/null | grep -qE 'REACHABLE|STALE|DELAY|PROBE'; then
      reconnect_message='Phone not on network'
      return 1
    fi
  fi

  timeout 6 adb connect "$last_serial" >/dev/null 2>&1 || true
  if has_device_serial "$last_serial"; then
    reconnect_serial=$last_serial
    reconnect_message="Reconnected $reconnect_serial"
    return 0
  fi

  local scan_status=0
  if scan_output=$(scan_open_ports "$host"); then scan_status=0; else scan_status=$?; scan_output=; fi
  if ((scan_status == 3)); then reconnect_message='Phone not on network'; return 1; fi
  while IFS= read -r port; do
    [[ $port =~ ^[0-9]+$ ]] || continue
    ((10#$port >= 30000 && 10#$port <= 49999)) || continue
    found_open=1
    [[ $port == "${last_serial##*:}" ]] && continue
    candidate_ports+=("$port")
  done <<< "$scan_output"

  if ((${#candidate_ports[@]})); then
    while IFS= read -r port; do
      [[ -n $port ]] || continue
      ((tried >= 8)) && break
      ((tried += 1))
      entry=$host:$port
      timeout 6 adb connect "$entry" >/dev/null 2>&1 || true
      if has_device_serial "$entry"; then
        if ! (umask 077; printf '%s\n' "$entry" > "$serial_file"); then
          reconnect_message='Cannot save phone address'
          return 1
        fi
        reconnect_serial=$entry
        reconnect_message="Reconnected $entry"
        return 0
      fi
      adb disconnect "$entry" >/dev/null 2>&1 || true
    done < <(printf '%s\n' "${candidate_ports[@]}" | sort -n -u)
  fi
  if ((found_open == 0)); then reconnect_message='Enable wireless debugging'; else reconnect_message='Phone refused ADB'; fi
  return 1
}

if [[ $command_name == reconnect ]]; then
  if reconnect_wireless; then
    if [[ $records == true ]]; then printf 'OK\t%s\n' "$reconnect_message"; else printf '%s\n' "$reconnect_message"; fi
    exit 0
  fi
  if [[ $records == true ]]; then printf 'FAIL\t%s\n' "$reconnect_message"; else printf '%s\n' "$reconnect_message" >&2; fi
  exit 1
fi

if [[ $command_name == status ]]; then
  if [[ $records == true ]]; then
    if pid=$(read_pid) && is_scrcpy_pid "$pid"; then running=yes; else running=no; fi
    serial=
    [[ -r $serial_file ]] && IFS= read -r serial < "$serial_file" || true
    printf 'RUNNING\t%s\nSERIAL\t%s\nSCREEN_OFF\t%s\n' "$running" "$serial" "$(read_screen_off)"
    exit 0
  fi
  if pid=$(get_running_pid); then
    serial=unknown
    [[ -r $serial_file ]] && IFS= read -r serial < "$serial_file" || true
    printf 'Running (pid %s, serial %s; screen off %s)\n' "$pid" "$serial" "$(read_screen_off)"
  else
    printf 'Not running'
    if [[ -r $serial_file ]]; then
      serial=
      IFS= read -r serial < "$serial_file" || true
      [[ -n $serial ]] && printf ' (last serial %s)' "$serial"
    fi
    printf '\n'
  fi
  printf 'Screen off: %s\n' "$(read_screen_off)"
  exit 0
fi

if [[ $command_name == stop ]]; then
  if ! pid=$(get_running_pid); then
    rm -f -- "$pid_file"
    if [[ $records == true ]]; then printf 'OK\tNot running\n'; else printf 'Not running\n'; fi
    exit 0
  fi
  kill -TERM "$pid" 2>/dev/null || true
  for _ in {1..30}; do
    if ! kill -0 "$pid" 2>/dev/null; then
      rm -f -- "$pid_file"
      if [[ $records == true ]]; then printf 'OK\tStopped\n'; else printf 'Stopped (pid %s)\n' "$pid"; fi
      exit 0
    fi
    sleep 0.1
  done
  rm -f -- "$pid_file"
  if [[ $records == true ]]; then printf 'FAIL\tStop timed out\n'; else printf 'Sent TERM to pid %s; process did not exit within 3 seconds\n' "$pid"; fi
  exit 0
fi

if pid=$(get_running_pid); then
  if [[ $records == true ]]; then printf 'OK\tAlready running\n'; else printf 'Already running (pid %s)\n' "$pid"; fi
  exit 0
fi

serial=${serial_arg:-${ANDROID_SERIAL:-}}
if [[ -z $serial ]]; then
  mapfile -t devices < <(list_devices)
  if ((${#devices[@]} == 0)) && [[ -r $serial_file ]]; then
    if reconnect_wireless; then
      devices=("$reconnect_serial")
    else
      if [[ $records == true ]]; then printf 'FAIL\t%s\n' "$reconnect_message"; else printf '%s\n' "$reconnect_message" >&2; fi
      exit 1
    fi
  fi
  if ((${#devices[@]} == 0)); then
    if adb devices 2>/dev/null | awk 'NR > 1 && $2 == "unauthorized" { found=1 } END { exit !found }'; then
      if [[ $records == true ]]; then printf 'FAIL\tAccept USB debugging\n'; exit 1; fi
      printf 'An Android device is unauthorized. Accept the USB debugging prompt on the phone, then try again.\n' >&2
    fi
    if [[ $records == true ]]; then printf 'FAIL\tNo phone found\n'; exit 1; fi
    printf 'No authorized Android device found. Plug in the phone by USB, or enable Wireless debugging and run: adb connect <ip:port>. The port changes each time Wireless debugging is toggled.\n' >&2
    exit 1
  fi
  serial=${devices[0]}
  if ((${#devices[@]} > 1)); then
    for device in "${devices[@]}"; do
      if [[ $device != *:* ]]; then serial=$device; break; fi
    done
    printf 'Multiple devices found; using %s.\n' "$serial" >&2
  fi
fi

if [[ $serial =~ ^[0-9.]+:[0-9]+$ ]]; then
  printf '%s\n' "$serial" > "$serial_file"
fi

scrcpy_args=(-s "$serial" --stay-awake --window-title 'Galaxy S24')
screen_off=${screen_off_arg:-$(read_screen_off)}
if [[ $screen_off == on ]]; then scrcpy_args+=(--turn-screen-off); fi
if [[ $audio == false ]]; then scrcpy_args+=(--no-audio); fi
# Initial size only; follow-window resizes the window when the phone rotates.
scrcpy_args+=(--window-width=360 --window-height=780)
if ! : >> "$log_file"; then
  if [[ $records == true ]]; then printf 'FAIL\tCannot write log file\n'; exit 1; fi
  printf 'Cannot write log file: %s\n' "$log_file" >&2
  exit 1
fi
log_start=$(($(wc -l < "$log_file") + 1))
# Line-buffered: follow-window reads the frame size from this log while
# scrcpy runs, and scrcpy's stdout to a file is otherwise flushed at exit.
setsid stdbuf -oL scrcpy "${scrcpy_args[@]}" >> "$log_file" 2>&1 </dev/null &
pid=$!
printf '%s\n' "$pid" > "$pid_file"
# Detached with closed stdio so the caller's pipe still sees EOF.
setsid "${BASH_SOURCE[0]}" follow-window "$pid" "$log_start" >/dev/null 2>&1 </dev/null &
for _ in {1..30}; do
  if ! kill -0 "$pid" 2>/dev/null; then
    if [[ $records == true ]]; then
      rm -f -- "$pid_file"
      printf 'FAIL\tMirroring failed\n'
      exit 1
    fi
    printf 'scrcpy exited during startup. Recent log output:\n' >&2
    tail -n 5 -- "$log_file" >&2
    rm -f -- "$pid_file"
    exit 1
  fi
  sleep 0.1
done
if [[ $records == true ]]; then printf 'OK\tMirroring %s\n' "$serial"; else printf 'Mirroring %s (pid %s)\n' "$serial" "$pid"; fi
