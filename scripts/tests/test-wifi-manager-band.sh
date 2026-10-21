#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bin="$tmp/bin"
mkdir -p "$bin"

cat >"$bin/id" <<'EOF'
#!/usr/bin/env bash
printf 'tester\n'
EOF

cat >"$bin/rfkill" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

cat >"$bin/nmcli" <<'EOF'
#!/usr/bin/env bash
set -u
args="$*"
if [[ " $args " == *" connection modify "* || " $args " == *" connection add "* || " $args " == *" connection up "* || " $args " == *" device wifi connect "* ]]; then
    printf '%s\n' "$*" >>"$NMCLI_LOG"
fi
case "$args" in
    *"-f STATE general status"*) printf 'connected\n' ;;
    *"-f WIFI general status"*) printf 'enabled\n' ;;
    *"-f DEVICE,TYPE,STATE device status"*) printf 'wlan0:wifi:connected\n' ;;
    *"-g UUID connection show"*) [ -n "${PROFILE_UUID:-}" ] && printf '%s\n' "$PROFILE_UUID" ;;
    *"-f connection.uuid,connection.permissions,802-11-wireless.ssid connection show"*)
        if [ -n "${PROFILE_UUID:-}" ]; then
            printf 'connection.uuid:%s\nconnection.permissions:user:tester\n802-11-wireless.ssid:%s\n' "$PROFILE_UUID" "$PROFILE_SSID"
        fi
        ;;
    *"-g connection.permissions connection show uuid"*) printf 'user:tester\n' ;;
    *"-g 802-11-wireless-security.key-mgmt connection show uuid"*) printf '%s\n' "${PROFILE_KEYMGMT:-wpa-psk}" ;;
    *"-g 802-11-wireless.band connection show uuid"*) printf '%s\n' "${PROFILE_BAND:-}" ;;
    *"-g 802-11-wireless-security.key-mgmt"*) printf 'wpa-psk\n' ;;
    *"-m multiline --escape no -f SSID,SECURITY device wifi list"*) cat "$SCAN_FIXTURE" ;;
    *"-m multiline --escape no -f SSID,SIGNAL,FREQ device wifi list"*) cat "$SCAN_FIXTURE" ;;
    *"-m multiline --escape no -f ACTIVE,SSID,SIGNAL,SECURITY,FREQ device wifi list"*) cat "$SCAN_FIXTURE" ;;
    *"connection modify uuid"*)
        if [ "${DENY_MODIFY:-no}" = yes ]; then
            printf 'Error: insufficient privileges\n' >&2
            exit 10
        fi
        ;;
    *"connection add"*) printf "Connection 'profile' (%s) successfully added.\n" "${ADDED_UUID:-12345678-1234-1234-1234-123456789abc}" ;;
    *"connection up uuid"*) ;;
    *"device wifi connect"*) ;;
    *) ;;
esac
EOF
chmod +x "$bin"/*

export PATH="$bin:$PATH"
export NMCLI_LOG="$tmp/mutations.log"
export SCAN_FIXTURE="$root/scripts/tests/fixtures-band/scan.txt"
export PROFILE_SSID=us_gbsw_hs_P
export PROFILE_UUID=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
export ADDED_UUID=bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
reset_log() { : >"$NMCLI_LOG"; }

unset PROFILE_UUID PROFILE_BAND PROFILE_KEYMGMT DENY_MODIFY
list_output=$("$root/scripts/wifi-manager.sh" list)
network_lines=$(printf '%s\n' "$list_output" | awk -F '\t' '$1 == "NETWORK"')
[ "$(printf '%s\n' "$network_lines" | wc -l)" -eq 4 ] || fail "list should emit four SSID/band rows"
printf '%s\n' "$network_lines" | awk -F '\t' '$8 == "us_gbsw_hs_P" && $7 == "5560" && $2 == "yes" { p5=1 } $8 == "us_gbsw_hs_P" && $7 == "2462" && $2 == "no" { p24=1 } END { exit !(p5 && p24) }' || fail "P should have active 5 GHz and separate 2.4 GHz rows"
printf '%s\n' "$network_lines" | awk -F '\t' 'NF != 8 { exit 1 }' || fail "SSID must remain the last field"
printf '%s\n' "$network_lines" | awk -F '\t' '$8 == "us_gbsw_hs" && $7 == "5500" { h5=1 } $8 == "us_gbsw_hs" && $7 == "2437" { h24=1 } END { exit !(h5 && h24) }' || fail "enterprise SSID should have both bands"

reset_log
PROFILE_UUID=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
PROFILE_BAND=
export PROFILE_UUID PROFILE_BAND
run_connect=$("$root/scripts/wifi-manager.sh" connect --band bg us_gbsw_hs_P)
grep -F 'connection modify uuid aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa 802-11-wireless.band bg' "$NMCLI_LOG" >/dev/null || fail "non-strongest selection must pin bg"
grep -F 'connection up uuid aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' "$NMCLI_LOG" >/dev/null || fail "pinned profile must be activated"
[ "$(grep -n 'connection modify uuid' "$NMCLI_LOG" | cut -d: -f1)" -lt "$(grep -n 'connection up uuid' "$NMCLI_LOG" | cut -d: -f1)" ] || fail "band pin must happen before activation"

reset_log
PROFILE_BAND=bg "$root/scripts/wifi-manager.sh" connect --band a us_gbsw_hs_P >/dev/null
grep -F 'connection modify uuid aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa 802-11-wireless.band ' "$NMCLI_LOG" >/dev/null || fail "strongest selection must clear the old pin"
grep -F 'connection up uuid aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' "$NMCLI_LOG" >/dev/null || fail "cleared profile must be activated"
[ "$(grep -n 'connection modify uuid' "$NMCLI_LOG" | cut -d: -f1)" -lt "$(grep -n 'connection up uuid' "$NMCLI_LOG" | cut -d: -f1)" ] || fail "pin clear must happen before activation"

reset_log
PROFILE_BAND= "$root/scripts/wifi-manager.sh" connect us_gbsw_hs_P >/dev/null
[ "$(grep -c 'connection modify uuid' "$NMCLI_LOG" || true)" -eq 0 ] || fail "legacy automatic profile should not need a band clear"
grep -F 'connection up uuid aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' "$NMCLI_LOG" >/dev/null || fail "legacy connection should activate the saved profile"

reset_log
printf 'saved-secret\n' | DENY_MODIFY=yes PROFILE_BAND= "$root/scripts/wifi-manager.sh" connect --password --band bg us_gbsw_hs_P >/dev/null
grep -F 'connection add type wifi' "$NMCLI_LOG" | grep -F '802-11-wireless.band bg' >/dev/null || fail "unmodifiable profile should get a private pinned profile"

reset_log
unset PROFILE_UUID PROFILE_BAND PROFILE_KEYMGMT DENY_MODIFY
needpass=$("$root/scripts/wifi-manager.sh" connect --band bg us_gbsw_hs_P)
printf '%s\n' "$needpass" | grep -F 'NEEDPASS' >/dev/null || fail "secured band-only connection should request a password"
reset_log
password_output=$(printf 'band-secret\n' | "$root/scripts/wifi-manager.sh" connect --password --band bg us_gbsw_hs_P)
grep -F 'connection add type wifi' "$NMCLI_LOG" | grep -F '802-11-wireless.band bg' | grep -F '802-11-wireless-security.psk band-secret' >/dev/null || fail "private profile should include password and band"
printf '%s' "$password_output" | grep -F 'band-secret' >/dev/null && fail "password must not be echoed in output"
call_count=$(grep -c 'band-secret' "$NMCLI_LOG")
[ "$call_count" -eq 1 ] || fail "password should appear only in the connection add argv"

printf 'PASS: wifi-manager band behavior\n'
