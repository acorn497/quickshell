#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
STUB=$TMP/stubs; mkdir -p "$STUB"
for f in "$ROOT"/scripts/tests/fixtures/*; do cp "$f" "$STUB/$(basename "$f")"; chmod +x "$STUB/$(basename "$f")"; done
export PATH="$STUB:/usr/bin:/bin" WIFI_AP_STUB_DIR="$STUB" WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=1 WIFI_AP_STATE_DIR="$TMP/run"
export XDG_STATE_HOME="$TMP/state" HOME="$TMP"
PASS='Secret-1234'
assert() { "$@" || { printf 'FAIL: %s\n' "$*" >&2; exit 1; }; }
status() {
    set +e; out=$(env "$@" 2>&1); status_rc=$?; set -e
    test "$(grep -c '^CAPABLE[[:space:]]' <<< "$out")" = 1
    test "$(grep -c '^ACTIVE[[:space:]]' <<< "$out")" = 1
    test "$(grep -n '^CAPABLE[[:space:]]' <<< "$out" | cut -d: -f1)" -lt "$(grep -n '^ACTIVE[[:space:]]' <<< "$out" | cut -d: -f1)"
}
mkdir -p "$TMP/usr/local/libexec/quickshell-wifi-ap"
cp "$ROOT/scripts/wifi-ap-root.sh" "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root"
chmod 755 "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root"
sed "s|^HELPER=.*|HELPER=$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root|" "$ROOT/scripts/wifi-ap.sh" > "$TMP/wifi-ap.sh"
# A dedicated iw fixture mode selects the 5 GHz connection.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in 'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 112 (5580 MHz), width: 20 MHz\n';; 'dev') printf 'Interface wlan0\n';; list) printf ' * AP\n';; *) :;; esac
EOF
chmod +x "$STUB/iw"
# The cheap probe must never reach the radio tools.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
echo iw-called >&2
exit 99
EOF
cat > "$STUB/nmcli" <<'EOF'
#!/usr/bin/env bash
echo nmcli-called >&2
exit 99
EOF
chmod +x "$STUB/iw" "$STUB/nmcli"
active() {
    set +e; active_out=$(env "$@" bash "$TMP/wifi-ap.sh" active 2>&1); active_rc=$?; set -e
    test "$active_rc" = 0
    test "$(printf '%s\n' "$active_out" | wc -l)" = 1
}
active
test "$active_out" = $'ACTIVE\tno'
! grep -Eq 'iw-called|nmcli-called' <<< "$active_out"
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in 'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 112 (5580 MHz), width: 20 MHz\n';; 'dev') printf 'Interface wlan0\n';; list) printf ' * AP\n';; *) :;; esac
EOF
chmod +x "$STUB/iw"
cp "$ROOT/scripts/tests/fixtures/nmcli" "$STUB/nmcli"
chmod +x "$STUB/nmcli"
status bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -Fqx $'CAPABLE\tno\tband-5ghz\tConnected on 5 GHz (ch 112). An AP needs the 2.4 GHz band: reconnect to a 2.4 GHz network.' <<< "$out"
assert grep -Fqx $'ACTIVE\tno' <<< "$out"
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in 'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';; 'dev') printf 'Interface wlan0\n';; list) printf ' * AP\n';; 'reg get') echo 'country KR:';; *) :;; esac
EOF
chmod +x "$STUB/iw"
mv "$STUB/hostapd" "$STUB/hostapd.off"
status PATH="$STUB" /bin/bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -F $'CAPABLE\tno\tno-tools\tMissing:' <<< "$out"
assert grep -Fqx $'ACTIVE\tno' <<< "$out"
mv "$STUB/hostapd.off" "$STUB/hostapd"
sed "s|^HELPER=.*|HELPER=$TMP/missing-helper|" "$ROOT/scripts/wifi-ap.sh" > "$TMP/not-installed.sh"
status bash "$TMP/not-installed.sh" status
test "$status_rc" = 0
assert grep -F $'not-installed' <<< "$out"
assert grep -Fqx $'ACTIVE\tno' <<< "$out"
status WIFI_AP_RADIO=disabled bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -F $'CAPABLE\tno\twifi-off\t' <<< "$out"
assert grep -Fqx $'ACTIVE\tno' <<< "$out"
status WIFI_AP_DEVICE_ROWS='wlan0:wifi:disconnected' bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -F $'CAPABLE\tno\tnot-connected\t' <<< "$out"
assert grep -Fqx $'ACTIVE\tno' <<< "$out"
# Use the temporary wrapper pointed at the temporary helper fixture.
status bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -Fqx $'CAPABLE\tyes\tok\tConcurrent AP is available on the current channel.' <<< "$out"
status WIFI_AP_HELPER_MODE=777 bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -F 'not owned by root or is writable by group/others' <<< "$out"
test -x "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root"
# Exercise the installed-path guard by replacing its literal target with this temporary copy.
mkdir -p "$TMP/guard"
sed "s|/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root|$TMP/guard/wifi-ap-root|" "$ROOT/scripts/wifi-ap-root.sh" > "$TMP/guard/wifi-ap-root"
chmod 755 "$TMP/guard/wifi-ap-root"
guard=$(env WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=1 WIFI_AP_STUB_DIR="$STUB" "$TMP/guard/wifi-ap-root" stop 2>&1 || true)
assert grep -F 'This helper must run as root.' <<< "$guard"
cfg=$(WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config)
assert grep -F $'CONFIG\t' <<< "$cfg"
test "$(stat -c %a "$XDG_STATE_HOME/quickshell")" = 700
test "$(stat -c %a "$XDG_STATE_HOME/quickshell/wifi-ap.conf")" = 600
assert env WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config set-ssid TestAP
assert env WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config set-passphrase "$PASS"
invalid=$(WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config set-passphrase short 2>&1 || true)
assert grep -F 'Invalid SSID or passphrase' <<< "$invalid"
invalid=$(WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config set-ssid "$(printf '%033d' 0)" 2>&1 || true)
assert grep -F 'Invalid SSID or passphrase' <<< "$invalid"
assert env WIFI_AP_DRY_RUN=0 bash "$TMP/wifi-ap.sh" config regenerate
transcript=$(printf 'TestAP\n%s\n' "$PASS" | bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
order=$(grep '^DRYRUN' <<< "$transcript")
add=$(grep -n 'interface add' <<< "$order" | cut -d: -f1); managed=$(grep -n 'managed no' <<< "$order" | cut -d: -f1); addr=$(grep -n 'address add' <<< "$order" | cut -d: -f1); host=$(grep -n 'hostapd -B' <<< "$order" | cut -d: -f1); dns=$(grep -n 'dnsmasq' <<< "$order" | cut -d: -f1); nftline=$(grep -n 'nft add table' <<< "$order" | head -n1 | cut -d: -f1)
test "$add" -lt "$managed" && test "$managed" -lt "$addr" && test "$addr" -lt "$host" && test "$host" -lt "$dns" && test "$dns" -lt "$nftline"
overlap=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_ROUTE='192.168.77.0/24 dev br-test' bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
assert grep -F 'DRYRUN ip address add 192.168.78.1/24 dev qsap0' <<< "$overlap"
no_subnet=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_OVERLAP_ALL=1 bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1 || true)
assert grep -F 'No unused AP subnet was found' <<< "$no_subnet"
assert grep -F 'DRYRUN iw dev qsap0 del' <<< "$no_subnet"
country_world=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_COUNTRY=00 bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
assert grep -F 'DRYRUN hostapd country_code=KR' <<< "$country_world"
country_kr=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_COUNTRY=KR bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
assert grep -F 'DRYRUN hostapd country_code=KR' <<< "$country_kr"
! grep -F "$PASS" <<< "$transcript"
start_dry=$(bash "$TMP/wifi-ap.sh" start)
! grep -F "$PASS" <<< "$start_dry"
mkdir -p "$TMP/run" "$TMP/proc/2345" "$TMP/proc/3456" "$TMP/proc/4567"
printf 'READY=yes\nAP_IF=qsap0\nSSID=TestAP\nAP_CHANNEL=6\nGATEWAY=10.42.0.1\nORIG_IP_FORWARD=1\nDOCKER_RULES=no\n' > "$TMP/run/state"
printf '2345\n' > "$TMP/run/hostapd.pid"; printf '3456\n' > "$TMP/run/dnsmasq.pid"
printf 'hostapd\n' > "$TMP/proc/2345/comm"; printf 'dnsmasq\n' > "$TMP/proc/3456/comm"; printf 'bash\n' > "$TMP/proc/4567/comm"
active WIFI_AP_PROC_ROOT="$TMP/proc"
test "$active_out" = $'ACTIVE\tyes'
sed -i 's/READY=yes/READY=no/' "$TMP/run/state"
active WIFI_AP_PROC_ROOT="$TMP/proc"
test "$active_out" = $'ACTIVE\tno'
sed -i 's/READY=no/READY=yes/' "$TMP/run/state"
printf '9999\n' > "$TMP/run/hostapd.pid"
active WIFI_AP_PROC_ROOT="$TMP/proc"
test "$active_out" = $'ACTIVE\tno'
printf '2345\n' > "$TMP/run/hostapd.pid"
status WIFI_AP_PROC_ROOT="$TMP/proc" bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -Fqx $'ACTIVE\tyes' <<< "$out"
assert grep -Fqx $'STA_CHANNEL\t6' <<< "$out"
assert grep -Fqx $'MISMATCH\tno' <<< "$out"
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in 'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 112 (5580 MHz), width: 20 MHz\n';; 'dev qsap0 station dump') :;; list) printf ' * AP\n';; *) :;; esac
EOF
chmod +x "$STUB/iw"
status WIFI_AP_PROC_ROOT="$TMP/proc" bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -F $'CAPABLE\tno\tband-5ghz\t' <<< "$out"
assert grep -Fqx $'ACTIVE\tyes' <<< "$out"
assert grep -Fqx $'STA_CHANNEL\t112' <<< "$out"
assert grep -Fqx $'MISMATCH\tyes' <<< "$out"
status WIFI_AP_PROC_ROOT="$TMP/proc" WIFI_AP_DEVICE_ROWS='wlan0:wifi:disconnected' bash "$TMP/wifi-ap.sh" status
test "$status_rc" = 0
assert grep -Fqx $'STA_CHANNEL\t0' <<< "$out"
assert grep -Fqx $'MISMATCH\tyes' <<< "$out"
# Restore the normal interface and regulatory fixtures for helper start tests.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "dev wlan0 info") printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  "dev wlan0") printf 'Interface wlan0\n';;
  "dev qsap0 station dump") :;;
  "dev") printf 'phy#0\n\tInterface wlan0\n';;
  "list") printf 'Supported interface modes:\n * managed\n * AP\n';;
  "reg get") printf 'country %s: DFS-ETSI\n' "${WIFI_AP_COUNTRY:-KR}";;
  *) :;;
esac
EOF
chmod +x "$STUB/iw"
# Exercise live retries through stubs. The delay override is restricted to this test/stub path.
NO_IWD_MARKER="$TMP/iwd-command-called"
export NO_IWD_MARKER
for forbidden in iwctl busctl; do
    cat > "$STUB/$forbidden" <<'EOF'
#!/usr/bin/env bash
: > "$NO_IWD_MARKER"
exit 0
EOF
    chmod +x "$STUB/$forbidden"
done
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
if [ "${WIFI_AP_IW_LOG:-}" ]; then printf 'iw %s\n' "$*" >> "$WIFI_AP_IW_LOG"; fi
case "$*" in
  'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  'dev qsap0 info') printf 'Interface qsap0\n\ttype AP\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  'dev wlan0') printf 'Interface wlan0\n';;
  'dev qsap0 del') :;;
  'dev') printf 'phy#0\n\tInterface wlan0\n';;
  'list') printf 'Supported interface modes:\n * managed\n * AP\n';;
  'reg get') printf 'country KR:DFS-ETSI\n';;
  *) :;;
esac
EOF
chmod +x "$STUB/iw"
for fail_count in 2 20; do
    retry_state="$TMP/retry-$fail_count"; retry_count="$TMP/ip-count-$fail_count"; retry_log="$TMP/retry-log-$fail_count"
    output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$retry_state" WIFI_AP_FAILURE_LOG="$TMP/failure-$fail_count.log" WIFI_AP_IP_FAILS="$fail_count" WIFI_AP_IP_COUNT="$retry_count" WIFI_AP_IP_LOG="$retry_log" WIFI_AP_IW_LOG="$retry_log" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1 || true)
    if [ "$fail_count" = 2 ]; then
        assert grep -Fqx $'NOTE\tRetrying link-up (busy)' <<< "$output"
        test "$(grep -c '^NOTE[[:space:]]' <<< "$output")" = 1
        test "$(cat "$retry_count")" = 3
        assert grep -Fqx $'OK\tAP started' <<< "$output"
    else
        assert grep -Fqx $'FAIL\tCould not bring up the AP interface: RTNETLINK answers: Device or resource busy' <<< "$output"
        test "$(grep -c '^NOTE[[:space:]]' <<< "$output")" = 1
        test "$(cat "$retry_count")" = 8
        addline=$(grep -n '^ip link set qsap0 up$' "$retry_log" | tail -n1 | cut -d: -f1)
        delline=$(grep -n '^iw dev qsap0 del$' "$retry_log" | cut -d: -f1)
        test "$addline" -lt "$delline"
        test ! -e "$retry_state"
        test -f "$TMP/failure-$fail_count.log"
        test "$(stat -c %a "$TMP/failure-$fail_count.log")" = 644
        assert grep -Fqx 'failed_step=link-up' "$TMP/failure-$fail_count.log"
        assert grep -F 'timestamp_utc=' "$TMP/failure-$fail_count.log"
        assert grep -F 'after-create' "$TMP/failure-$fail_count.log"
        assert grep -F -- '--- iw dev ---' "$TMP/failure-$fail_count.log"
        ! grep -F "$PASS" "$TMP/failure-$fail_count.log"
    fi
done
# Exercise AP type reassertion and its timeout/fallback paths with live stubs.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
if [ -n "${WIFI_AP_IW_LOG:-}" ]; then printf 'iw %s\n' "$*" >> "$WIFI_AP_IW_LOG"; fi
case "$*" in
  'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  'dev qsap0 info')
    count=0; [ ! -r "$WIFI_AP_IW_COUNT" ] || count=$(cat "$WIFI_AP_IW_COUNT")
    count=$((count+1)); printf '%s\n' "$count" > "$WIFI_AP_IW_COUNT"
    # The first qsap0 info is the after-create diagnostics checkpoint. N is
    # the number of managed readings observed by ensure_ap_type itself.
    if [ "$count" -le "$(( ${WIFI_AP_IW_MANAGED_READS:-0} + 1 ))" ]; then
      printf 'Interface qsap0\n\ttype managed\n'
    else
      printf 'Interface qsap0\n\ttype AP\n\tchannel 6 (2437 MHz), width: 20 MHz\n'
    fi;;
  'dev qsap0 set type __ap')
    if [ "${WIFI_AP_IW_BUSY_ONCE:-0}" = 1 ] && [ ! -e "$WIFI_AP_IW_BUSY_MARKER" ]; then
      : > "$WIFI_AP_IW_BUSY_MARKER"; echo 'Device or resource busy' >&2; exit 1
    fi;;
  'dev qsap0 del'|dev|list|'reg get') :;;
  *) :;;
esac
EOF
chmod +x "$STUB/iw"
for managed_reads in 1 3; do
    type_state="$TMP/type-$managed_reads"; type_log="$TMP/type-log-$managed_reads"; type_count="$TMP/type-count-$managed_reads"
    output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$type_state" WIFI_AP_FAILURE_LOG="$TMP/type-failure-$managed_reads.log" WIFI_AP_IW_LOG="$type_log" WIFI_AP_IW_COUNT="$type_count" WIFI_AP_IW_MANAGED_READS="$managed_reads" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
    assert grep -Fqx $'NOTE\tRe-asserted AP type (another service retyped qsap0)' <<< "$output"
    assert grep -Fqx $'OK\tAP started' <<< "$output"
    test "$(grep -c '^NOTE[[:space:]]' <<< "$output")" = 1
    assert grep -Fqx 'iw dev qsap0 set type __ap' "$type_log"
done
always_ap_log="$TMP/always-ap-iw.log"; always_ap_count="$TMP/always-ap-count"
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$TMP/always-ap" WIFI_AP_IW_LOG="$always_ap_log" WIFI_AP_IW_COUNT="$always_ap_count" WIFI_AP_IW_MANAGED_READS=0 bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
! grep -F 'Re-asserted AP type' <<< "$output"
! grep -F 'set type __ap' "$always_ap_log"
assert grep -Fqx $'OK\tAP started' <<< "$output"
always_managed_log="$TMP/always-managed-iw.log"; always_managed_count="$TMP/always-managed-count"; always_managed_ip="$TMP/always-managed-ip.log"
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$TMP/always-managed" WIFI_AP_FAILURE_LOG="$TMP/always-managed-failure.log" WIFI_AP_IW_LOG="$always_managed_log" WIFI_AP_IW_COUNT="$always_managed_count" WIFI_AP_IW_MANAGED_READS=999 WIFI_AP_IP_LOG="$always_managed_ip" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1 || true)
assert grep -Fqx $'FAIL\tqsap0 keeps being switched away from AP mode by another service' <<< "$output"
assert grep -F $'STEP\trollback' <<< "$output"
test -f "$TMP/always-managed-failure.log"
assert grep -Fqx 'failed_step=ap-type' "$TMP/always-managed-failure.log"
assert grep -F 'ensure-ap-type-' "$TMP/always-managed-failure.log"
managed_add=$(grep -n '^iw dev wlan0 interface add qsap0 type __ap$' "$always_managed_log" | cut -d: -f1)
managed_del=$(grep -n '^iw dev qsap0 del$' "$always_managed_log" | tail -n1 | cut -d: -f1)
test "$managed_add" -lt "$managed_del"
busy_log="$TMP/busy-fallback-iw.log"; busy_ip="$TMP/busy-fallback-ip.log"; busy_count="$TMP/busy-fallback-count"
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$TMP/busy-fallback" WIFI_AP_IW_LOG="$busy_log" WIFI_AP_IW_COUNT="$busy_count" WIFI_AP_IW_MANAGED_READS=1 WIFI_AP_IW_BUSY_ONCE=1 WIFI_AP_IW_BUSY_MARKER="$TMP/busy-marker" WIFI_AP_IP_LOG="$busy_ip" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
assert grep -Fqx $'OK\tAP started' <<< "$output"
busy_set=$(grep -n '^iw dev qsap0 set type __ap$' "$busy_log" | head -n1 | cut -d: -f1)
busy_down=$(grep -n '^ip link set qsap0 down$' "$busy_ip" | head -n1 | cut -d: -f1)
test -n "$busy_set" && test -n "$busy_down"
test "$(grep -c '^iw dev qsap0 set type __ap$' "$busy_log")" -ge 2
# Readiness can lag hostapd startup while the 2.4 GHz coexistence scan runs.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  'dev qsap0 info')
    count=0; [ ! -r "$WIFI_AP_IW_COUNT" ] || count=$(cat "$WIFI_AP_IW_COUNT")
    count=$((count+1)); printf '%s\n' "$count" > "$WIFI_AP_IW_COUNT"
    printf 'Interface qsap0\n\ttype AP\n'
    if [ "$count" -ge "${WIFI_AP_IW_CHANNEL_AFTER:-1}" ]; then printf '\tchannel 6 (2437 MHz), width: 20 MHz\n'; fi;;
  'dev wlan0') printf 'Interface wlan0\n';;
  'dev qsap0 del'|dev|list|'reg get') :;;
  *) :;;
esac
EOF
chmod +x "$STUB/iw"
poll_count="$TMP/readiness-count"; hostapd_args="$TMP/hostapd-args"
delayed_state="$TMP/delayed-ap"
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$delayed_state" WIFI_AP_IW_COUNT="$poll_count" WIFI_AP_IW_CHANNEL_AFTER=15 WIFI_AP_HOSTAPD_ARGS_LOG="$hostapd_args" WIFI_AP_HOSTAPD_STUB_LOG='stub hostapd log line' bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
assert grep -Fqx $'OK\tAP started' <<< "$output"
test "$(cat "$poll_count")" = 15
assert grep -Fqx "$delayed_state/hostapd.log" "$hostapd_args"
test "$(stat -c %a "$delayed_state/hostapd.conf")" = 600
test "$(stat -c %a "$delayed_state/hostapd.log")" = 600
! grep -Fqx 'noscan=1' "$delayed_state/hostapd.conf"
assert grep -Fqx "wpa_passphrase=$PASS" "$delayed_state/hostapd.conf"
! grep -F "$PASS" "$delayed_state/hostapd.log"

# Ask the helper itself to generate a config, then let the real hostapd parser
# validate it without attempting any privileged setup.
if [ -x /usr/bin/hostapd ]; then
    REAL_PARSE_STUB="$TMP/real-parse-stubs"; mkdir -p "$REAL_PARSE_STUB"
    for f in "$STUB"/*; do [ -f "$f" ] && cp "$f" "$REAL_PARSE_STUB/"; done
    cat > "$REAL_PARSE_STUB/hostapd" <<'EOF'
#!/usr/bin/env bash
for arg do config=$arg; done
cp "$config" "$WIFI_AP_CAPTURE_CONFIG"
exit 0
EOF
    chmod +x "$REAL_PARSE_STUB/hostapd"
    parse_state="$TMP/real-parse-state"; parse_config="$TMP/real-parse.conf"
    output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STUB_DIR="$REAL_PARSE_STUB" WIFI_AP_STATE_DIR="$parse_state" WIFI_AP_CAPTURE_CONFIG="$parse_config" WIFI_AP_IW_COUNT="$poll_count" WIFI_AP_IW_CHANNEL_AFTER=1 bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
    assert grep -Fqx "wpa_passphrase=$PASS" "$parse_config"
    test "$(grep -c '^wpa_passphrase=' "$parse_config")" = 1
    set +e
    real_output=$(timeout 5 /usr/bin/hostapd "$parse_config" 2>&1)
    real_rc=$?
    set -e
    if grep -E 'unknown configuration item|errors found in configuration file' <<< "$real_output"; then
        printf 'FAIL: real hostapd rejected the generated config.\n' >&2
        exit 1
    fi
else
    printf 'SKIP: /usr/bin/hostapd not found; real-binary config regression skipped.\n'
fi

timeout_state="$TMP/timeout-ap"; timeout_failure="$TMP/timeout-failure.log"
set +e
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$timeout_state" WIFI_AP_FAILURE_LOG="$timeout_failure" WIFI_AP_IW_COUNT="$poll_count" WIFI_AP_IW_CHANNEL_AFTER=60 WIFI_AP_HOSTAPD_STUB_LOG='timeout hostapd log line' bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
timeout_rc=$?
set -e
test "$timeout_rc" = 1
assert grep -Fqx $'FAIL\thostapd failed after 20s; expected channel 6, observed type AP' <<< "$output"
test ! -e "$timeout_state"
test -f "$timeout_failure"
assert grep -Fqx 'failed_step=hostapd-check' "$timeout_failure"
assert grep -F -- '--- hostapd.log tail ---' "$timeout_failure"
assert grep -F 'timeout hostapd log line' "$timeout_failure"
! grep -F "$PASS" "$timeout_failure"
! sed -n '/--- hostapd.log tail ---/,$p' "$timeout_failure" | grep -F "$PASS"
test "$(cat "$poll_count")" -ge 40

start_failure_log="$TMP/hostapd-start-failure.log"
set +e
start_failure_output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$TMP/hostapd-start-failure" WIFI_AP_FAILURE_LOG="$start_failure_log" WIFI_AP_HOSTAPD_STUB_ERROR="Line 8: unknown configuration item 'noscan'" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
start_failure_rc=$?
set -e
test "$start_failure_rc" = 1
assert grep -Fqx $'FAIL\thostapd failed to start: Line 8: unknown configuration item '\''noscan'\''' <<< "$start_failure_output"
assert grep -F -- '--- hostapd start output ---' "$start_failure_log"
assert grep -F "Line 8: unknown configuration item 'noscan'" "$start_failure_log"
! grep -F "$PASS" "$start_failure_log"

dead_state="$TMP/dead-hostapd"; dead_failure="$TMP/dead-hostapd-failure.log"; dead_proc="$TMP/dead-hostapd-proc"
mkdir -p "$dead_proc"
set +e
output=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 WIFI_AP_RETRY_DELAY=0 WIFI_AP_STATE_DIR="$dead_state" WIFI_AP_FAILURE_LOG="$dead_failure" WIFI_AP_PROC_ROOT="$dead_proc" WIFI_AP_IW_COUNT="$poll_count" WIFI_AP_IW_CHANNEL_AFTER=60 WIFI_AP_HOSTAPD_STUB_PID=987654 WIFI_AP_HOSTAPD_STUB_LOG='dead hostapd log line' bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1)
dead_rc=$?
set -e
test "$dead_rc" = 1
assert grep -Fqx $'FAIL\thostapd failed; recorded hostapd process is no longer alive.' <<< "$output"
test ! -e "$dead_state"
test -f "$dead_failure"
assert grep -F -- '--- hostapd.log tail ---' "$dead_failure"
! grep -F "$PASS" "$dead_failure"
test "$(cat "$poll_count")" = 1
# Both diagnostic entry points and a complete start (including failure logging above)
# must stay clear of iwd's D-Bus activation paths.
env WIFI_AP_TEST_ROOT=1 WIFI_AP_DRY_RUN=0 bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" diagnose >/dev/null 2>&1 || true
bash "$TMP/wifi-ap.sh" diagnose >/dev/null 2>&1 || true
test ! -e "$NO_IWD_MARKER"
# The non-activating status probe emits exactly the requested note when iwd is active.
active_note=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_SYSTEMCTL_IWD_ACTIVE=1 WIFI_AP_STATE_DIR="$TMP/note-run" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
assert grep -Fqx $'OK\tAP started' <<< "$active_note"
assert grep -Fqx $'NOTE\tiwd is running and may take over qsap0; mask it with: sudo systemctl mask --now iwd' <<< "$active_note"
test ! -e "$NO_IWD_MARKER"
mkdir -p "$TMP/stale-run"
printf 'READY=no\nAP_IF=qsap0\nORIG_IP_FORWARD=1\nDOCKER_RULES=no\n' > "$TMP/stale-run/state"
printf '99999\n' > "$TMP/stale-run/hostapd.pid"
stale=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_STATE_DIR="$TMP/stale-run" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start)
assert grep -Fqx $'NOTE\tCleaned a stale AP' <<< "$stale"
mkdir -p "$TMP/live-run" "$TMP/live-proc/2345"
printf 'READY=yes\nAP_IF=qsap0\n' > "$TMP/live-run/state"
printf '2345\n' > "$TMP/live-run/hostapd.pid"
printf 'hostapd\n' > "$TMP/live-proc/2345/comm"
live=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_STATE_DIR="$TMP/live-run" WIFI_AP_PROC_ROOT="$TMP/live-proc" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start 2>&1 || true)
assert grep -F 'AP state already exists' <<< "$live"
# Restore the standard iw fixture before the dry-run stop checks.
cat > "$STUB/iw" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  'dev wlan0 info') printf 'Interface wlan0\n\ttype managed\n\tchannel 6 (2437 MHz), width: 20 MHz\n';;
  'dev wlan0') printf 'Interface wlan0\n';;
  'dev qsap0 station dump') :;;
  'dev') printf 'phy#0\n\tInterface wlan0\n';;
  'list') printf 'Supported interface modes:\n * managed\n * AP\n';;
  'reg get') printf 'country %s: DFS-ETSI\n' "${WIFI_AP_COUNTRY:-KR}";;
  *) :;;
esac
EOF
chmod +x "$STUB/iw"
stopped=$(WIFI_AP_PROC_ROOT="$TMP/proc" bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" stop)
assert grep -F 'DRYRUN kill 2345' <<< "$stopped"; assert grep -F 'DRYRUN kill 3456' <<< "$stopped"
! grep -F 'DRYRUN kill 4567' <<< "$stopped"
hostwait=$(grep -n 'DRYRUN wait for exit pid 2345' <<< "$stopped" | cut -d: -f1)
dnswait=$(grep -n 'DRYRUN wait for exit pid 3456' <<< "$stopped" | cut -d: -f1)
delif=$(grep -n 'DRYRUN iw dev qsap0 del' <<< "$stopped" | cut -d: -f1)
test "$hostwait" -lt "$dnswait" && test "$dnswait" -lt "$delif"
rm -rf "$TMP/run"
failed=$(printf 'TestAP\n%s\n' "$PASS" | WIFI_AP_FAIL_AT=hostapd bash "$TMP/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root" start || true)
assert grep -F 'hostapd failed to start' <<< "$failed"
assert grep -F 'DRYRUN iw dev qsap0 del' <<< "$failed"
mkdir -p "$TMP/prefix"
installed=$(WIFI_AP_TEST_ROOT=1 WIFI_AP_PREFIX=/usr/local WIFI_AP_POLICY_ROOT=/usr/share DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh")
test "$(/usr/bin/stat -c %a "$TMP/prefix/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root")" = 755
test "$(/usr/bin/stat -c %a "$TMP/prefix/usr/share/polkit-1/actions/dev.quickshell.wifi-ap.policy")" = 644
test ! -e "$TMP/prefix/etc/systemd"
test ! -e "$TMP/prefix/etc/NetworkManager"
! grep -qi 'restart iwd' <<< "$installed"
assert grep -Fqx $'NOTE\tOptional: rerun with --with-nm-unmanaged so NetworkManager ignores qsap0 (removes a startup race).' <<< "$installed"
WIFI_AP_TEST_ROOT=1 WIFI_AP_PREFIX=/usr/local WIFI_AP_POLICY_ROOT=/usr/share DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" >/dev/null
grep -F '<allow_active>auth_admin_keep</allow_active>' "$TMP/prefix/usr/share/polkit-1/actions/dev.quickshell.wifi-ap.policy"
grep -F '<annotate key="org.freedesktop.policykit.exec.path">/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root</annotate>' "$TMP/prefix/usr/share/polkit-1/actions/dev.quickshell.wifi-ap.policy"
test ! -e "$TMP/prefix/etc/systemd"
WIFI_AP_TEST_ROOT=1 WIFI_AP_PREFIX=/usr/local WIFI_AP_POLICY_ROOT=/usr/share DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" --prefix "$TMP/custom" --with-nm-unmanaged >/dev/null
nmconf="$TMP/prefix/etc/NetworkManager/conf.d/99-quickshell-ap.conf"
test "$(cat "$nmconf")" = $'[keyfile]\nunmanaged-devices=interface-name:qsap0'
test "$(stat -c %a "$nmconf")" = 644
test "$(find "$TMP/prefix/etc/NetworkManager" -type f | wc -l)" = 1
WIFI_AP_TEST_ROOT=1 DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" --with-nm-unmanaged >/dev/null
test "$(cat "$nmconf")" = $'[keyfile]\nunmanaged-devices=interface-name:qsap0'
unknown=$(WIFI_AP_TEST_ROOT=1 DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" --unknown 2>&1 || true)
assert grep -F 'Usage: install-wifi-ap.sh [--prefix DIR] [--with-nm-unmanaged] [--uninstall]' <<< "$unknown"
uninstalled=$(WIFI_AP_TEST_ROOT=1 WIFI_AP_PREFIX=/usr/local WIFI_AP_POLICY_ROOT=/usr/share DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" --uninstall)
test ! -e "$TMP/prefix/etc/NetworkManager/conf.d/99-quickshell-ap.conf"
again=$(WIFI_AP_TEST_ROOT=1 WIFI_AP_PREFIX=/usr/local WIFI_AP_POLICY_ROOT=/usr/share DESTDIR="$TMP/prefix" bash "$ROOT/scripts/install-wifi-ap.sh" --uninstall)
! grep -F 'NetworkManager configuration reloaded' <<< "$again"
printf 'PASS: wifi AP backend stub tests completed\n'
