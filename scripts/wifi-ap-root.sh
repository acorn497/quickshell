#!/usr/bin/env bash
if [ "$(readlink -f "${BASH_SOURCE[0]}")" = /usr/local/libexec/quickshell-wifi-ap/wifi-ap-root ]; then
    unset WIFI_AP_STUB_DIR WIFI_AP_TEST_ROOT WIFI_AP_STATE_DIR WIFI_AP_PROC_ROOT WIFI_AP_DRY_RUN WIFI_AP_FAIL_AT WIFI_AP_RETRY_DELAY WIFI_AP_FAILURE_LOG
    unset BASH_ENV ENV LD_PRELOAD LD_LIBRARY_PATH IFS
fi
set -uo pipefail
export LC_ALL=C
if [ -n "${WIFI_AP_STUB_DIR:-}" ]; then PATH="$WIFI_AP_STUB_DIR:/usr/sbin:/usr/bin:/sbin:/bin"; else PATH=/usr/sbin:/usr/bin:/sbin:/bin; fi
export PATH
STATE_DIR=${WIFI_AP_STATE_DIR:-/run/quickshell-ap}; AP_IF=qsap0; DRY=${WIFI_AP_DRY_RUN:-0}; STEP=0
PROC_ROOT=${WIFI_AP_PROC_ROOT:-/proc}
CREATED_IF=no; FORWARD_ORIG=; DOCKER_ADDED=no; FILTER_CREATED=no; NAT_CREATED=no
rec() { printf '%s\n' "$*"; }
step() { STEP=$((STEP+1)); printf 'STEP\t%s\t%s\n' "$STEP" "$1"; }
fail() { printf 'FAIL\t%s\n' "$1"; exit 1; }
TYPE_HISTORY=
HOSTAPD_START_OUTPUT=
failure_log_path() {
    if { [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ] || [ -n "${WIFI_AP_STUB_DIR:-}" ]; } && [ -n "${WIFI_AP_FAILURE_LOG:-}" ]; then printf '%s' "$WIFI_AP_FAILURE_LOG"; else printf '%s' /run/quickshell-ap-last-failure.log; fi
}
remember_ap_type() {
    local label=$1 info=${2:-}
    [ -n "$info" ] || info=$(iw dev "$AP_IF" info 2>/dev/null || true)
    TYPE_HISTORY+=$'\n['"$label"$']\n'"$info"$'\n'
}
write_failure_log() {
    local failed_step=$1 path
    if [ "$DRY" = 1 ]; then printf 'DRYRUN write failure log\n'; return 0; fi
    path=$(failure_log_path)
    mkdir -p "$(dirname -- "$path")" 2>/dev/null || return 0
    {
        printf 'timestamp_utc=%s\nfailed_step=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$failed_step"
        printf '%s\n' '--- qsap0 type checkpoints ---' "$TYPE_HISTORY"
        printf '%s\n' '--- iw dev ---'; iw dev 2>&1 || true
        printf '%s\n' '--- iw dev qsap0 info ---'; iw dev qsap0 info 2>&1 || true
        printf '%s\n' '--- ip -d link show qsap0 ---'; ip -d link show qsap0 2>&1 || true
        printf '%s\n' '--- nmcli -t device ---'; nmcli -t device 2>&1 || true
        printf '%s\n' '--- systemctl is-active iwd ---'; systemctl is-active iwd 2>&1 || true
        printf '%s\n' '--- systemctl is-enabled iwd ---'; systemctl is-enabled iwd 2>&1 || true
        printf '%s\n' '--- systemctl is-active NetworkManager wpa_supplicant ---'; systemctl is-active NetworkManager wpa_supplicant 2>&1 || true
        if [ -f "$STATE_DIR/hostapd.log" ]; then printf '%s\n' '--- hostapd.log tail ---'; tail -40 "$STATE_DIR/hostapd.log" 2>&1 || true; fi
        if [ -n "$HOSTAPD_START_OUTPUT" ]; then printf '%s\n' '--- hostapd start output ---'; printf '%s\n' "$HOSTAPD_START_OUTPUT" | head -20; fi
        printf '%s\n' '--- iw reg get ---'; iw reg get 2>&1 || true
        if command -v dmesg >/dev/null 2>&1; then printf '%s\n' '--- dmesg tail -40 ---'; dmesg 2>&1 | tail -40 || true; fi
    } > "$path"
    chmod 644 "$path" 2>/dev/null || true
}
start_failure() { local failed_step=$1 message=$2; write_failure_log "$failed_step"; rollback; fail "$message"; }
command_run() { local name=$1; shift; if [ "$DRY" = 1 ]; then printf 'DRYRUN'; printf ' %q' "$@"; printf '\n'; [ "${WIFI_AP_FAIL_AT:-}" != "$name" ]; else "$@"; fi; }
RETRY_ERROR=
retry_cmd() {
    local name=$1 attempts=$2 delay=$3 output i actual_delay; shift 3; [ "${1:-}" = -- ] && shift
    actual_delay=$delay
    if [ "$DRY" != 1 ] && { [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ] || [ -n "${WIFI_AP_STUB_DIR:-}" ]; } && [[ "${WIFI_AP_RETRY_DELAY:-}" =~ ^[0-9]+([.][0-9]+)?$ ]]; then actual_delay=$WIFI_AP_RETRY_DELAY; fi
    RETRY_ERROR=
    for ((i=1; i<=attempts; i++)); do
        if output=$(command_run "$name" "$@" 2>&1); then [ -n "$output" ] && printf '%s\n' "$output"; return 0; fi
        RETRY_ERROR=$(printf '%s' "$output" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//' | cut -c1-120)
        [ "$DRY" != 1 ] || RETRY_ERROR=
        [ "$DRY" != 1 ] || { [ -n "$output" ] && printf '%s\n' "$output"; }
        if [ "$i" -lt "$attempts" ]; then
            [ "$i" != 1 ] || rec $'NOTE\tRetrying '"$name"$' (busy)'
            [ "$DRY" = 1 ] || sleep "$actual_delay"
        fi
    done
    return 1
}
AP_TYPE_REASSERTED=no
ensure_ap_type() {
    local actual_delay=.25 info type stable=0 read=0 output label
    if [ "$DRY" = 1 ]; then printf 'DRYRUN ensure AP type\n'; return 0; fi
    if { [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ] || [ -n "${WIFI_AP_STUB_DIR:-}" ]; } && [[ "${WIFI_AP_RETRY_DELAY:-}" =~ ^[0-9]+([.][0-9]+)?$ ]]; then actual_delay=$WIFI_AP_RETRY_DELAY; fi
    while [ "$read" -le 20 ]; do
        read=$((read+1)); label="ensure-ap-type-$read"
        info=$(iw dev "$AP_IF" info 2>/dev/null || true)
        remember_ap_type "$label" "$info"
        type=$(printf '%s\n' "$info" | awk '$1=="type"{print $2;exit}')
        if [ "$type" = AP ]; then
            stable=$((stable+1))
            [ "$stable" -lt 2 ] || return 0
        else
            stable=0
            output=$(iw dev "$AP_IF" set type __ap 2>&1) || {
                if printf '%s' "$output" | grep -Eqi 'busy|must be down|device.*down'; then
                    ip link set "$AP_IF" down >/dev/null 2>&1 || true
                    iw dev "$AP_IF" set type __ap >/dev/null 2>&1 || true
                fi
            }
            if [ "$AP_TYPE_REASSERTED" = no ]; then
                rec $'NOTE\tRe-asserted AP type (another service retyped qsap0)'
                AP_TYPE_REASSERTED=yes
            fi
        fi
        [ "$read" -le 20 ] || break
        sleep "$actual_delay"
    done
    return 1
}
step_failure() { local message=$1; [ -n "$RETRY_ERROR" ] && message="$message: $RETRY_ERROR"; printf '%s' "$message" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//' | cut -c1-120; }
getv() { awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/,"");print;exit}' "$STATE_DIR/state" 2>/dev/null; }
valid_ssid() { [ "${#1}" -ge 1 ] && [ "${#1}" -le 32 ] && ! printf %s "$1" | grep -q '[[:cntrl:]]'; }
valid_pass() { [ "${#1}" -ge 8 ] && [ "${#1}" -le 63 ] && [[ "$1" =~ ^[\ -\~]+$ ]]; }
require_tools() { local t; for t in iw nmcli ip hostapd dnsmasq nft sysctl; do command -v "$t" >/dev/null 2>&1 || fail "Required tool is missing: $t"; done; }
kill_recorded() {
    local label=$1 expected=$2 file="$STATE_DIR/$1.pid" pid i
    [ -r "$file" ] || return 0; pid=$(cat "$file" 2>/dev/null); [[ "$pid" =~ ^[0-9]+$ ]] || return 0
    [ -r "$PROC_ROOT/$pid/comm" ] && [ "$(cat "$PROC_ROOT/$pid/comm")" = "$expected" ] || return 0
    command_run kill kill "$pid" || true
    if [ "$DRY" = 1 ]; then printf 'DRYRUN wait for exit pid %s\n' "$pid"; return 0; fi
    for ((i=0; i<30; i++)); do [ -d "$PROC_ROOT/$pid" ] || return 0; sleep .1; done
    if [ -d "$PROC_ROOT/$pid" ] && [ -r "$PROC_ROOT/$pid/comm" ] && [ "$(cat "$PROC_ROOT/$pid/comm")" = "$expected" ]; then
        rec $'NOTE\tEscalating to KILL for pid '"$pid"
        command_run kill-kill kill -KILL "$pid" || true
    fi
}
wait_interface_gone() {
    local apif=$1 i
    if [ "$DRY" = 1 ]; then printf 'DRYRUN wait for %s to disappear from iw dev\n' "$apif"; return 0; fi
    for ((i=0; i<20; i++)); do
        ! iw dev 2>/dev/null | awk '$1=="Interface"{print $2}' | grep -qx "$apif" && return 0
        sleep .1
    done
}
cleanup() {
    local docker apif orig; docker=$(getv DOCKER_RULES); apif=$(getv AP_IF); orig=$(getv ORIG_IP_FORWARD); [ -n "$apif" ] || apif=$AP_IF
    [ "$docker" = yes ] || [ "$DOCKER_ADDED" = yes ] && docker=yes
    [ -n "$orig" ] || orig=$FORWARD_ORIG
    kill_recorded hostapd hostapd; kill_recorded dnsmasq dnsmasq
    if [ -r "$STATE_DIR/state" ] || [ "$FILTER_CREATED" = yes ]; then command_run nft-delete nft delete table inet quickshell_ap || true; fi
    if [ -r "$STATE_DIR/state" ] || [ "$NAT_CREATED" = yes ]; then command_run nft-delete-nat nft delete table ip quickshell_ap_nat || true; fi
    if [ "$docker" = yes ] && command -v iptables >/dev/null 2>&1; then command_run docker-del-in iptables -D DOCKER-USER -i "$apif" -j ACCEPT || true; command_run docker-del-out iptables -D DOCKER-USER -o "$apif" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT || true; fi
    [ -n "$orig" ] && command_run restore-forward sysctl -w "net.ipv4.ip_forward=$orig" || true
    if [ "$CREATED_IF" = yes ] || [ -r "$STATE_DIR/state" ] || { [ "$DRY" != 1 ] && iw dev 2>/dev/null | awk '$1=="Interface"{print $2}' | grep -qx "$apif"; }; then command_run del-interface iw dev "$apif" del || true; wait_interface_gone "$apif"; fi
    if [ -r "$STATE_DIR/state" ]; then command_run remove-state rm -rf "$STATE_DIR" || true
    elif [ "$DRY" = 1 ]; then printf 'DRYRUN remove partial %s hostapd.conf and pid files\n' "$STATE_DIR"
    else rm -f "$STATE_DIR/hostapd.conf" "$STATE_DIR/hostapd.log" "$STATE_DIR/hostapd.pid" "$STATE_DIR/dnsmasq.pid"; rmdir "$STATE_DIR/hostapd-ctrl" "$STATE_DIR" 2>/dev/null || true; fi
}
rollback() { rec $'STEP\trollback\tRemoving partial AP setup'; cleanup; }
trap 'rollback; exit 130' INT TERM
detect_sta() {
    local row info; row=$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: '$2=="wifi"&&$3=="connected"{print $1;exit}')
    [ -n "$row" ] || fail 'No connected Wi-Fi device.'; STA=$row; info=$(iw dev "$STA" info 2>/dev/null || true)
    CHANNEL=$(printf '%s\n' "$info" | awk '/channel/{for(i=1;i<=NF;i++)if($i=="channel"){print $(i+1);exit}}')
    FREQ=$(printf '%s\n' "$info" | awk '/channel/{for(i=1;i<=NF;i++)if($i=="channel"){v=$(i+2);gsub(/[()MHz,]/,"",v);print v;exit}}')
    [ -n "$FREQ" ] && [ -n "$CHANNEL" ] || fail 'Could not determine the connected Wi-Fi channel.'; [ "$FREQ" -ge 2412 ] && [ "$FREQ" -le 2484 ] || fail 'The connected Wi-Fi network must use 2.4 GHz.'
}
choose_subnet() {
    local n routes addrs
    routes=$(ip -4 route 2>/dev/null || true); addrs=$(ip -4 addr 2>/dev/null || true)
    for n in $(seq 77 99); do
        if ! awk -v candidate="192.168.$n.0/24" -v routes="$routes" -v addrs="$addrs" '
            function ipnum(s, a) { split(s,a,"."); return (((a[1]*256+a[2])*256+a[3])*256+a[4]) }
            function overlaps(cip, cp, eip, ep, cstart, cblock, estart, eblock) {
                cblock=2^(32-cp); eblock=2^(32-ep); cstart=int(ipnum(cip)/cblock)*cblock; estart=int(ipnum(eip)/eblock)*eblock
                return cstart <= estart+eblock-1 && estart <= cstart+cblock-1
            }
            function test(token, cip, cp, eip, ep, a) {
                if (token !~ /^[0-9][0-9.]*\/[0-9]+$/) return 0
                split(token,a,"/"); eip=a[1]; ep=a[2]+0
                return overlaps(cip,cp,eip,ep)
            }
            BEGIN {
                split(candidate,c,"/"); split(c[1],dummy,"/"); cp=c[2]+0
                count=split(routes,lines,"\n")
                for(i=1;i<=count;i++){split(lines[i],f," "); if(f[1]!="default" && test(f[1],c[1],cp)) exit 0}
                count=split(addrs,lines,"\n")
                for(i=1;i<=count;i++) if(lines[i] ~ /inet /){n=split(lines[i],f," "); for(k=1;k<=n;k++) if(f[k]=="inet" && test(f[k+1],c[1],cp)) exit 0}
                exit 1
            }
        '; then SUBNET="192.168.$n.0/24"; GW="192.168.$n.1"; RANGE_START="192.168.$n.50"; RANGE_END="192.168.$n.150"; return; fi
    done
    return 1
}
upstreams() {
    local out; UPSTREAM=()
    if command -v resolvectl >/dev/null 2>&1 && systemctl is-active --quiet systemd-resolved 2>/dev/null; then out=$(resolvectl dns "$STA" 2>/dev/null | sed 's/^[^:]*://'); read -r -a UPSTREAM <<< "$out"; fi
    if [ "${#UPSTREAM[@]}" -eq 0 ]; then mapfile -t UPSTREAM < <(awk '$1=="nameserver"&&$2!~/^(127\.|::1$)/{print $2}' /etc/resolv.conf); fi
    [ "${#UPSTREAM[@]}" -gt 0 ] || UPSTREAM=(1.1.1.1 8.8.8.8)
}
write_state() {
    local ready=$1 docker=$2 orig=$3
    if [ "$DRY" = 1 ]; then printf 'DRYRUN write %s/state mode 0644 (passphrase omitted)\n' "$STATE_DIR"; return 0; fi
    mkdir -p "$STATE_DIR"; chmod 755 "$STATE_DIR"
    (umask 022; printf 'STA_DEV=%s\nSTA_CHANNEL=%s\nAP_CHANNEL=%s\nAP_IF=%s\nSUBNET=%s\nGATEWAY=%s\nSSID=%s\nORIG_IP_FORWARD=%s\nDOCKER_RULES=%s\nREADY=%s\n' "$STA" "$CHANNEL" "$CHANNEL" "$AP_IF" "$SUBNET" "$GW" "$ssid" "$orig" "$docker" "$ready" > "$STATE_DIR/state")
    chmod 644 "$STATE_DIR/state"
}
start_ap() {
    local ssid pass stateorig country apinfo tries server docker=no; local -a dns_args
    IFS= read -r ssid || fail 'SSID is missing from stdin.'; IFS= read -r pass || fail 'Passphrase is missing from stdin.'
    valid_ssid "$ssid" || fail 'SSID must be 1-32 bytes with no control characters.'; valid_pass "$pass" || fail 'Passphrase must be 8-63 printable ASCII characters.'
    require_tools; detect_sta
    if [ -e "$STATE_DIR/state" ]; then
        local oldpid; oldpid=$(getv HOSTAPD_PID); [ -n "$oldpid" ] || oldpid=$(cat "$STATE_DIR/hostapd.pid" 2>/dev/null || true)
        if [[ "$oldpid" =~ ^[0-9]+$ ]] && [ -d "$PROC_ROOT/$oldpid" ] && [ -r "$PROC_ROOT/$oldpid/comm" ] && [ "$(cat "$PROC_ROOT/$oldpid/comm")" = hostapd ]; then fail 'AP state already exists; stop or clean it up first.'; fi
        cleanup; rec $'NOTE\tCleaned a stale AP'
    fi
    if iw dev 2>/dev/null | awk '$1=="Interface"{print $2}' | grep -qx "$AP_IF"; then fail 'qsap0 already exists without a state file; refusing to remove an unknown interface.'; fi
    step 'Create AP interface'; retry_cmd add-interface 8 .5 -- iw dev "$STA" interface add "$AP_IF" type __ap || { local msg; msg=$(step_failure 'Could not create the AP interface'); start_failure add-interface "$msg"; }; CREATED_IF=yes; remember_ap_type 'after-create'
    command_run unmanaged nmcli device set "$AP_IF" managed no || rec $'NOTE\tNetworkManager could not mark qsap0 unmanaged.'
    ensure_ap_type || start_failure ap-type 'qsap0 keeps being switched away from AP mode by another service'
    if systemctl is-active --quiet iwd; then rec $'NOTE\tiwd is running and may take over qsap0; mask it with: sudo systemctl mask --now iwd'; fi
    step 'Choose AP subnet and address'; choose_subnet || { start_failure choose-subnet 'No unused AP subnet was found in 192.168.77.0/24 through 192.168.99.0/24.'; }
    retry_cmd address 8 .5 -- ip address add "$GW/24" dev "$AP_IF" || { local msg; msg=$(step_failure 'Could not assign the AP gateway address'); start_failure address "$msg"; }
    ensure_ap_type || start_failure ap-type 'qsap0 keeps being switched away from AP mode by another service'
    retry_cmd link-up 8 .5 -- ip link set "$AP_IF" up || { local msg; msg=$(step_failure 'Could not bring up the AP interface'); start_failure link-up "$msg"; }
    ensure_ap_type || start_failure ap-type 'qsap0 keeps being switched away from AP mode by another service'
    remember_ap_type 'after-link-up'
    step 'Start hostapd'; country=$(iw reg get 2>/dev/null | awk '/country /{gsub(/:.*/,"",$2);print $2;exit}'); [[ "$country" =~ ^[A-Z]{2}$ ]] && [ "$country" != 00 ] && [ "$country" != 99 ] || country=KR
    if [ "$DRY" = 1 ]; then printf 'DRYRUN mkdir -p %q\nDRYRUN chmod 755 %q\nDRYRUN write %s/hostapd.conf mode 0600 (passphrase omitted)\nDRYRUN hostapd country_code=%s\n' "$STATE_DIR" "$STATE_DIR" "$STATE_DIR" "$country"; else mkdir -p "$STATE_DIR"; chmod 755 "$STATE_DIR"; (umask 077; printf 'interface=%s\ndriver=nl80211\nssid=%s\ncountry_code=%s\nhw_mode=g\nchannel=%s\nieee80211n=1\nwmm_enabled=1\nauth_algs=1\nwpa=2\nwpa_key_mgmt=WPA-PSK\nrsn_pairwise=CCMP\nwpa_passphrase=%s\nmax_num_sta=8\nctrl_interface=%s/hostapd-ctrl\n' "$AP_IF" "$ssid" "$country" "$CHANNEL" "$pass" "$STATE_DIR" > "$STATE_DIR/hostapd.conf"); fi
    if [ "$DRY" != 1 ]; then chmod 600 "$STATE_DIR/hostapd.conf"; : > "$STATE_DIR/hostapd.log"; chmod 600 "$STATE_DIR/hostapd.log"; fi
    HOSTAPD_START_OUTPUT=$(command_run hostapd hostapd -B -f "$STATE_DIR/hostapd.log" -P "$STATE_DIR/hostapd.pid" "$STATE_DIR/hostapd.conf" 2>&1) || {
        if [ "$DRY" = 1 ]; then hostapd_first=; else hostapd_first=$(printf '%s\n' "$HOSTAPD_START_OUTPUT" | head -1 | tr -cd '[:print:]' | cut -c1-80); fi
        if [ -n "$hostapd_first" ]; then hostapd_message="hostapd failed to start: $hostapd_first"; else hostapd_message='hostapd failed to start.'; fi
        start_failure hostapd-start "$hostapd_message"
    }
    [ "$DRY" != 1 ] || { [ -z "$HOSTAPD_START_OUTPUT" ] || printf '%s\n' "$HOSTAPD_START_OUTPUT"; }
    if [ "$DRY" = 1 ]; then printf 'DRYRUN wait up to 20s for AP channel %s\n' "$CHANNEL"; else
        actual_delay=.5
        if { [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ] || [ -n "${WIFI_AP_STUB_DIR:-}" ]; } && [[ "${WIFI_AP_RETRY_DELAY:-}" =~ ^[0-9]+([.][0-9]+)?$ ]]; then actual_delay=$WIFI_AP_RETRY_DELAY; fi
        apinfo=; ready=no
        for tries in $(seq 1 40); do
            if [ -r "$STATE_DIR/hostapd.pid" ]; then
                hostpid=$(cat "$STATE_DIR/hostapd.pid" 2>/dev/null || true)
                if [[ "$hostpid" =~ ^[0-9]+$ ]] && [ ! -d "$PROC_ROOT/$hostpid" ]; then
                    start_failure hostapd-check 'hostapd failed; recorded hostapd process is no longer alive.'
                fi
            fi
            apinfo=$(iw dev "$AP_IF" info 2>/dev/null || true)
            if printf %s "$apinfo" | grep -q 'type AP' && printf %s "$apinfo" | grep -q "channel $CHANNEL"; then ready=yes; break; fi
            sleep "$actual_delay"
        done
        if [ "$ready" != yes ]; then
            observed=$(printf '%s\n' "$apinfo" | awk '/type /{t=$0} /channel /{c=$0} END {gsub(/^[ \t]+/, "", t); gsub(/^[ \t]+/, "", c); if(t!="") printf "%s ",t; if(c!="") printf "%s",c; if(t==""&&c=="") printf "no interface info"}')
            msg=$(printf 'hostapd failed after 20s; expected channel %s, observed %s' "$CHANNEL" "$observed" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/ $//' | cut -c1-120)
            start_failure hostapd-check "$msg"
        fi
    fi
    step 'Start DHCP and DNS'; upstreams
    dns_args=(dnsmasq --conf-file=/dev/null --pid-file="$STATE_DIR/dnsmasq.pid" --interface="$AP_IF" --except-interface=lo --bind-interfaces --dhcp-range="$RANGE_START,$RANGE_END,255.255.255.0,12h" --dhcp-option="3,$GW" --dhcp-option="6,$GW" --no-resolv); for server in "${UPSTREAM[@]}"; do dns_args+=(--server="$server"); done
    command_run dnsmasq "${dns_args[@]}" || { start_failure dnsmasq-start 'dnsmasq failed to bind the AP interface; check for a port 53 conflict.'; }
    step 'Enable forwarding and NAT'; stateorig=$(sysctl -n net.ipv4.ip_forward 2>/dev/null || echo 0); FORWARD_ORIG=$stateorig
    write_state no no "$stateorig"
    command_run forwarding sysctl -w net.ipv4.ip_forward=1 || { start_failure forwarding 'Could not enable IPv4 forwarding.'; }
    command_run nft-table nft add table inet quickshell_ap || { start_failure nft-table 'Could not create the nftables filter table.'; }; FILTER_CREATED=yes
    command_run nft-forward nft add chain inet quickshell_ap forward '{ type filter hook forward priority -10; policy accept; }' || { start_failure nft-forward 'Could not create the forwarding chain.'; }
    command_run nft-rules nft add rule inet quickshell_ap forward iifname "$AP_IF" accept || { start_failure nft-rules 'Could not add the AP forwarding rule.'; }
    command_run nft-established nft add rule inet quickshell_ap forward oifname "$AP_IF" ct state established,related accept || { start_failure nft-established 'Could not add the return forwarding rule.'; }
    command_run nft-nat-table nft add table ip quickshell_ap_nat || { start_failure nft-nat-table 'Could not create the NAT table.'; }; NAT_CREATED=yes
    command_run nft-nat-chain nft add chain ip quickshell_ap_nat postrouting '{ type nat hook postrouting priority 100; }' || { start_failure nft-nat-chain 'Could not create the NAT chain.'; }
    command_run nft-masquerade nft add rule ip quickshell_ap_nat postrouting ip saddr "$SUBNET" oifname '!=' "$AP_IF" masquerade || { start_failure nft-masquerade 'Could not add the NAT rule.'; }
    command_run nft-input-table nft add chain inet quickshell_ap input '{ type filter hook input priority -10; policy accept; }' || { start_failure nft-input-table 'Could not create the input chain.'; }
    command_run nft-input-dns nft add rule inet quickshell_ap input iifname "$AP_IF" udp dport '{' 53,67 '}' accept || { start_failure nft-input-dns 'Could not allow DHCP and DNS to the host.'; }
    command_run nft-input-dns-tcp nft add rule inet quickshell_ap input iifname "$AP_IF" tcp dport 53 accept || { start_failure nft-input-dns-tcp 'Could not allow DNS to the host.'; }
    if command -v iptables >/dev/null 2>&1 && iptables -nL DOCKER-USER >/dev/null 2>&1; then command_run docker-in iptables -I DOCKER-USER -i "$AP_IF" -j ACCEPT || { start_failure docker-in 'Could not add the Docker AP rule.'; }; docker=yes; DOCKER_ADDED=yes; write_state no yes "$stateorig"; command_run docker-out iptables -I DOCKER-USER -o "$AP_IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT || { start_failure docker-out 'Could not add the Docker return rule.'; }; fi
    step 'Record AP state'; if [ "$DRY" = 1 ]; then printf 'DRYRUN write %s/state mode 0644 (passphrase omitted)\n' "$STATE_DIR"; else write_state yes "$docker" "$stateorig"; chmod 644 "$STATE_DIR"/*.pid 2>/dev/null || true; fi
    rec $'OK\tAP started'
}
[ "${WIFI_AP_TEST_ROOT:-0}" = 1 ] || [ "$(id -u)" = 0 ] || fail 'This helper must run as root.'
case "${1:-}" in start) start_ap;; stop|cleanup) cleanup; rec $'OK\tAP stopped';; diagnose) iw dev; nmcli device; systemctl is-active iwd 2>&1 || true; systemctl is-enabled iwd 2>&1 || true; systemctl is-active NetworkManager wpa_supplicant 2>&1 || true; iw list; ip route;; *) fail 'Usage: wifi-ap-root {start|stop|cleanup|diagnose}';; esac
