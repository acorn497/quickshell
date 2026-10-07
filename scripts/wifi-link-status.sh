#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

# Separate from scans: this cached AP/link read is cheap enough for the
# visible tab's one-second telemetry cadence and never requests a rescan.
record() { printf '%s\t%s\n' "$1" "$2"; }

devices=$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null) || exit 0
iface=$(printf '%s\n' "$devices" | awk -F: '$2 == "wifi" && $3 ~ /^connected/ { print $1; exit }')
if [ -z "$iface" ]; then
    iface=$(printf '%s\n' "$devices" | awk -F: '$2 == "wifi" { print $1; exit }')
fi
record INTERFACE "$iface"
record CONNECTED no
[ -n "$iface" ] || exit 0
printf '%s\n' "$devices" | awk -F: -v iface="$iface" '$1 == iface && $3 ~ /^connected/ { found = 1 } END { exit !found }' || exit 0
record CONNECTED yes

nmcli -t -m multiline --escape no -f ACTIVE,SSID,FREQ,CHAN,SECURITY device wifi list ifname "$iface" --rescan no 2>/dev/null |
    awk '
        function value(line) { return substr(line, index(line, ":") + 1) }
        /^ACTIVE:/ { active = value($0) == "yes"; next }
        !active { next }
        /^SSID:/ { print "SSID\t" value($0) }
        /^FREQ:/ { freq = value($0); sub(/[^0-9].*$/, "", freq); print "FREQUENCY\t" freq }
        /^CHAN:/ { print "CHANNEL\t" value($0) }
        /^SECURITY:/ { security = value($0); print "SECURITY\t" (security == "" || security == "--" ? "Open" : security) }
    '

# Some drivers omit bitrate/signal, and iw may not be installed. Missing
# rate stays unavailable; signal falls back to the kernel's dBm level, never a percentage.
signal_reported=no
if command -v iw >/dev/null 2>&1; then
    iw dev "$iface" link 2>/dev/null | awk '
        /^[[:space:]]*SSID:/ { sub(/^[[:space:]]*SSID: /, ""); print "SSID\t" $0 }
        /^[[:space:]]*freq:/ { print "FREQUENCY\t" $2 }
        /^[[:space:]]*signal:/ { print "SIGNAL\t" $2 }
        /^[[:space:]]*tx bitrate:/ {
            rate = $3
            if ($4 == "GBit/s") rate *= 1000
            else if ($4 == "KBit/s") rate /= 1000
            else if ($4 != "MBit/s") next
            print "RATE\t" rate
        }
    '
    if iw dev "$iface" link 2>/dev/null | awk '/^[[:space:]]*signal:/ { found = 1 } END { exit !found }'; then
        signal_reported=yes
    fi
fi
if [ "$signal_reported" = no ]; then
    awk -v iface="$iface" '
        $1 == iface ":" {
            level = $4
            sub(/\.$/, "", level)
            if (level ~ /^-[0-9]+$/ && level != "-256") print "SIGNAL\t" level
        }
    ' /proc/net/wireless 2>/dev/null
fi

ip -4 -o addr show dev "$iface" scope global 2>/dev/null |
    awk 'NR == 1 { split($4, address, "/"); print "IPV4\t" address[1] }'
