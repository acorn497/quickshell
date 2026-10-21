#!/usr/bin/env bash
set -euo pipefail

test_dir=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$test_dir/.." && pwd)
tmp=$(mktemp -d)
trap 'if [[ -n ${stub_pid:-} ]]; then kill -TERM "$stub_pid" 2>/dev/null || true; wait "$stub_pid" 2>/dev/null || true; fi; rm -rf -- "$tmp"' EXIT
bin=$tmp/bin
state=$tmp/state
mkdir -p -- "$bin" "$state/phone-mirror"

cat > "$bin/adb" <<'EOF'
#!/usr/bin/env bash
if [[ ${ADB_MODE:-normal} == wireless ]]; then
  case ${1:-} in
    devices)
      printf 'List of devices attached\n'
      [[ -r $ADB_STATE_FILE ]] && cat -- "$ADB_STATE_FILE"
      ;;
    connect)
      target=${2:-}
      [[ -z ${ADB_CONNECT_LOG:-} ]] || printf '%s\n' "$target" >> "$ADB_CONNECT_LOG"
      if [[ $target == "${ADB_HOST}:${ADB_DEVICE_PORT:-}" ]]; then
        printf 'List of devices attached\n%s device\n' "$target" > "$ADB_STATE_FILE"
        printf 'connected to %s\n' "$target"
      elif [[ -n ${ADB_OFFLINE_PORT:-} && $target == "$ADB_HOST:$ADB_OFFLINE_PORT" ]]; then
        printf 'List of devices attached\n%s offline\n' "$target" > "$ADB_STATE_FILE"
        printf 'connected to %s\n' "$target"
      else
        printf 'failed to connect to %s\n' "$target"
      fi
      ;;
    disconnect)
      target=${2:-}
      awk -v target="$target" 'NR == 1 || $1 != target' "$ADB_STATE_FILE" > "$ADB_STATE_FILE.tmp"
      mv -- "$ADB_STATE_FILE.tmp" "$ADB_STATE_FILE"
      printf 'disconnected %s\n' "$target"
      ;;
    *) exit 1 ;;
  esac
  exit 0
fi
case ${1:-} in
  devices)
    [[ ${ADB_MODE:-normal} == none ]] && { printf 'List of devices attached\n'; exit 0; }
    if [[ ${ADB_MODE:-normal} == unauthorized ]]; then printf 'List of devices attached\nblocked unauthorized\n'; exit 0; fi
    printf 'List of devices attached\n192.0.2.4:5555 device\nusb123 device\noffline offline\nblocked unauthorized\n' ;;
  connect) printf 'connected to %s\n' "${2:-}" ;;
  *) exit 1 ;;
esac
EOF
cat > "$bin/scrcpy" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$SCRCPY_ARGS_LOG"
exec "$SCRCPY_BIN" 60
EOF
cat > "$bin/setsid" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
cat > "$bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "$bin/ping" <<'EOF'
#!/usr/bin/env bash
[[ ${PING_MODE:-ok} == ok ]]
EOF
cat > "$bin/scanner" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$1" >> "$SCAN_MARKER"
[[ ${SCAN_EXIT_3:-0} != 1 ]] || exit 3
while IFS= read -r port; do
  [[ -n $port ]] && printf '%s\n' "$port"
done < "$SCAN_PORTS_FILE"
EOF
chmod +x "$bin/adb" "$bin/scrcpy" "$bin/setsid" "$bin/hyprctl" "$bin/ping" "$bin/scanner"
cp "$(command -v sleep)" "$tmp/scrcpy"
export PATH="$bin:$PATH" XDG_STATE_HOME="$state" SCRCPY_ARGS_LOG="$tmp/args" SCRCPY_BIN="$tmp/scrcpy"

bash -n "$root/phone-mirror.sh"
bash -n "$test_dir/test-phone-mirror.sh"

out=$("$root/phone-mirror.sh" start)
[[ $out == *'Mirroring usb123 (pid '* ]]
[[ -f $state/phone-mirror/scrcpy.pid ]]
[[ $(stat -c '%a' "$state/phone-mirror") == 700 ]]
[[ $(cat "$tmp/args") == *'usb123 --stay-awake --window-title Galaxy S24'* ]]
[[ $(cat "$tmp/args") != *'--no-audio'* ]]
[[ $(cat "$tmp/args") == *'--turn-screen-off'* ]]
[[ ! -e $state/phone-mirror/last-serial ]]

out=$("$root/phone-mirror.sh" status)
[[ $out == *'Running (pid '* && $out == *'serial unknown; screen off on)'* ]]
out=$("$root/phone-mirror.sh" start --serial 192.0.2.8:5555 --audio)
[[ $out == 'Already running (pid '* ]]
"$root/phone-mirror.sh" stop >/dev/null
[[ ! -e $state/phone-mirror/scrcpy.pid ]]

out=$("$root/phone-mirror.sh" start --serial 192.0.2.8:5555 --audio)
[[ $out == *'Mirroring 192.0.2.8:5555 (pid '* ]]
[[ $(cat "$state/phone-mirror/last-serial") == 192.0.2.8:5555 ]]
[[ $(tail -n 1 "$tmp/args") == *'192.0.2.8:5555 --stay-awake --window-title Galaxy S24'* ]]
[[ $(tail -n 1 "$tmp/args") == *'--turn-screen-off'* ]]
"$root/phone-mirror.sh" stop >/dev/null
"$root/phone-mirror.sh" stop | grep -qx 'Not running'

records=$("$root/phone-mirror.sh" --records status)
[[ $records == $'RUNNING\tno\nSERIAL\t192.0.2.8:5555\nSCREEN_OFF\ton' ]]

out=$("$root/phone-mirror.sh" --records config screen-off on)
[[ $out == $'OK\tScreen off: on' ]]
[[ $(stat -c '%a' "$state/phone-mirror/screen-off") == 600 ]]
[[ $("$root/phone-mirror.sh" --records config) == $'CONFIG\tscreen-off\ton' ]]
out=$("$root/phone-mirror.sh" start --screen-off)
[[ $out == *'Mirroring '* ]]
[[ $(tail -n 1 "$tmp/args") == *'--turn-screen-off'* ]]
"$root/phone-mirror.sh" stop >/dev/null
out=$("$root/phone-mirror.sh" start --screen-on)
[[ $out == *'Mirroring '* ]]
[[ $(tail -n 1 "$tmp/args") != *'--turn-screen-off'* ]]
"$root/phone-mirror.sh" stop >/dev/null
out=$("$root/phone-mirror.sh" start)
[[ $out == *'Mirroring '* ]]
[[ $(tail -n 1 "$tmp/args") == *'--turn-screen-off'* ]]
"$root/phone-mirror.sh" stop >/dev/null
"$root/phone-mirror.sh" config screen-off off >/dev/null
[[ $("$root/phone-mirror.sh" --records status) == $'RUNNING\tno\nSERIAL\t192.0.2.8:5555\nSCREEN_OFF\toff' ]]

for bad_args in 'config unknown on' 'config screen-off invalid' 'config screen-on on'; do
  if "$root/phone-mirror.sh" $bad_args >"$tmp/invalid" 2>&1; then exit 1; else [[ $? == 2 ]]; fi
done
if "$root/phone-mirror.sh" start --screen-off --screen-on >"$tmp/invalid" 2>&1; then exit 1; else [[ $? == 2 ]]; fi
out=$("$root/phone-mirror.sh" --records start --serial usb-record)
[[ $out == $'OK\tMirroring usb-record' ]]
[[ $("$root/phone-mirror.sh" start --records) == $'OK\tAlready running' ]]
[[ $("$root/phone-mirror.sh" stop --records) == $'OK\tStopped' ]]
[[ $("$root/phone-mirror.sh" --records stop) == $'OK\tNot running' ]]
rm -f -- "$state/phone-mirror/last-serial"
if ADB_MODE=none "$root/phone-mirror.sh" start --records >"$tmp/no-device"; then exit 1; fi
[[ $(cat "$tmp/no-device") == $'FAIL\tNo phone found' ]]
if ADB_MODE=unauthorized "$root/phone-mirror.sh" start --records >"$tmp/unauthorized"; then exit 1; fi
[[ $(cat "$tmp/unauthorized") == $'FAIL\tAccept USB debugging' ]]

export PHONE_MIRROR_TEST=1 PHONE_MIRROR_SCAN_CMD="$bin/scanner" ADB_MODE=wireless
export ADB_HOST=10.0.0.7 ADB_STATE_FILE="$tmp/adb-state" SCAN_MARKER="$tmp/scan-marker" SCAN_PORTS_FILE="$tmp/scan-ports"
export ADB_CONNECT_LOG="$tmp/adb-connect-log"
printf '10.0.0.7:37779\n' > "$state/phone-mirror/last-serial"
printf '10.0.0.7:37779 device\n' > "$ADB_STATE_FILE"
printf '' > "$SCAN_PORTS_FILE"
out=$(ADB_DEVICE_PORT=37779 "$root/phone-mirror.sh" reconnect --records)
[[ $out == $'OK\tReconnected 10.0.0.7:37779' ]]
[[ ! -e $SCAN_MARKER ]]

printf '10.0.0.7:37779\n' > "$state/phone-mirror/last-serial"
printf '10.0.0.7:35693 offline\n' > "$ADB_STATE_FILE"
printf '35693\n38503\n' > "$SCAN_PORTS_FILE"
rm -f -- "$SCAN_MARKER"
out=$(ADB_DEVICE_PORT=38503 ADB_OFFLINE_PORT=35693 "$root/phone-mirror.sh" reconnect --records)
[[ $out == $'OK\tReconnected 10.0.0.7:38503' ]]
[[ $(cat "$state/phone-mirror/last-serial") == 10.0.0.7:38503 ]]
! grep -q '^10\.0\.0\.7:35693 ' "$ADB_STATE_FILE"
[[ $(cat "$SCAN_MARKER") == 10.0.0.7 ]]

printf '10.0.0.7:5555\n' > "$state/phone-mirror/last-serial"
printf '' > "$ADB_STATE_FILE"
rm -f -- "$ADB_CONNECT_LOG"
if SCAN_EXIT_3=1 ADB_DEVICE_PORT=38503 "$root/phone-mirror.sh" reconnect --records > "$tmp/silent-scan"; then exit 1; fi
[[ $(cat "$tmp/silent-scan") == $'FAIL\tPhone not on network' ]]
[[ $(cat "$ADB_CONNECT_LOG") == 10.0.0.7:5555 ]]

printf '8.8.8.8:5555\n' > "$state/phone-mirror/last-serial"
rm -f -- "$SCAN_MARKER"
if ADB_DEVICE_PORT=38503 "$root/phone-mirror.sh" reconnect --records > "$tmp/non-private"; then exit 1; fi
[[ $(cat "$tmp/non-private") == $'FAIL\tSaved address is not private' ]]
[[ ! -e $SCAN_MARKER ]]

printf '10.0.0.7:37779\n' > "$state/phone-mirror/last-serial"
printf '' > "$ADB_STATE_FILE"
if PING_MODE=fail ADB_DEVICE_PORT=38503 "$root/phone-mirror.sh" reconnect --records > "$tmp/no-network"; then exit 1; fi
[[ $(cat "$tmp/no-network") == $'FAIL\tPhone not on network' ]]

printf '' > "$SCAN_PORTS_FILE"
if ADB_DEVICE_PORT=38503 "$root/phone-mirror.sh" reconnect --records > "$tmp/no-open"; then exit 1; fi
[[ $(cat "$tmp/no-open") == $'FAIL\tEnable wireless debugging' ]]

printf '35693\n38503\n' > "$SCAN_PORTS_FILE"
if ADB_DEVICE_PORT=39999 "$root/phone-mirror.sh" reconnect --records > "$tmp/refused"; then exit 1; fi
[[ $(cat "$tmp/refused") == $'FAIL\tPhone refused ADB' ]]

printf '10.0.0.7:37779\n' > "$state/phone-mirror/last-serial"
printf '' > "$ADB_STATE_FILE"
printf '38503\n' > "$SCAN_PORTS_FILE"
out=$(ADB_DEVICE_PORT=38503 "$root/phone-mirror.sh" start --records)
[[ $out == $'OK\tMirroring 10.0.0.7:38503' ]]
[[ $(cat "$state/phone-mirror/last-serial") == 10.0.0.7:38503 ]]
[[ $(tail -n 1 "$tmp/args") == *'10.0.0.7:38503 --stay-awake --window-title Galaxy S24'* ]]
[[ $(tail -n 1 "$tmp/args") != *'--no-audio'* ]]
"$root/phone-mirror.sh" stop >/dev/null
follow_bin=$tmp/follow-bin
mkdir -p "$follow_bin"
cat > "$follow_bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == -j && $2 == clients ]]; then
  printf '[{"pid":%s,"address":"0xabc","size":[360,780]}]\n' "$FOLLOW_PID"
elif [[ $1 == dispatch ]]; then
  printf '%s\n' "$2" >> "$FOLLOW_DISPATCH_LOG"
fi
EOF
chmod +x "$follow_bin/hyprctl"
log=$state/phone-mirror/scrcpy.log
printf 'old line\nINFO: Texture (VA-API): 2340x1080\n' > "$log"
"$tmp/scrcpy" 3 &
follow_pid=$!
printf 'INFO: Texture (VA-API): 1080x2340\nINFO: Texture (VA-API): 2340x1080\n' >> "$log"
PATH="$follow_bin:$PATH" FOLLOW_PID=$follow_pid FOLLOW_DISPATCH_LOG="$tmp/dispatch" \
  timeout 10 "$root/phone-mirror.sh" follow-window "$follow_pid" 3
wait "$follow_pid" 2>/dev/null || true
# Line 2 is before the start offset; the portrait frame matches the window.
[[ $(cat "$tmp/dispatch") == 'hl.dsp.window.resize({ x = 780, y = 360, window = "address:0xabc" })' ]]
if "$root/phone-mirror.sh" follow-window abc 1 2>/dev/null; then exit 1; else [[ $? == 2 ]]; fi

printf 'stub tests passed\n'
