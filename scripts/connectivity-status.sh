#!/usr/bin/env bash
# Connectivity summary for the Quickshell side panel header.
#
# Emits tab separated records:
#   wifi       <enabled|disabled|unknown> <ssid>
#   network    <connectivity>             <connection name>
#   vpn        <active|inactive>
#   bluetooth  <enabled|disabled|missing> <label>
#
# nmcli terse output escapes colons, which used to mangle any SSID or profile
# name containing one, so every lookup here reads one field per line instead.

set -uo pipefail

export LC_ALL=C

readonly WIRELESS_TYPE=802-11-wireless

record() {
    local IFS=$'\t'
    printf '%s\n' "$*"
}

# SSID of the access point currently in use, empty when nothing is connected.
active_ssid() {
    nmcli -t -m multiline --escape no -f ACTIVE,SSID device wifi list --rescan no 2>/dev/null |
        awk '
            /^ACTIVE:/ { active = substr($0, index($0, ":") + 1); next }
            /^SSID:/ {
                if (active == "yes") { print substr($0, index($0, ":") + 1); exit }
            }
        '
}

# Name of the first active connection that is not loopback, a bridge or a VPN.
primary_connection() {
    nmcli -t -m multiline --escape no -f NAME,TYPE,DEVICE connection show --active 2>/dev/null |
        awk '
            /^NAME:/   { name = substr($0, index($0, ":") + 1); next }
            /^TYPE:/   { type = substr($0, index($0, ":") + 1); next }
            /^DEVICE:/ {
                device = substr($0, index($0, ":") + 1)
                if (device != "" && type !~ /^(loopback|bridge|vpn|wireguard|tun|ip-tunnel)$/) {
                    print name
                    exit
                }
            }
        '
}

report_wifi() {
    local radio ssid

    radio=$(nmcli -t -f WIFI general status 2>/dev/null)
    ssid=""
    if [ "$radio" = enabled ]; then
        ssid=$(active_ssid)
        # A hidden network reports an empty SSID, so fall back to the profile name.
        if [ -z "$ssid" ]; then
            ssid=$(nmcli -t -m multiline --escape no -f NAME,TYPE connection show --active 2>/dev/null |
                awk -v type="$WIRELESS_TYPE" '
                    /^NAME:/ { name = substr($0, index($0, ":") + 1); next }
                    /^TYPE:/ { if (substr($0, index($0, ":") + 1) == type) { print name; exit } }
                ')
        fi
    fi

    record wifi "${radio:-unknown}" "$ssid"
}

report_network() {
    local connectivity

    connectivity=$(nmcli -t -f CONNECTIVITY general status 2>/dev/null)
    record network "${connectivity:-unknown}" "$(primary_connection)"
}

report_vpn() {
    if nmcli -t -f TYPE connection show --active 2>/dev/null | grep -Eq '^(vpn|wireguard|tun|ip-tunnel)$'; then
        record vpn active
    else
        record vpn inactive
    fi
}

report_bluetooth() {
    local state

    state=$(rfkill --output TYPE,SOFT,HARD --noheadings list 2>/dev/null |
        awk '$1 == "bluetooth" { print $2 " " $3; exit }')

    if [ -z "$state" ]; then
        record bluetooth missing Unavailable
    elif [ "$state" = "unblocked unblocked" ]; then
        record bluetooth enabled Ready
    else
        record bluetooth disabled Blocked
    fi
}

if ! command -v nmcli >/dev/null 2>&1 || ! nmcli -t -f STATE general status >/dev/null 2>&1; then
    record wifi unknown ""
    record network unknown ""
    record vpn inactive
    report_bluetooth
    exit 0
fi

report_wifi
report_network
report_vpn
report_bluetooth
