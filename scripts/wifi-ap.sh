#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C
if [ -n "${WIFI_AP_STUB_DIR:-}" ]; then PATH="$WIFI_AP_STUB_DIR:$PATH"; export PATH; fi

HELPER=/usr/local/libexec/quickshell-wifi-ap/wifi-ap-root
STATE_DIR=${WIFI_AP_STATE_DIR:-/run/quickshell-ap}
CONFIG_DIR=${XDG_STATE_HOME:-${HOME:-/tmp}/.local/state}/quickshell
CONFIG=$CONFIG_DIR/wifi-ap.conf
CONFIG_SILENT=0

record() { printf '%s\n' "$*"; }
fail() { printf 'FAIL\t%s\n' "$1"; exit 1; }
run_mutation() { if [ "${WIFI_AP_DRY_RUN:-0}" = 1 ]; then printf 'DRYRUN'; printf ' %q' "$@"; printf '\n'; else "$@"; fi; }

valid_ssid() { [ "${#1}" -ge 1 ] && [ "${#1}" -le 32 ] && ! printf %s "$1" | LC_ALL=C grep -q '[[:cntrl:]]'; }
valid_pass() { [ "${#1}" -ge 8 ] && [ "${#1}" -le 63 ] && [[ "$1" =~ ^[\ -\~]+$ ]]; }
random_pass() { od -An -N64 -tu1 /dev/urandom | awk '{ for(i=1;i<=NF;i++) printf "%s", substr("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", ($i%62)+1, 1) }' | cut -c1-12; }
read_config() {
    CFG_SSID= CFG_PASS=; [ -f "$CONFIG" ] || return 1
    local line k v seen_s=0 seen_p=0
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ssid=*) [ "$seen_s" = 0 ] || return 1; CFG_SSID=${line#ssid=}; seen_s=1;; passphrase=*) [ "$seen_p" = 0 ] || return 1; CFG_PASS=${line#passphrase=}; seen_p=1;; *) return 1;; esac
    done < "$CONFIG"
    [ "$seen_s" = 1 ] && [ "$seen_p" = 1 ] && valid_ssid "$CFG_SSID" && valid_pass "$CFG_PASS"
}
write_config() {
    local s=$1 p=$2 tmp
    valid_ssid "$s" || return 1; valid_pass "$p" || return 1
    if [ "${WIFI_AP_DRY_RUN:-0}" = 1 ]; then
        printf 'DRYRUN mkdir -p %q\nDRYRUN chmod 700 %q\nDRYRUN write config %q mode 0600\n' "$CONFIG_DIR" "$CONFIG_DIR" "$CONFIG"
        return 0
    fi
    mkdir -p "$CONFIG_DIR" && chmod 700 "$CONFIG_DIR" || return 1
    tmp=$(mktemp "$CONFIG_DIR/.wifi-ap.XXXXXX") || return 1
    (umask 077; printf 'ssid=%s\npassphrase=%s\n' "$s" "$p" > "$tmp") && chmod 600 "$tmp" && mv -f "$tmp" "$CONFIG"
}
check_helper() {
    local mode
    [ -x "$HELPER" ] || { record $'CAPABLE\tno\tnot-installed\tPrivileged helper is not installed. Run sudo scripts/install-wifi-ap.sh.'; return 1; }
    mode=$(stat -c %a "$HELPER" 2>/dev/null || echo 777)
    [ "$(stat -c %u "$HELPER" 2>/dev/null)" = 0 ] && [ $(( 8#$mode & 022 )) -eq 0 ] || { record $'CAPABLE\tno\tnot-installed\tPrivileged helper is not owned by root or is writable by group/others.'; return 1; }
}
find_sta() {
    local rows
    rows=$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null || true)
    STA=$(printf '%s\n' "$rows" | awk -F: '$2=="wifi" && $3=="connected" {print $1; exit}')
    [ -n "$STA" ] || STA=$(printf '%s\n' "$rows" | awk -F: '$2=="wifi" {print $1; exit}')
    [ -n "$STA" ]
}
wifi_details() {
    FREQ= CHANNEL=
    local info
    info=$(iw dev "$STA" info 2>/dev/null || true)
    CHANNEL=$(printf '%s\n' "$info" | awk '/channel/ {for(i=1;i<=NF;i++) if($i=="channel") {print $(i+1); exit}}')
    FREQ=$(printf '%s\n' "$info" | awk '/channel/ {for(i=1;i<=NF;i++) if($i=="channel") {v=$(i+2); gsub(/[()MHz,]/,"",v); print v; exit}}')
    if [ -z "$FREQ" ]; then
        local row; row=$(nmcli -t -f ACTIVE,FREQ,CHAN dev wifi 2>/dev/null | awk -F: '$1=="yes" {print; exit}')
        FREQ=$(printf '%s\n' "$row" | cut -d: -f2); CHANNEL=${CHANNEL:-$(printf '%s\n' "$row" | cut -d: -f3)}
    fi
}
status() {
    local missing=() radio=enabled iwout code msg capable active=0 apif pid ssid apch stach=0 gw clients proc_root
    local caprecord
    proc_root=${WIFI_AP_PROC_ROOT:-/proc}
    # Capture the AP before querying the station: roaming or losing the STA
    # connection must never hide a running AP from the stop control.
    if [ -r "$STATE_DIR/state" ] && [ -r "$STATE_DIR/hostapd.pid" ]; then
        pid=$(cat "$STATE_DIR/hostapd.pid"); ssid=$(awk -F= '$1=="SSID"{sub(/^[^=]*=/,"");print}' "$STATE_DIR/state")
        if [ "$(awk -F= '$1=="READY"{print $2}' "$STATE_DIR/state")" = yes ] && [ -r "$proc_root/$pid/comm" ] && [ "$(cat "$proc_root/$pid/comm")" = hostapd ]; then
            active=1
            apif=$(awk -F= '$1=="AP_IF"{print $2}' "$STATE_DIR/state"); apch=$(awk -F= '$1=="AP_CHANNEL"{print $2}' "$STATE_DIR/state"); gw=$(awk -F= '$1=="GATEWAY"{print $2}' "$STATE_DIR/state")
            clients=$(iw dev "$apif" station dump 2>/dev/null | grep -c '^Station' || true)
        fi
    fi
    for t in hostapd dnsmasq nft; do command -v "$t" >/dev/null 2>&1 || missing+=("$t"); done
    if [ "${#missing[@]}" -gt 0 ]; then caprecord=$'CAPABLE\tno\tno-tools\tMissing: '"${missing[*]}"
    elif ! capable=$(check_helper 2>&1); then caprecord=$capable
    else
        radio=$(nmcli -t -f WIFI general status 2>/dev/null || echo unknown)
        if [ "$radio" != enabled ]; then caprecord=$'CAPABLE\tno\twifi-off\tWi-Fi is off.'
        elif ! find_sta; then caprecord=$'CAPABLE\tno\tnot-connected\tNo Wi-Fi device is available.'
        elif [ "$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: -v d="$STA" '$1==d {print $3;exit}')" != connected ]; then caprecord=$'CAPABLE\tno\tnot-connected\tThe Wi-Fi device is not connected.'
        else
            wifi_details; stach=${CHANNEL:-0}
            if [ -z "$CHANNEL" ] || [ -z "$FREQ" ]; then caprecord=$'CAPABLE\tno\tnot-connected\tCould not determine the Wi-Fi channel.'
            elif [ "$FREQ" -lt 2412 ] || [ "$FREQ" -gt 2484 ]; then caprecord=$'CAPABLE\tno\tband-5ghz\tConnected on 5 GHz (ch '"$CHANNEL"$'). An AP needs the 2.4 GHz band: reconnect to a 2.4 GHz network.'
            else
                iwout=$(iw list 2>/dev/null || true)
                if ! printf '%s' "$iwout" | grep -q 'AP'; then caprecord=$'CAPABLE\tno\tno-ap-support\tThe Wi-Fi adapter does not report AP mode support.'
                else caprecord=$'CAPABLE\tyes\tok\tConcurrent AP is available on the current channel.'; fi
            fi
        fi
    fi
    # Populate the active STA channel independently, including when the radio
    # is off or the connection is gone.
    if [ "$active" = 1 ]; then
        if [ "$radio" = enabled ] && find_sta && [ "$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: -v d="$STA" '$1==d {print $3;exit}')" = connected ]; then
            wifi_details; stach=${CHANNEL:-0}
        else stach=0; fi
    fi
    record "$caprecord"
    if [ "$active" = 1 ]; then
        record $'ACTIVE\tyes'; printf 'SSID\t%s\nAP_CHANNEL\t%s\nSTA_CHANNEL\t%s\n' "$ssid" "$apch" "$stach"
        [ "$apch" = "$stach" ] && record $'MISMATCH\tno' || record $'MISMATCH\tyes'
        printf 'CLIENTS\t%s\nADDR\t%s\n' "$clients" "$gw"
    else record $'ACTIVE\tno'; fi
    return 0
}
active() {
    local pid proc_root
    proc_root=${WIFI_AP_PROC_ROOT:-/proc}
    if [ -r "$STATE_DIR/state" ] && [ -r "$STATE_DIR/hostapd.pid" ] \
        && [ "$(awk -F= '$1=="READY"{print $2}' "$STATE_DIR/state")" = yes ]; then
        pid=$(cat "$STATE_DIR/hostapd.pid")
        if [[ "$pid" =~ ^[0-9]+$ ]] && [ -r "$proc_root/$pid/comm" ] \
            && [ "$(cat "$proc_root/$pid/comm")" = hostapd ]; then
            record $'ACTIVE\tyes'
            return 0
        fi
    fi
    record $'ACTIVE\tno'
}
config_cmd() {
    local s p host
    if [ "$#" -gt 0 ]; then
        case "$1" in
        set-ssid) [ "$#" = 2 ] || { record $'FAIL\tUsage: config set-ssid <value>'; return 1; }; read_config || { record $'FAIL\tConfiguration is invalid; run config first.'; return 1; }; s=$2; p=$CFG_PASS;;
        set-passphrase) [ "$#" = 2 ] || { record $'FAIL\tUsage: config set-passphrase <value>'; return 1; }; read_config || { record $'FAIL\tConfiguration is invalid; run config first.'; return 1; }; s=$CFG_SSID; p=$2;;
        regenerate) [ "$#" = 1 ] || return 1; read_config || { record $'FAIL\tConfiguration is invalid; run config first.'; return 1; }; s=$CFG_SSID; p=$(random_pass);;
        *) record $'FAIL\tUnknown config command.'; return 1;; esac
        write_config "$s" "$p" || { record $'FAIL\tInvalid SSID or passphrase; values were not saved.'; return 1; }; CFG_SSID=$s; CFG_PASS=$p; [ "$CONFIG_SILENT" = 1 ] || record $'OK\tConfiguration saved'; return
    fi
    if ! read_config; then host=$(hostname 2>/dev/null || echo quickshell); s="${host:0:28}-ap"; p=$(random_pass); write_config "$s" "$p" || { record $'FAIL\tCould not create the configuration.'; return 1; }; CFG_SSID=$s; CFG_PASS=$p; fi
    [ "$CONFIG_SILENT" = 1 ] || printf 'CONFIG\t%s\t%s\n' "$CFG_SSID" "$CFG_PASS"
}
helper_call() {
    local action=$1
    check_helper || return 1
    if [ "${WIFI_AP_DRY_RUN:-0}" = 1 ]; then printf 'DRYRUN pkexec %s %s\n' "$HELPER" "$action"; return 0; fi
    pkexec "$HELPER" "$action"
}
diagnose() {
    record $'DIAG\tiw dev'; iw dev 2>&1
    record $'DIAG\tnmcli device'; nmcli device 2>&1
    record $'DIAG\tsystemctl is-active iwd'; systemctl is-active iwd 2>&1 || true
    record $'DIAG\tsystemctl is-enabled iwd'; systemctl is-enabled iwd 2>&1 || true
    record $'DIAG\tsystemd services'; systemctl is-active NetworkManager wpa_supplicant 2>&1 || true
    record $'DIAG\tiw combinations'; iw list 2>&1 | awk '/valid interface combinations:/ {show=1} show {if ($0 ~ /^[[:space:]]*$/ && seen) exit; print; seen=1}'
    record $'DIAG\tip route'; ip route 2>&1
    record $'DIAG\trecorded state'; [ -r "$STATE_DIR/state" ] && cat "$STATE_DIR/state" || record $'STATE\tabsent'
}
case "${1:-}" in
    status) status;;
    active) active;;
    config) shift; config_cmd "$@";;
    start) status >/dev/null || { status | awk -F '\t' '$1=="CAPABLE"{print "FAIL\t"$4}'; exit 1; }; CONFIG_SILENT=1; config_cmd || exit 1; if ! read_config && [ "${WIFI_AP_DRY_RUN:-0}" != 1 ]; then fail 'Invalid configuration.'; fi; printf '%s\n%s\n' "$CFG_SSID" "$CFG_PASS" | { if [ "${WIFI_AP_DRY_RUN:-0}" = 1 ]; then printf 'DRYRUN pkexec %s start\n' "$HELPER"; else check_helper && pkexec "$HELPER" start; fi; } || fail 'AP start failed.'; record $'OK\tAP started';;
    stop) helper_call stop || fail 'AP stop failed.'; record $'OK\tAP stopped';;
    diagnose) diagnose;;
    *) fail 'Usage: wifi-ap.sh {status|active|config|start|stop|diagnose}';;
esac
